import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:newsworld/core/network/api_client.dart';
import 'package:newsworld/core/router/app_router.dart';
import 'package:newsworld/core/storage/local_storage.dart';
import 'package:newsworld/core/storage/secure_storage.dart';
import 'package:newsworld/features/auth/auth_service.dart';
import 'package:newsworld/features/auth/no_bet_auto_logout_watcher.dart';
import 'package:newsworld/features/game_detail/game_table_detail_page.dart';
import 'package:newsworld/features/lobby/models/lobby_round_result.dart';
import 'package:newsworld/features/lobby/realtime/lobby_socket_service.dart';
import 'package:newsworld/features/preload/lobby_preload.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('opening Detail publishes the successfully loaded desk', (
    tester,
  ) async {
    final harness = await _openDetail(tester, deskId: 4);

    expect(_watcher(harness).activeDeskId, 4);
    expect(_watcher(harness).sessionActive, isTrue);
    await _closeDetail(tester, harness);
  });

  testWidgets(
    'successful table switch publishes the new desk and keeps count',
    (tester) async {
      final harness = await _openDetail(tester, deskId: 4);
      _countNoBet(harness, deskId: 4, roundId: 1);
      expect(_watcher(harness).consecutiveNoBetResults, 1);

      await _switchTo(tester, 'A2');

      expect(find.text('A2'), findsOneWidget);
      expect(_watcher(harness).activeDeskId, 5);
      expect(_watcher(harness).consecutiveNoBetResults, 1);
      await _closeDetail(tester, harness);
    },
  );

  testWidgets('leaving Detail clears the active desk and keeps the count', (
    tester,
  ) async {
    final harness = await _openDetail(tester, deskId: 4, useRouter: true);
    _countNoBet(harness, deskId: 4, roundId: 1);

    await tester.tap(find.byKey(const ValueKey('video-rail-back')));
    await _settlePumps(tester);

    expect(find.text('Lobby'), findsOneWidget);
    expect(_watcher(harness).activeDeskId, isNull);
    expect(_watcher(harness).consecutiveNoBetResults, 1);

    harness.container
        .read(noBetAutoLogoutWatcherProvider.notifier)
        .processResult(
          const LobbyRoundResult(deskId: 9, roundId: 3, key: 'banker'),
        );
    expect(_watcher(harness).consecutiveNoBetResults, 2);
    await _closeDetail(tester, harness);
  });

  testWidgets('system back clears the active desk without resetting count', (
    tester,
  ) async {
    final harness = await _openDetail(
      tester,
      deskId: 4,
      useRouter: true,
      pushFromLobby: true,
    );
    _countNoBet(harness, deskId: 4, roundId: 1);

    await tester.binding.handlePopRoute();
    await _settlePumps(tester);

    expect(find.text('Lobby'), findsOneWidget);
    expect(_watcher(harness).activeDeskId, isNull);
    expect(_watcher(harness).consecutiveNoBetResults, 1);
    await _closeDetail(tester, harness);
  });

  testWidgets('logout still clears the watcher session', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final harness = await _openDetail(
      tester,
      deskId: 4,
      preferences: preferences,
    );
    _countNoBet(harness, deskId: 4, roundId: 1);

    await harness.container
        .read(authServiceProvider)
        .logout(waitForRemote: false);
    await tester.pump();

    final state = _watcher(harness);
    expect(state.sessionActive, isFalse);
    expect(state.activeDeskId, isNull);
    expect(state.consecutiveNoBetResults, 0);
    await _closeDetail(tester, harness);
  });

  testWidgets(
    'an older Detail disposal cannot clear a newer Detail active desk',
    (tester) async {
      final harness = await _openDetail(tester, deskId: 4);
      expect(_watcher(harness).activeDeskId, 4);

      harness.container
          .read(noBetAutoLogoutWatcherProvider.notifier)
          .setActiveDesk(5);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      expect(
        harness.container.read(noBetAutoLogoutWatcherProvider).activeDeskId,
        5,
      );
      await _closeDetail(tester, harness, alreadyUnmounted: true);
    },
  );

  testWidgets('failed table switching does not replace the active desk', (
    tester,
  ) async {
    final harness = await _openDetail(tester, deskId: 4);
    harness.client.failDesk5 = true;

    await _switchTo(tester, 'A2');

    expect(find.text('A1'), findsOneWidget);
    expect(_watcher(harness).activeDeskId, 4);
    await _closeDetail(tester, harness);
  });
}

NoBetAutoLogoutState _watcher(_LifecycleHarness harness) {
  return harness.container.read(noBetAutoLogoutWatcherProvider);
}

void _countNoBet(
  _LifecycleHarness harness, {
  required int deskId,
  required int roundId,
}) {
  harness.container
      .read(noBetAutoLogoutWatcherProvider.notifier)
      .processResult(
        LobbyRoundResult(deskId: deskId, roundId: roundId, key: 'banker'),
      );
}

Future<_LifecycleHarness> _openDetail(
  WidgetTester tester, {
  required int deskId,
  bool useRouter = false,
  bool pushFromLobby = false,
  SharedPreferences? preferences,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final socket = _LifecycleSocket();
  final service = LobbySocketService(
    apiBaseUrl: 'https://api.example.test/api',
    socketFactory: (_, _) => socket,
  );
  final client = _LifecycleClient();
  addTearDown(service.dispose);
  service.connect(token: 'member-jwt', deskIds: const [4, 5]);

  final router = useRouter
      ? _detailRouter(deskId, startAtLobby: pushFromLobby)
      : null;
  if (router != null) addTearDown(router.dispose);
  final container = ProviderContainer(
    overrides: [
      apiClientProvider.overrideWithValue(
        ApiClient(client: client, baseUrl: 'https://api.example.test/api'),
      ),
      secureStorageProvider.overrideWithValue(_LifecycleStorage()),
      lobbySocketServiceProvider.overrideWithValue(service),
      lobbyPreloadProvider.overrideWith(_LifecyclePreload.new),
      if (preferences != null)
        sharedPreferencesProvider.overrideWithValue(preferences),
    ],
  );
  container
      .read(noBetAutoLogoutWatcherProvider.notifier)
      .startSession(token: 'member-jwt', memberUserId: 42);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: router != null
          ? MaterialApp.router(routerConfig: router)
          : MaterialApp(home: GameTableDetailPage(deskId: deskId)),
    ),
  );
  if (pushFromLobby) {
    router!.push('${AppRoutes.baccaratDetail}/$deskId');
  }
  await _settlePumps(tester);
  expect(find.text('A1'), findsOneWidget);
  return _LifecycleHarness(
    client: client,
    container: container,
    service: service,
  );
}

GoRouter _detailRouter(int deskId, {bool startAtLobby = false}) {
  return GoRouter(
    initialLocation: startAtLobby
        ? AppRoutes.lobby
        : '${AppRoutes.baccaratDetail}/$deskId',
    routes: [
      GoRoute(
        path: AppRoutes.lobby,
        builder: (context, state) => const Text('Lobby'),
      ),
      GoRoute(
        path: '${AppRoutes.baccaratDetail}/:deskId',
        builder: (context, state) => GameTableDetailPage(
          deskId: int.tryParse(state.pathParameters['deskId'] ?? '') ?? 0,
        ),
      ),
    ],
  );
}

Future<void> _switchTo(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('切换台桌'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
  await tester.tap(find.text(label));
  await _settlePumps(tester);
}

Future<void> _settlePumps(WidgetTester tester) async {
  for (var index = 0; index < 16; index++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

class _LifecycleHarness {
  const _LifecycleHarness({
    required this.client,
    required this.container,
    required this.service,
  });

  final _LifecycleClient client;
  final ProviderContainer container;
  final LobbySocketService service;
}

Future<void> _closeDetail(
  WidgetTester tester,
  _LifecycleHarness harness, {
  bool alreadyUnmounted = false,
}) async {
  if (!alreadyUnmounted) {
    await tester.pumpWidget(const SizedBox.shrink());
  }
  await tester.pump();
  await tester.pump(Duration.zero);
  harness.container.dispose();
}

class _LifecycleClient extends http.BaseClient {
  bool failDesk5 = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (path == '/api/user/desks') {
      final desks = <Map<String, Object?>>[
        _deskJson(id: 4, name: 'A1'),
        if (!failDesk5) _deskJson(id: 5, name: 'A2'),
      ];
      return _json({
        'success': true,
        'data': {'desks': desks},
      });
    }
    if (path == '/api/user/results_by_desk/4' ||
        path == '/api/user/results_by_desk/5') {
      return _json({
        'success': true,
        'data': {
          'results': [
            {'id': 1, 'key': 'player', 'name': '闲', 'ratio': 1, 'position': 1},
            {
              'id': 2,
              'key': 'banker',
              'name': '庄',
              'ratio': 0.95,
              'position': 2,
            },
            {'id': 3, 'key': 'tie', 'name': '和', 'ratio': 8, 'position': 3},
          ],
        },
      });
    }
    if (path == '/api/user/last_round_status/4' ||
        path == '/api/user/last_round_status/5') {
      return _json({
        'success': true,
        'data': {
          'lastRound': {'status': 'active'},
          'remaining_seconds': 0,
        },
      });
    }
    if (path == '/api/user/profile') {
      return _json({
        'success': true,
        'data': {
          'user': {'id': 42, 'balance': 2000},
        },
      });
    }
    if (path.startsWith('/api/user/confirm_bets/')) {
      return _json({
        'success': true,
        'data': {'confirmedBets': const {}, 'totalBetAmount': 0},
      });
    }
    if (path.startsWith('/api/user/round_pool_totals/')) {
      return _json({
        'success': true,
        'data': {
          'round_id': 2,
          'pool_type': 'baccarat',
          'totals': const {},
          'display_totals': const {},
        },
      });
    }
    return _json({'success': true, 'data': const <String, dynamic>{}});
  }

  Map<String, Object?> _deskJson({required int id, required String name}) {
    return {
      'id': id,
      'name': name,
      'game_id': 2,
      'game': {'id': 2, 'type': 'BACCARAT', 'name': '百家乐'},
      'desk_type': 'baccarat',
      'status': 'active',
      'online_betting_count_down': 20,
      'min_bet': 10,
      'max_bet': 50000,
      'last_session': {'id': 90, 'session_no': 24933},
      'last_round': {
        'id': 2,
        'round_no': 1,
        'status': 'active',
        'remaining_seconds': 0,
      },
      'results': const [],
      'cameras': const [],
    };
  }

  http.StreamedResponse _json(Map<String, dynamic> body, {int status = 200}) {
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
      status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }
}

class _LifecycleStorage extends SecureStorage {
  _LifecycleStorage() : super(const FlutterSecureStorage());

  @override
  Future<String?> getAuthToken() async => 'member-jwt';

  @override
  Future<String?> getCsrfToken() async => 'csrf-token';

  @override
  Future<String?> getUserId() async => '42';

  @override
  Future<bool> getTrialUser() async => false;

  @override
  Future<void> setBalance(String? balance) async {}

  @override
  Future<void> clearSession() async {}
}

class _LifecyclePreload extends LobbyPreloadNotifier {
  @override
  LobbySnapshot build() => const LobbySnapshot(
    games: [
      {'id': 2, 'type': 'BACCARAT'},
    ],
    desks: [
      {
        'id': 4,
        'game_id': 2,
        'name': 'A1',
        'game': {'type': 'BACCARAT', 'name': '百家乐'},
        'results': [
          {'round_id': 1, 'key': 'banker'},
        ],
      },
      {
        'id': 5,
        'game_id': 2,
        'name': 'A2',
        'game': {'type': 'BACCARAT', 'name': '百家乐'},
        'results': [
          {'round_id': 1, 'key': 'player'},
        ],
      },
    ],
    cameras: [],
    parameterSettings: [],
    failures: [],
  );
}

class _LifecycleSocket implements LobbySocketConnection {
  @override
  bool get connected => true;

  @override
  void connect() {}

  @override
  void disconnect() {}

  @override
  void dispose() {}

  @override
  void emit(String event, [dynamic data]) {}

  @override
  void on(String event, void Function(dynamic) handler) {}

  @override
  void off(String event, void Function(dynamic) handler) {}

  @override
  void onAny(void Function(String event, dynamic payload) handler) {}

  @override
  void offAny(void Function(String event, dynamic payload) handler) {}

  @override
  void onManagerEvent(String event, void Function(dynamic) handler) {}

  @override
  void offManagerEvent(String event, void Function(dynamic) handler) {}
}
