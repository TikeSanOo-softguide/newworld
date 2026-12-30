import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:newsworld/core/network/api_client.dart';
import 'package:newsworld/core/network/network_connectivity.dart';
import 'package:newsworld/core/storage/secure_storage.dart';
import 'package:newsworld/features/game_detail/detail_status_notice.dart';
import 'package:newsworld/features/game_detail/game_table_detail_page.dart';
import 'package:newsworld/features/lobby/realtime/lobby_socket_service.dart';
import 'package:newsworld/features/lobby/realtime/monotonic_clock.dart';
import 'package:newsworld/features/preload/lobby_preload.dart';

void main() {
  testWidgets(
    'offline cutoff freezes countdown, suppresses load error banner, and keeps layout unchanged',
    (tester) async {
      final harness = await _openDetail(
        tester,
        status: 'betting',
        seconds: 13,
      );

      final videoRectOnline = tester.getRect(
        find.byKey(const ValueKey('detail-portrait-video')),
      );
      final bettingRectOnline = tester.getRect(
        find.byKey(const ValueKey('detail-portrait-betting')),
      );
      final roadmapRectOnline = tester.getRect(
        find.byKey(const ValueKey('detail-portrait-roadmap')),
      );
      expect(find.text('13'), findsOneWidget);

      // Trigger a refresh failure just as internet is cut off.
      harness.client.failWithClientException = true;
      harness.socket.trigger('desk:4:updateStatus', 'betting');
      await tester.pump();

      harness.source.emit(const [ConnectivityResult.none]);
      harness.service.suspendForNetwork();
      await _settlePumps(tester);

      // Single offline notice is shown; no load error banner shifts the UI.
      expect(find.text(detailNetworkOfflineNoticeText), findsWidgets);
      expect(find.text('无法连接服务器，请稍后重试'), findsNothing);
      expect(
        tester.getRect(find.byKey(const ValueKey('detail-portrait-video'))),
        videoRectOnline,
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('detail-portrait-betting'))),
        bettingRectOnline,
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('detail-portrait-roadmap'))),
        roadmapRectOnline,
      );

      // Countdown stays frozen at 13 even as time passes and socket events arrive.
      harness.socket.trigger('desk:4:updateTimer', 9);
      for (var i = 0; i < 3; i++) {
        harness.clock.elapsed += const Duration(seconds: 1);
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('13'), findsOneWidget);
      expect(find.text('9'), findsNothing);
      expect(find.text('10'), findsNothing);

      // Restore connectivity while holding HTTP response to verify frozen
      // countdown does not continue locally before latest server state arrives.
      harness.client.failWithClientException = false;
      harness.client.seconds = 7;
      harness.client.holdDetailLoad = Completer<void>();
      harness.probe.reachable = true;
      harness.source.emit(const [ConnectivityResult.wifi]);
      harness.service.resumeAfterNetwork(
        token: 'member-jwt',
        deskIds: const [4],
      );
      await tester.pump();
      for (var i = 0; i < 2; i++) {
        harness.clock.elapsed += const Duration(seconds: 1);
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('13'), findsOneWidget);

      // Release latest server state: countdown jumps to 7 and ticks down to 6.
      harness.client.holdDetailLoad!.complete();
      await _settlePumps(tester);
      expect(find.text(detailNetworkOfflineNoticeText), findsNothing);
      expect(find.text('无法连接服务器，请稍后重试'), findsNothing);
      expect(find.text('7'), findsOneWidget);
      expect(harness.socket.connectCalls, greaterThanOrEqualTo(2));

      expect(
        tester.getRect(find.byKey(const ValueKey('detail-portrait-video'))),
        videoRectOnline,
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('detail-portrait-betting'))),
        bettingRectOnline,
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('detail-portrait-roadmap'))),
        roadmapRectOnline,
      );

      harness.clock.elapsed += const Duration(seconds: 1);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('6'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'preserves genuine non-network API errors on desk refresh and clears on success',
    (tester) async {
      final harness = await _openDetail(
        tester,
        status: 'dealing',
        seconds: 0,
      );

      harness.client.failWithApiError = true;
      harness.socket.trigger('desk:4:updateStatus', 'betting');
      await _settlePumps(tester);

      expect(find.text('服务器维护中'), findsOneWidget);

      harness.client.failWithApiError = false;
      await tester.tap(find.text('重试'));
      await _settlePumps(tester);

      expect(find.text('服务器维护中'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<
  ({
    _RecoveryClient client,
    _RecoverySocket socket,
    LobbySocketService service,
    _FakeNetworkStatusSource source,
    _FakeReachabilityProbe probe,
    _FakeMonotonicClock clock,
  })
>
_openDetail(
  WidgetTester tester, {
  String status = 'active',
  int seconds = 0,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final source = _FakeNetworkStatusSource()
    ..results = const [ConnectivityResult.wifi];
  final probe = _FakeReachabilityProbe()..reachable = true;
  final clock = _FakeMonotonicClock();
  final socket = _RecoverySocket();
  final service = LobbySocketService(
    apiBaseUrl: 'https://api.example.test/api',
    socketFactory: (_, _) => socket,
  );
  final client = _RecoveryClient()
    ..status = status
    ..seconds = seconds;

  addTearDown(() async {
    service.dispose();
    await source.dispose();
  });
  service.connect(token: 'member-jwt', deskIds: const [4, 5]);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(
          ApiClient(client: client, baseUrl: 'https://api.example.test/api'),
        ),
        secureStorageProvider.overrideWithValue(_RecoveryStorage()),
        lobbySocketServiceProvider.overrideWithValue(service),
        lobbyPreloadProvider.overrideWith(_RecoveryPreload.new),
        networkStatusSourceProvider.overrideWithValue(source),
        networkReachabilityProbeProvider.overrideWithValue(probe),
        monotonicClockProvider.overrideWithValue(clock),
      ],
      child: const MaterialApp(home: GameTableDetailPage(deskId: 4)),
    ),
  );
  await _settlePumps(tester);
  expect(find.text('A1'), findsOneWidget);
  return (
    client: client,
    socket: socket,
    service: service,
    source: source,
    probe: probe,
    clock: clock,
  );
}

Future<void> _settlePumps(WidgetTester tester) async {
  for (var index = 0; index < 16; index++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

class _FakeNetworkStatusSource implements NetworkStatusSource {
  final StreamController<List<ConnectivityResult>> _controller =
      StreamController<List<ConnectivityResult>>.broadcast(sync: true);

  List<ConnectivityResult> results = const [ConnectivityResult.none];

  @override
  Stream<List<ConnectivityResult>> get changes => _controller.stream;

  @override
  Future<List<ConnectivityResult>> check() async => results;

  void emit(List<ConnectivityResult> next) {
    results = next;
    _controller.add(next);
  }

  Future<void> dispose() => _controller.close();
}

class _FakeReachabilityProbe implements NetworkReachabilityProbe {
  bool reachable = true;

  @override
  Future<bool> isReachable() async => reachable;
}

class _FakeMonotonicClock implements MonotonicClock {
  @override
  Duration elapsed = Duration.zero;
}

class _RecoveryClient extends http.BaseClient {
  String status = 'active';
  int seconds = 0;
  bool failWithClientException = false;
  bool failWithApiError = false;
  Completer<void>? holdDetailLoad;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (path == '/api/user/desks' || path == '/api/user/last_round_status/4') {
      final gate = holdDetailLoad;
      if (gate != null && !gate.isCompleted) {
        await gate.future;
      }
      if (failWithClientException) {
        throw http.ClientException('network down', request.url);
      }
      if (failWithApiError) {
        return _json({'success': false, 'message': '服务器维护中'}, status: 500);
      }
    }

    if (path == '/api/user/desks') {
      return _json({
        'success': true,
        'data': {
          'desks': [
            {
              'id': 4,
              'name': 'A1',
              'game_id': 2,
              'game': {'id': 2, 'type': 'BACCARAT', 'name': '百家乐'},
              'desk_type': 'baccarat',
              'status': status,
              'online_betting_count_down': 20,
              'min_bet': 10,
              'max_bet': 50000,
              'last_session': {'id': 90, 'session_no': 24933},
              'last_round': {
                'id': 2,
                'round_no': 1,
                'status': status,
                'remaining_seconds': seconds,
              },
              'results': const [],
              'cameras': const [],
            },
          ],
        },
      });
    }
    if (path == '/api/user/results_by_desk/4') {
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
    if (path == '/api/user/last_round_status/4') {
      return _json({
        'success': true,
        'data': {
          'lastRound': {'status': status},
          'remaining_seconds': seconds,
        },
      });
    }
    if (path == '/api/user/profile') {
      return _json({
        'success': true,
        'data': {
          'user': {'id': 42, 'balance': 2000},
          'result_rate_limits': const [],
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

  http.StreamedResponse _json(Map<String, dynamic> body, {int status = 200}) {
    final bytes = utf8.encode(jsonEncode(body));
    return http.StreamedResponse(
      Stream<List<int>>.value(bytes),
      status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }
}

class _RecoverySocket implements LobbySocketConnection {
  final Map<String, List<void Function(dynamic)>> _listeners = {};
  final List<void Function(String, dynamic)> _any = [];
  bool _connected = false;
  int connectCalls = 0;

  @override
  bool get connected => _connected;

  @override
  void on(String event, void Function(dynamic) handler) {
    _listeners.putIfAbsent(event, () => []).add(handler);
  }

  @override
  void off(String event, void Function(dynamic) handler) {
    _listeners[event]?.remove(handler);
  }

  @override
  void onAny(void Function(String event, dynamic payload) handler) {
    _any.add(handler);
  }

  @override
  void offAny(void Function(String event, dynamic payload) handler) {
    _any.remove(handler);
  }

  @override
  void onManagerEvent(String event, void Function(dynamic) handler) {}

  @override
  void offManagerEvent(String event, void Function(dynamic) handler) {}

  @override
  void connect() {
    connectCalls++;
    _connected = true;
    trigger('connect', null);
  }

  @override
  void disconnect() {
    _connected = false;
    trigger('disconnect', 'io client disconnect');
  }

  @override
  void dispose() {
    _listeners.clear();
    _any.clear();
  }

  @override
  void emit(String event, [dynamic data]) {}

  void trigger(String event, dynamic data) {
    final handlers = List<void Function(dynamic)>.from(
      _listeners[event] ?? const [],
    );
    for (final handler in handlers) {
      handler(data);
    }
    for (final handler in List.of(_any)) {
      handler(event, data);
    }
  }
}

class _RecoveryStorage extends SecureStorage {
  _RecoveryStorage() : super(const FlutterSecureStorage());

  @override
  Future<String?> getAuthToken() async => 'member-jwt';

  @override
  Future<String?> getCsrfToken() async => 'csrf';

  @override
  Future<String?> getUserId() async => '42';

  @override
  Future<bool> getTrialUser() async => false;

  @override
  Future<String> getBalance() async => '2000';

  @override
  Future<void> setBalance(String? balance) async {}

  @override
  Future<void> clearSession() async {}
}

class _RecoveryPreload extends LobbyPreloadNotifier {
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
    ],
    cameras: [],
    parameterSettings: [
      {'key': 'web_bet_announcement', 'value': '欢迎光临'},
    ],
    failures: [],
  );
}
