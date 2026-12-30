import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/core/constants/app_constants.dart';
import 'package:newsworld/features/lobby/models/lobby_round_result.dart';
import 'package:newsworld/features/lobby/realtime/live_table_events.dart';
import 'package:newsworld/features/lobby/realtime/lobby_socket_service.dart';
import 'package:newsworld/features/lobby/roadmap/roadmap_calculations.dart';
import 'package:newsworld/features/lobby/roadmap/roadmap_models.dart';
import 'package:newsworld/features/preload/lobby_preload.dart';

void main() {
  group('LobbySocketService', () {
    test('uses the member JWT and exact server connection configuration', () {
      expect(
        socketServerUrl('https://api.example.test/api'),
        'https://api.example.test',
      );
      expect(
        socketServerUrl('http://localhost:3001/api/'),
        'http://localhost:3001',
      );
      final options = socketOptions('member-jwt');

      expect(options['path'], '/socket.io');
      expect(options['transports'], ['websocket']);
      expect(options['timeout'], 10000);
      expect(options['reconnection'], isNot(false));
      expect(options['reconnectionDelay'], 1000);
      expect(options['reconnectionDelayMax'], 3000);
      expect(options['forceNew'], isTrue);
      expect(options['auth'], {'token': 'member-jwt', 'audience': 'member'});
      expect(socketOptions('member-jwt', isWeb: true)['transports'], [
        'polling',
        'websocket',
      ]);
    });

    test('retrieves the latest JWT for each handshake', () async {
      var currentToken = 'first-jwt';
      final options = socketOptions(
        'initial-jwt',
        tokenProvider: () async => currentToken,
      );
      final authenticate =
          options['auth'] as void Function(void Function(Map auth) callback);

      Future<Map> handshake() {
        final completer = Completer<Map>();
        authenticate((data) => completer.complete(data));
        return completer.future;
      }

      expect(await handshake(), {'token': 'first-jwt', 'audience': 'member'});

      currentToken = 'second-jwt';
      expect(await handshake(), {'token': 'second-jwt', 'audience': 'member'});
    });

    test('reports auth diagnostics without including the token', () async {
      final diagnostics = <Map<String, Object?>>[];
      final options = socketOptions(
        'initial-jwt',
        tokenProvider: () async => 'private-test-token',
        onAuthDiagnostic:
            (
              event, {
              required elapsedMs,
              tokenPresent,
              sessionCurrent,
              detail,
            }) {
              diagnostics.add({
                'event': event,
                'elapsedMs': elapsedMs,
                'tokenPresent': tokenPresent,
                'sessionCurrent': sessionCurrent,
                'detail': detail,
              });
            },
      );
      final authenticate =
          options['auth'] as void Function(void Function(Map auth) callback);
      final connectedAuth = Completer<Map>();
      authenticate((data) => connectedAuth.complete(data));

      expect(await connectedAuth.future, {
        'token': 'private-test-token',
        'audience': 'member',
      });
      expect(diagnostics.map((entry) => entry['event']), [
        'event=auth_callback_start',
        'event=token_read_start',
        'event=token_read_complete',
        'event=auth_callback_invoked',
      ]);
      expect(diagnostics[2]['tokenPresent'], isTrue);
      expect(diagnostics[2]['sessionCurrent'], isTrue);
      expect(
        diagnostics.map((entry) => entry.toString()).join(),
        isNot(contains('private-test-token')),
      );
    });

    test('reports when auth callback is skipped for a stale session', () async {
      final tokenRead = Completer<String?>();
      final skipped = Completer<void>();
      var sessionCurrent = true;
      var callbackInvoked = false;
      final diagnostics = <String>[];
      final options = socketOptions(
        'initial-jwt',
        tokenProvider: () => tokenRead.future,
        isSessionCurrent: () => sessionCurrent,
        onAuthDiagnostic:
            (
              event, {
              required elapsedMs,
              tokenPresent,
              sessionCurrent,
              detail,
            }) {
              diagnostics.add('$event $detail');
              if (event == 'event=auth_callback_skipped') skipped.complete();
            },
      );
      final authenticate =
          options['auth'] as void Function(void Function(Map auth) callback);
      authenticate((_) => callbackInvoked = true);
      sessionCurrent = false;
      tokenRead.complete('private-test-token');

      await skipped.future;
      expect(callbackInvoked, isFalse);
      expect(
        diagnostics,
        contains(
          'event=auth_callback_skipped '
          'reason=session_generation_changed phase=token_read',
        ),
      );
    });

    test(
      'omits bearer credentials when the socket URL is not safe for auth',
      () {
        final options = socketOptions('member-jwt', allowBearerAuth: false);

        expect(options['auth'], {'audience': 'member'});
      },
    );

    test(
      'uses the cookie header instead of a bearer token for cookie sessions',
      () async {
        final options = socketOptions(
          AppConstants.cookieSessionMarker,
          cookieHeader: 'member_auth_token=cookie-value',
          tokenProvider: () async => AppConstants.cookieSessionMarker,
        );
        final authenticate =
            options['auth'] as void Function(void Function(Map auth) callback);
        final completer = Completer<Map>();
        authenticate((data) => completer.complete(data));

        expect(await completer.future, {'audience': 'member'});
        expect(options['extraHeaders'], {
          'Cookie': 'member_auth_token=cookie-value',
        });
      },
    );

    test(
      'reuses one connection and one global listener across result events',
      () async {
        final fake = _FakeSocket();
        var factoryCalls = 0;
        final service = LobbySocketService(
          apiBaseUrl: 'https://api.example.test/api',
          socketFactory: (url, options) {
            factoryCalls++;
            expect(url, 'https://api.example.test');
            expect(options['auth'], {
              'token': 'member-jwt',
              'audience': 'member',
            });
            expect(options['forceNew'], isTrue);
            return fake;
          },
        );
        final received = <LobbyRoundResult>[];
        final receivedBySecondView = <LobbyRoundResult>[];
        final subscription = service.results.listen(received.add);
        final secondSubscription = service.results.listen(
          receivedBySecondView.add,
        );

        service.connect(token: 'member-jwt', deskIds: [4]);
        service.connect(token: 'member-jwt', deskIds: [4, 6]);
        expect(factoryCalls, 1);
        expect(fake.connectCalls, 1);
        expect(fake.anyListenerCount, 1);

        fake.trigger('connect');
        fake.trigger('desk:4:updateResult', {
          'round_id': 9,
          'result': 'banker|bankerPair',
          'userNetAmounts': const [],
        });
        fake.trigger('desk:4:updateResult', {
          'round_id': 10,
          'result': 'player',
        });
        fake.trigger('desk:5:updateResult', {'round_id': 11, 'result': 'tie'});
        fake.trigger('desk:4:updateResult', {'round_id': 12});
        fake.trigger('desk:6:updateResult', {
          'round_id': 13,
          'result': 'dragon',
        });
        fake.trigger('desk:7:updateResult', {
          'round_id': 14,
          'result': 'tiger',
        });

        expect(received.map((result) => result.roundId), [9, 10, 13]);
        expect(receivedBySecondView.map((result) => result.roundId), [
          9,
          10,
          13,
        ]);
        expect(fake.anyListenerCount, 1);

        await subscription.cancel();
        await secondSubscription.cancel();
        service.dispose();
        expect(fake.disposeCalls, 1);
        expect(fake.anyListenerCount, 0);
      },
    );

    test('watches desk rooms on connect, updates changes, and resubscribes '
        'after reconnect', () {
      final fake = _FakeSocket();
      final service = LobbySocketService(
        apiBaseUrl: 'https://api.example.test/api',
        socketFactory: (_, _) => fake,
      );

      service.connect(token: 'member-jwt', deskIds: [4, 6]);
      expect(fake.emitted, isEmpty);

      fake.trigger('connect');
      expect(fake.emitted.map((event) => event.key), ['desks:watch']);
      expect(fake.emitted.single.value, [4, 6]);

      service.connect(token: 'member-jwt', deskIds: [6, 4]);
      expect(fake.emitted, hasLength(1));
      service.connect(token: 'member-jwt', deskIds: [4, 6, 8]);
      expect(fake.emitted.last.value, [4, 6, 8]);

      fake.trigger('disconnect', 'transport close');
      service.updateDeskIds([8, 9]);
      expect(fake.emitted, hasLength(2));
      fake.trigger('connect');
      expect(fake.emitted.last.value, [8, 9]);

      final manyDeskIds = List<int>.generate(85, (index) => index + 1);
      service.updateDeskIds(manyDeskIds);
      expect(fake.emitted.last.value, manyDeskIds.take(80).toList());
      final emittedCount = fake.emitted.length;
      service.updateDeskIds(manyDeskIds);
      expect(fake.emitted, hasLength(emittedCount));

      service.dispose();
    });

    test(
      'suspends event processing offline and resumes existing listeners',
      () async {
        final fake = _FakeSocket();
        final service = LobbySocketService(
          apiBaseUrl: 'https://api.example.test/api',
          socketFactory: (_, _) => fake,
        );
        final results = <LobbyRoundResult>[];
        final subscription = service.results.listen(results.add);

        service.connect(token: 'member-jwt', deskIds: [4]);
        fake.trigger('connect');
        expect(fake.anyListenerCount, 1);
        expect(fake.emitted.last.key, 'desks:watch');

        service.suspendForNetwork();
        fake.trigger('desk:4:updateResult', {
          'round_id': 9,
          'result': 'banker',
        });
        expect(results, isEmpty);

        service.resumeAfterNetwork(
          token: 'member-jwt',
          deskIds: [4, 6],
        );
        fake.trigger('connect');
        expect(fake.anyListenerCount, 1);
        expect(fake.emitted.last.value, [4, 6]);
        fake.trigger('desk:4:updateResult', {
          'round_id': 10,
          'result': 'player',
        });
        expect(results.map((result) => result.roundId), [10]);

        await subscription.cancel();
        service.dispose();
      },
    );

    test('surfaces network errors and reconnects', () async {
      final fake = _FakeSocket();
      final service = LobbySocketService(
        apiBaseUrl: 'https://api.example.test/api',
        socketFactory: (_, _) => fake,
      );
      final statuses = <LobbySocketStatus>[];
      final subscription = service.statuses.listen(statuses.add);

      service.connect(token: 'member-jwt', deskIds: [4]);
      fake.trigger('connect_error', 'timeout');
      expect(statuses.last.authenticationFailed, isFalse);
      expect(statuses.last.error, 'timeout');

      service.connect(token: 'member-jwt', deskIds: [4]);
      expect(fake.connectCalls, 2);

      fake.trigger('connect');
      expect(fake.emitted, hasLength(1));
      fake.trigger('disconnect', 'transport close');
      expect(statuses.last.error, 'transport close');
      expect(statuses.last.authenticationFailed, isFalse);
      fake.trigger('connect');
      expect(fake.emitted, hasLength(2));
      expect(statuses.where((status) => status.connected), hasLength(2));
      expect(fake.anyListenerCount, 1);

      fake.trigger('disconnect', 'io server disconnect');
      await Future<void>.delayed(Duration.zero);
      expect(fake.connectCalls, 3);
      fake.trigger('connect');
      expect(fake.emitted, hasLength(3));

      service.disconnect(resetSession: false);
      fake.trigger('disconnect', 'io client disconnect');
      expect(statuses.last.connected, isFalse);
      expect(statuses.last.error, isNull);
      service.connect(token: 'member-jwt', deskIds: [4]);
      expect(fake.connectCalls, 4);
      fake.trigger('connect');
      expect(fake.emitted, hasLength(4));
      expect(fake.anyListenerCount, 1);

      service.disconnect();
      expect(fake.disposeCalls, 1);
      await subscription.cancel();
      service.dispose();
    });

    test(
      'ignores a disconnect callback from a socket closed by logout',
      () async {
        final sockets = <_FakeSocket>[];
        final service = LobbySocketService(
          apiBaseUrl: 'https://api.example.test/api',
          socketFactory: (_, _) {
            final socket = _FakeSocket();
            sockets.add(socket);
            return socket;
          },
        );
        final statuses = <LobbySocketStatus>[];
        final subscription = service.statuses.listen(statuses.add);

        service.connect(token: 'member-jwt', deskIds: [4]);
        final first = sockets.single;
        first.trigger('disconnect', 'transport close');
        expect(statuses.last.error, 'transport close');

        final staleDisconnect = first.disconnectHandler;
        expect(staleDisconnect, isNotNull);
        service.disconnect();
        expect(statuses.last.connected, isFalse);
        expect(statuses.last.error, isNull);
        final statusCount = statuses.length;

        staleDisconnect!('transport close');
        expect(statuses, hasLength(statusCount));

        service.connect(token: 'member-jwt', deskIds: [4]);
        expect(sockets, hasLength(2));
        sockets.last.trigger('disconnect', 'transport close');
        expect(statuses.last.error, 'transport close');
        final activeStatusCount = statuses.length;
        staleDisconnect('transport close');
        expect(statuses, hasLength(activeStatusCount));
        expect(sockets.last.connectCalls, 1);

        await subscription.cancel();
        service.dispose();
      },
    );

    test('stops auth retries and waits for a new session', () async {
      final sockets = <_FakeSocket>[];
      final service = LobbySocketService(
        apiBaseUrl: 'https://api.example.test/api',
        socketFactory: (_, _) {
          final socket = _FakeSocket();
          sockets.add(socket);
          return socket;
        },
      );
      final statuses = <LobbySocketStatus>[];
      final subscription = service.statuses.listen(statuses.add);

      service.connect(token: 'old-jwt', deskIds: [4]);
      sockets.single.trigger('connect_error', 'Token invalid');

      expect(statuses.last.authenticationFailed, isTrue);
      expect(sockets.single.disposeCalls, 1);
      expect(sockets.single.anyListenerCount, 0);

      service.connect(token: 'old-jwt', deskIds: [4]);
      expect(sockets, hasLength(1));

      service.disconnect();
      service.connect(token: 'new-jwt', deskIds: [4]);
      expect(sockets, hasLength(2));
      expect(sockets.last.connectCalls, 1);

      await subscription.cancel();
      service.dispose();
    });

    test(
      'parses detail timer, status, pool, and session socket updates',
      () async {
        final fake = _FakeSocket();
        final service = LobbySocketService(
          apiBaseUrl: 'https://api.example.test/api',
          socketFactory: (_, _) => fake,
        );
        final updates = <LobbyDeskUpdate>[];
        final errors = <String>[];
        final updateSubscription = service.deskUpdates.listen(updates.add);
        final errorSubscription = service.protocolErrors.listen(errors.add);

        service.connect(token: 'member-jwt', deskIds: [4]);
        fake.trigger('desk:4:updateTimer', '15');
        fake.trigger('desk:4:updateStatus', {'status': 'betting'});
        fake.trigger('desk:4:roundPoolTotals', {
          'round_id': 9,
          'pool_type': 'baccarat',
          'totals': {'banker': 500},
          'display_totals': {'banker': 500},
        });
        fake.trigger('desk:4:finish-session', {'session_id': 3});
        fake.trigger('desk:4:updateTimer', 'invalid');
        fake.trigger('desk:5:updateTimer', 10);

        expect(updates, hasLength(4));
        expect((updates[0] as LobbyDeskTimerUpdate).remainingSeconds, 15);
        expect((updates[1] as LobbyDeskStatusUpdate).status, 'betting');
        expect((updates[2] as LobbyDeskPoolTotalsUpdate).roundId, 9);
        expect(updates[3], isA<LobbyDeskSessionFinished>());
        expect(errors, hasLength(1));

        await updateSubscription.cancel();
        await errorSubscription.cancel();
        service.dispose();
      },
    );

    test(
      'socket results update provider history and all six roadmaps',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(lobbyPreloadProvider.notifier);
        notifier.replace(
          const LobbySnapshot(
            games: [],
            desks: [
              {
                'id': 4,
                'session': {'id': 1},
                'results': [
                  {'round_id': 1, 'key': 'banker', 'round_no': 1},
                ],
              },
            ],
            cameras: [],
            parameterSettings: [],
            failures: [],
          ),
        );

        final fake = _FakeSocket();
        final service = LobbySocketService(
          apiBaseUrl: 'https://api.example.test/api',
          socketFactory: (_, _) => fake,
        );
        final subscription = service.results.listen(notifier.upsertResult);
        service.connect(token: 'member-jwt', deskIds: [4]);
        fake.trigger('desk:4:updateResult', {'round_id': 3, 'result': 'tie'});
        fake.trigger('desk:4:updateResult', {
          'round_id': 2,
          'result': 'player',
        });
        fake.trigger('desk:4:updateResult', {
          'round_id': 2,
          'result': 'player',
        });

        final results =
            (container.read(lobbyPreloadProvider).desks.single['results']
                    as List)
                .map((result) => LobbyRoundResult.fromApi(4, result))
                .toList();
        final roadmapResults = results
            .map((result) => RoadmapResult(key: result.key))
            .toList();
        final roads = [
          calculateMarkerRoad(roadmapResults),
          calculateBigRoad(roadmapResults),
          calculateBigEyeRoad(roadmapResults),
          calculateSmallRoad(roadmapResults),
          calculateCockroachRoad(roadmapResults),
          calculateSecondBigRoad(roadmapResults),
        ];

        expect(results.map((result) => result.roundId), [1, 2, 3]);
        expect(roads.map((road) => road.type), [
          RoadmapType.marker,
          RoadmapType.big,
          RoadmapType.bigEye,
          RoadmapType.small,
          RoadmapType.cockroach,
          RoadmapType.secondBig,
        ]);
        expect(roads.first.markers, hasLength(3));
        expect(roads.last.markers, hasLength(2));

        await subscription.cancel();
        service.dispose();
      },
    );

    test('reconnect history replaces old-session results and merges same-session results', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(lobbyPreloadProvider.notifier);
      notifier.replace(
        const LobbySnapshot(
          games: [],
          desks: [
            {
              'id': 4,
              'session': {'id': 1},
              'results': [
                {'round_id': 1, 'key': 'banker'},
                {'round_id': 3, 'key': 'tie'},
              ],
            },
          ],
          cameras: [],
          parameterSettings: [],
          failures: [],
        ),
      );

      notifier.synchronizeDeskResults(
        histories: {
          4: const [
            LobbyRoundResult(deskId: 4, roundId: 1, key: 'banker'),
            LobbyRoundResult(deskId: 4, roundId: 2, key: 'player'),
          ],
        },
        sessionIds: {4: 1},
      );
      final sameSession =
          container.read(lobbyPreloadProvider).desks.single['results'] as List;
      expect(sameSession, hasLength(3));

      notifier.synchronizeDeskResults(
        histories: {
          4: const [LobbyRoundResult(deskId: 4, roundId: 10, key: 'player')],
        },
        sessionIds: {4: 2},
      );
      final newSession =
          container.read(lobbyPreloadProvider).desks.single['results'] as List;
      expect(newSession, hasLength(1));
      expect(newSession.single['round_id'], 10);
      expect(
        (container.read(lobbyPreloadProvider).desks.single['session']
            as Map)['id'],
        2,
      );
    });

    test(
      'finish_session is a session refresh signal and not a round',
      () async {
        final fake = _FakeSocket();
        final service = LobbySocketService(
          apiBaseUrl: 'https://api.example.test/api',
          socketFactory: (_, _) => fake,
        );
        final updates = <LobbyDeskUpdate>[];
        final subscription = service.deskUpdates.listen(updates.add);
        service.connect(token: 'member-jwt', deskIds: [7, 8]);
        fake.trigger('desk:7:finish_session', {
          'deskId': 7,
          'oldSessionId': 1,
          'newSession': {'id': 2, 'status': 'active'},
          'sessionNo': 2,
        });
        fake.trigger('desk:8:finish-session', {'deskId': 8});
        fake.trigger('desk:8:updateStatus', {'status': 'betting'});
        fake.trigger('desk:7:updateTimer', 20);

        expect(updates, hasLength(4));
        expect(updates[0], isA<LobbyDeskSessionFinished>());
        expect(updates[0].deskId, 7);
        expect(updates[1], isA<LobbyDeskSessionFinished>());
        expect(updates[2], isA<LobbyDeskStatusUpdate>());
        expect((updates[2] as LobbyDeskStatusUpdate).status, 'betting');
        expect(updates[3], isA<LobbyDeskTimerUpdate>());
        expect(updates.whereType<LobbyRoundResult>(), isEmpty);

        await subscription.cancel();
        service.dispose();
      },
    );

    test(
      'session refresh stores last_round without clearing roadmap history',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final notifier = container.read(lobbyPreloadProvider.notifier);
        notifier.replace(
          const LobbySnapshot(
            games: [],
            desks: [
              {
                'id': 4,
                'session': {'id': 1},
                'last_round': {'id': 9, 'session_id': 1},
                'results': [
                  {'round_id': 9, 'key': 'banker'},
                ],
              },
              {
                'id': 5,
                'session': {'id': 3},
                'last_round': {'id': 4, 'session_id': 3},
                'results': [
                  {'round_id': 4, 'key': 'player'},
                ],
              },
            ],
            cameras: [],
            parameterSettings: [],
            failures: [],
          ),
        );

        notifier.updateDeskSessionFields(
          sessions: {
            4: {'id': 2, 'status': 'active'},
          },
          lastRounds: {4: null},
        );
        final desks = container.read(lobbyPreloadProvider).desks;
        final shuffled = desks.firstWhere((desk) => desk['id'] == 4);
        final other = desks.firstWhere((desk) => desk['id'] == 5);
        expect(shuffled['session'], {'id': 2, 'status': 'active'});
        expect(shuffled['last_round'], isNull);
        expect(shuffled['results'], [
          {'round_id': 9, 'key': 'banker'},
        ]);
        expect(other['last_round'], {'id': 4, 'session_id': 3});

        notifier.synchronizeDeskResults(
          histories: {
            4: const [LobbyRoundResult(deskId: 4, roundId: 11, key: 'player')],
          },
          sessionIds: {4: 2},
          lastRounds: {
            4: {'id': 11, 'session_id': 2, 'status': 'betting'},
          },
        );
        final reloaded = container
            .read(lobbyPreloadProvider)
            .desks
            .firstWhere((desk) => desk['id'] == 4);
        expect(reloaded['last_round'], {
          'id': 11,
          'session_id': 2,
          'status': 'betting',
        });
        final rounds = (reloaded['results'] as List)
            .map((item) => (item as Map)['round_id'])
            .toList();
        expect(rounds, [9, 11]);
      },
    );

    test(
      'card, balance, and force-logout payloads use the one listener',
      () async {
        final fake = _FakeSocket();
        var factories = 0;
        final service = LobbySocketService(
          apiBaseUrl: 'https://api.example.test/api',
          socketFactory: (_, _) {
            factories++;
            return fake;
          },
        );
        final cards = <DeskCardSnapshot>[];
        final balances = <MemberBalanceChange>[];
        final logouts = <MemberForceLogout>[];
        final errors = <String>[];
        final cardSub = service.cardSnapshots.listen(cards.add);
        final balanceSub = service.balanceChanges.listen(balances.add);
        final logoutSub = service.forceLogouts.listen(logouts.add);
        final errorSub = service.protocolErrors.listen(errors.add);

        service.connect(token: 'member-jwt', deskIds: [4, 6]);
        service.connect(token: 'member-jwt', deskIds: [4, 6]);
        expect(factories, 1);
        expect(fake.anyListenerCount, 1);

        fake.trigger('desk:4:dealCard', {
          'cards': {
            'player': {'p1': 'S1', 'p2': 'H10', 'p3': null},
            'banker': {'b1': 'D3', 'b2': 'CK', 'b3': null},
          },
        });
        fake.trigger('desk:4:dealCard', {
          'cards': {
            'player': {'p1': 'S1', 'p2': 'H10', 'p3': 'C2'},
            'banker': {'b1': 'D3', 'b2': 'CK', 'b3': null},
          },
        });
        fake.trigger('desk:4:deleteLastCard', {'position': 'p3'});
        fake.trigger('desk:4:deleteLastCard', {'position': 'shoe'});
        fake.trigger('desk:6:dealCard', {'dragon': 'SA', 'tiger': null});
        fake.trigger('desk:6:dealCard', {'dragon': 'SA', 'tiger': 'H1'});
        fake.trigger('desk:6:deleteLastCard', {'position': 'p1'});
        fake.trigger('desk:9:dealCard', {
          'cards': {
            'player': {'p1': 'S2'},
            'banker': {},
          },
        });
        fake.trigger('member_balance:change', {'userId': 15, 'balance': 2970});
        fake.trigger('member_balance:change', {'balance': 1});
        fake.trigger('online_player:force_logout', 15);
        fake.trigger('online_player:force_logout', {
          'userId': 15,
          'reason': 'session_superseded',
          'supersededIp': '10.0.0.8',
          'tokenVersion': 3,
        });

        expect(cards, hasLength(5));
        expect(service.cardSnapshotFor(4)?.slots['p1'], 'S1');
        expect(service.cardSnapshotFor(4)?.slots['p2'], 'H10');
        expect(service.cardSnapshotFor(4)?.slots['p3'], isNull);
        expect(
          service.cardSnapshotFor(4)?.slots.containsKey('dragon'),
          isFalse,
        );
        expect(service.cardSnapshotFor(6)?.kind, DeskCardKind.longhu);
        expect(service.cardSnapshotFor(6)?.slots['dragon'], 'SA');
        expect(service.cardSnapshotFor(6)?.slots['tiger'], 'H1');
        expect(service.cardSnapshotFor(6)?.slots.containsKey('p1'), isFalse);
        expect(service.cardSnapshotFor(9), isNull);
        expect(balances.single.balance, 2970);
        expect(logouts, hasLength(2));
        expect(logouts.first.userId, 15);
        expect(logouts.first.reason, isNull);
        expect(logouts.last.reason, 'session_superseded');
        expect(logouts.last.supersededIp, '10.0.0.8');
        expect(logouts.last.tokenVersion, 3);
        expect(service.claimForceLogout(logouts.last), isTrue);
        expect(service.claimForceLogout(logouts.last), isFalse);
        expect(errors, isNotEmpty);
        expect(fake.anyListenerCount, 1);

        service.forgetCardSnapshot(4);
        expect(service.cardSnapshotFor(4), isNull);
        expect(cards.last.kind, DeskCardKind.empty);

        await cardSub.cancel();
        await balanceSub.cancel();
        await logoutSub.cancel();
        await errorSub.cancel();
        service.dispose();
      },
    );
  });
}

class _FakeSocket implements LobbySocketConnection {
  final Map<String, List<void Function(dynamic)>> _listeners = {};
  final List<void Function(String, dynamic)> _anyListeners = [];

  @override
  bool connected = false;
  int connectCalls = 0;
  int disposeCalls = 0;
  void Function(dynamic)? disconnectHandler;
  final List<MapEntry<String, dynamic>> emitted = [];

  int get anyListenerCount => _anyListeners.length;

  @override
  void connect() => connectCalls++;

  @override
  void disconnect() => connected = false;

  @override
  void dispose() => disposeCalls++;

  @override
  void emit(String event, [dynamic data]) {
    emitted.add(MapEntry(event, data));
  }

  @override
  void on(String event, void Function(dynamic) handler) {
    _listeners.putIfAbsent(event, () => []).add(handler);
    if (event == 'disconnect') disconnectHandler = handler;
  }

  @override
  void off(String event, void Function(dynamic) handler) {
    _listeners[event]?.remove(handler);
  }

  @override
  void onAny(void Function(String event, dynamic payload) handler) {
    _anyListeners.add(handler);
  }

  @override
  void offAny(void Function(String event, dynamic payload) handler) {
    _anyListeners.remove(handler);
  }

  @override
  void onManagerEvent(String event, void Function(dynamic) handler) {
    on(event, handler);
  }

  @override
  void offManagerEvent(String event, void Function(dynamic) handler) {
    off(event, handler);
  }

  void trigger(String event, [dynamic payload]) {
    if (event == 'connect') connected = true;
    if (event == 'disconnect') connected = false;
    for (final listener in List.of(_listeners[event] ?? [])) {
      listener(payload);
    }
    for (final listener in List.of(_anyListeners)) {
      listener(event, payload);
    }
  }
}
