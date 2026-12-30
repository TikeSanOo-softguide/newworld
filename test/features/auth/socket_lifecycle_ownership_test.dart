import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:newsworld/core/network/api_client.dart';
import 'package:newsworld/core/network/network_connectivity.dart';
import 'package:newsworld/core/router/app_router.dart';
import 'package:newsworld/core/storage/local_storage.dart';
import 'package:newsworld/core/storage/secure_storage.dart';
import 'package:newsworld/features/auth/authenticated_session_host.dart';
import 'package:newsworld/features/auth/auth_service.dart';
import 'package:newsworld/features/auth/no_bet_auto_logout_watcher.dart';
import 'package:newsworld/features/game_detail/game_table_detail_page.dart';
import 'package:newsworld/features/lobby/lobby_page.dart';
import 'package:newsworld/features/lobby/models/lobby_round_result.dart';
import 'package:newsworld/features/lobby/realtime/live_table_events.dart';
import 'package:newsworld/features/lobby/realtime/lobby_socket_service.dart';
import 'package:newsworld/features/lobby/supported_desk_ids.dart';
import 'package:newsworld/features/preload/lobby_preload.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('supported lobby desks stay watched with the open desk', () {
    const snapshot = LobbySnapshot(
      games: [
        {'id': 2, 'type': 'BACCARAT'},
      ],
      desks: [
        {
          'id': 4,
          'game_id': 2,
          'game': {'type': 'BACCARAT'},
        },
        {
          'id': 5,
          'game_id': 2,
          'game': {'type': 'BACCARAT'},
        },
      ],
      cameras: [],
      parameterSettings: [],
      failures: [],
    );

    expect(supportedLobbyDeskIds(snapshot), {4, 5});
    expect(supportedLobbyDeskIds(snapshot, activeDeskId: 9), {4, 5, 9});
  });

  test('no-bet counting uses any watched desk until a desk is active', () {
    final socket = _CountingSocketService();
    final container = ProviderContainer(
      overrides: [lobbySocketServiceProvider.overrideWithValue(socket)],
    );
    addTearDown(container.dispose);
    addTearDown(socket.dispose);

    final watcher = container.read(noBetAutoLogoutWatcherProvider.notifier);
    watcher.startSession(token: 'member-jwt', memberUserId: 42);
    socket.emitResult(
      const LobbyRoundResult(deskId: 4, roundId: 1, key: 'banker'),
    );
    socket.emitResult(
      const LobbyRoundResult(deskId: 5, roundId: 1, key: 'player'),
    );
    expect(
      container.read(noBetAutoLogoutWatcherProvider).consecutiveNoBetResults,
      2,
    );

    watcher.setActiveDesk(4);
    socket.emitResult(
      const LobbyRoundResult(deskId: 5, roundId: 2, key: 'tie'),
    );
    expect(
      container.read(noBetAutoLogoutWatcherProvider).consecutiveNoBetResults,
      2,
    );
  });

  testWidgets(
    'host owns connect and pages only declare watch requirements',
    (tester) async {
      final harness = await _openApp(tester, location: AppRoutes.lobby);
      expect(
        harness.service.connectCallers,
        contains('authenticated_session_host'),
      );
      expect(harness.service.connectCallers, isNot(contains('lobby_page')));
      expect(harness.service.lastDeskIds, containsAll(<int>[4, 5]));

      await tester.tap(find.text('A1'));
      await _settlePumps(tester);
      expect(find.byType(GameTableDetailPage), findsOneWidget);
      expect(find.byType(LobbyPage, skipOffstage: false), findsOneWidget);
      expect(
        harness.service.connectCallers,
        isNot(contains('game_table_detail_page')),
      );
      expect(harness.service.lastDeskIds, containsAll(<int>[4, 5]));
    },
  );

  testWidgets(
    'lobby stays mounted under detail and keeps its result subscription',
    (tester) async {
      final harness = await _openApp(tester, location: AppRoutes.lobby);
      expect(find.byType(LobbyPage), findsOneWidget);

      await tester.tap(find.text('A1'));
      await _settlePumps(tester);

      expect(find.byType(LobbyPage, skipOffstage: false), findsOneWidget);
      expect(find.byType(GameTableDetailPage), findsOneWidget);
      expect(harness.service.connected, isTrue);

      await tester.binding.handlePopRoute();
      await _settlePumps(tester);
      expect(find.byType(LobbyPage), findsOneWidget);
      expect(find.byType(GameTableDetailPage), findsNothing);
      expect(harness.service.connected, isTrue);
    },
  );

  testWidgets(
    'in-page table switch updates the watched desk without a new route',
    (tester) async {
      final harness = await _openApp(
        tester,
        location: '${AppRoutes.baccaratDetail}/4',
        includeLobby: false,
      );
      expect(find.text('A1'), findsOneWidget);
      expect(harness.service.lastDeskIds, contains(4));

      await _switchTo(tester, 'A2');

      expect(find.text('A2'), findsOneWidget);
      expect(
        harness.container.read(noBetAutoLogoutWatcherProvider).activeDeskId,
        5,
      );
      expect(harness.service.lastDeskIds, containsAll(<int>[4, 5]));
      expect(harness.router.state.uri.path, '${AppRoutes.baccaratDetail}/4');
    },
  );

  testWidgets('failed table switch keeps the previous watched desk', (
    tester,
  ) async {
    final harness = await _openApp(
      tester,
      location: '${AppRoutes.baccaratDetail}/4',
      includeLobby: false,
    );
    harness.client.failDesk5 = true;

    await _switchTo(tester, 'A2');

    expect(find.text('A1'), findsOneWidget);
    expect(
      harness.container.read(noBetAutoLogoutWatcherProvider).activeDeskId,
      4,
    );
    expect(harness.service.lastDeskIds, contains(4));
  });

  testWidgets(
    'older detail disposal requesting home cannot hide a newer detail desk watch',
    (tester) async {
      final harness = await _openApp(
        tester,
        location: '${AppRoutes.baccaratDetail}/4',
        includeLobby: false,
      );
      expect(
        harness.container.read(noBetAutoLogoutWatcherProvider).activeDeskId,
        4,
      );

      harness.container
          .read(noBetAutoLogoutWatcherProvider.notifier)
          .setActiveDesk(5);
      harness.service.connect(
        token: 'member-jwt',
        deskIds: const [4, 5],
        diagnosticCaller: 'newer_detail',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(
        harness.container.read(noBetAutoLogoutWatcherProvider).activeDeskId,
        5,
      );
      expect(harness.service.lastDeskIds, containsAll(<int>[4, 5]));
      expect(harness.client.rooms, contains('home'));
    },
  );

  testWidgets(
    'overlapping watch requests keep the last requested desk set',
    (tester) async {
      final harness = await _openApp(tester, location: AppRoutes.lobby);
      harness.service.connect(
        token: 'member-jwt',
        deskIds: const [4],
        diagnosticCaller: 'overlap_a',
      );
      expect(harness.service.lastDeskIds, [4]);
      harness.service.connect(
        token: 'member-jwt',
        deskIds: const [4, 5],
        diagnosticCaller: 'overlap_b',
      );

      expect(harness.service.lastDeskIds, [4, 5]);
    },
  );

  testWidgets(
    'reconnect while a table switch is in flight reloads the current desk',
    (tester) async {
      final harness = await _openApp(
        tester,
        location: '${AppRoutes.baccaratDetail}/4',
        includeLobby: false,
      );
      harness.client.holdDesk5 = Completer<void>();

      await tester.tap(find.byTooltip('切换台桌'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('A2'));
      await tester.pump();

      harness.network.setAvailability(NetworkAvailability.offline);
      await tester.pump();
      harness.network.setAvailability(NetworkAvailability.online);
      await tester.pump();
      await tester.pump();

      expect(
        harness.container.read(noBetAutoLogoutWatcherProvider).activeDeskId,
        4,
      );

      harness.client.holdDesk5!.complete();
      await _settlePumps(tester);
      expect(find.text('A1'), findsOneWidget);
      expect(
        harness.container.read(noBetAutoLogoutWatcherProvider).activeDeskId,
        4,
      );
    },
  );

  testWidgets(
    'logout during an in-flight reconnect does not restore a session',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final storage = _AppStorage();
      final harness = await _openApp(
        tester,
        location: AppRoutes.lobby,
        preferences: preferences,
        storage: storage,
      );

      storage.delayReads = true;
      harness.network.setAvailability(NetworkAvailability.offline);
      await tester.pump();
      harness.network.setAvailability(NetworkAvailability.online);
      await tester.pump();

      final logout = harness.container
          .read(authServiceProvider)
          .logout(waitForRemote: false);
      storage.releaseReads();
      await logout;
      await tester.pump();
      await tester.pump();

      expect(
        harness.container.read(noBetAutoLogoutWatcherProvider).sessionActive,
        isFalse,
      );
      expect(harness.service.connected, isFalse);
    },
  );

  test(
    'a new session ignores callbacks from the previous socket generation',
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
      addTearDown(service.dispose);
      final results = <LobbyRoundResult>[];
      final subscription = service.results.listen(results.add);
      addTearDown(subscription.cancel);

      service.connect(token: 'old-jwt', deskIds: const [4]);
      sockets.single.trigger('connect');
      final staleSocket = sockets.single;
      service.disconnect();
      service.connect(token: 'new-jwt', deskIds: const [4]);
      sockets.last.trigger('connect');

      staleSocket.trigger('desk:4:updateResult', {
        'round_id': 9,
        'result': 'banker',
      });
      expect(results, isEmpty);

      sockets.last.trigger('desk:4:updateResult', {
        'round_id': 10,
        'result': 'player',
      });
      expect(results.single.roundId, 10);
    },
  );

  test('duplicate force-logout events are claimed independently', () async {
    final fake = _FakeSocket();
    final service = LobbySocketService(
      apiBaseUrl: 'https://api.example.test/api',
      socketFactory: (_, _) => fake,
    );
    addTearDown(service.dispose);
    final events = <MemberForceLogout>[];
    final subscription = service.forceLogouts.listen(events.add);
    addTearDown(subscription.cancel);

    service.connect(token: 'member-jwt', deskIds: const [4]);
    fake.trigger('connect');
    fake.trigger('online_player:force_logout', {'userId': 42});
    fake.trigger('online_player:force_logout', {'userId': 42});

    expect(events, hasLength(2));
    expect(service.claimForceLogout(events.first), isFalse);
    expect(service.claimForceLogout(events.last), isTrue);
    expect(service.claimForceLogout(events.last), isFalse);
  });

  testWidgets(
    'lobby does not connect the session socket when the session is inactive',
    (tester) async {
      final harness = await _openApp(
        tester,
        location: AppRoutes.lobby,
        startSession: false,
      );
      expect(harness.service.connectCallers, isEmpty);
      expect(
        harness.container.read(noBetAutoLogoutWatcherProvider).sessionActive,
        isFalse,
      );
    },
  );
}

Future<_AppHarness> _openApp(
  WidgetTester tester, {
  required String location,
  bool includeLobby = true,
  bool startSession = true,
  SharedPreferences? preferences,
  _AppStorage? storage,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final socket = _FakeSocket();
  final service = _RecordingSocketService(socket);
  final client = _AppClient();
  final network = _ControlledNetworkNotifier(NetworkAvailability.online);
  final resolvedStorage = storage ?? _AppStorage();
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const Text('Login'),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            AuthenticatedSessionHost(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.lobby,
            builder: (context, state) =>
                includeLobby ? const LobbyPage() : const Text('Lobby'),
          ),
          GoRoute(
            path: '${AppRoutes.baccaratDetail}/:deskId',
            name: 'gameTableDetail',
            builder: (context, state) => GameTableDetailPage(
              deskId: int.tryParse(state.pathParameters['deskId'] ?? '') ?? 0,
            ),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  addTearDown(service.dispose);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
  });

  final container = ProviderContainer(
    overrides: [
      apiClientProvider.overrideWithValue(
        ApiClient(client: client, baseUrl: 'https://api.example.test/api'),
      ),
      secureStorageProvider.overrideWithValue(resolvedStorage),
      lobbySocketServiceProvider.overrideWithValue(service),
      lobbyPreloadProvider.overrideWith(_AppPreload.new),
      networkConnectivityProvider.overrideWith(() => network),
      appRouterProvider.overrideWithValue(router),
      if (preferences != null)
        sharedPreferencesProvider.overrideWithValue(preferences),
    ],
  );
  addTearDown(container.dispose);
  if (startSession) {
    container
        .read(noBetAutoLogoutWatcherProvider.notifier)
        .startSession(token: 'member-jwt', memberUserId: 42);
  }

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await _settlePumps(tester);
  return _AppHarness(
    client: client,
    container: container,
    service: service,
    socket: socket,
    network: network,
    router: router,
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
  for (var index = 0; index < 20; index++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

class _AppHarness {
  const _AppHarness({
    required this.client,
    required this.container,
    required this.service,
    required this.socket,
    required this.network,
    required this.router,
  });

  final _AppClient client;
  final ProviderContainer container;
  final _RecordingSocketService service;
  final _FakeSocket socket;
  final _ControlledNetworkNotifier network;
  final GoRouter router;
}

class _RecordingSocketService extends LobbySocketService {
  _RecordingSocketService(this.fake)
    : super(
        apiBaseUrl: 'https://api.example.test/api',
        socketFactory: (_, _) => fake,
      ) {
    _countedResults = StreamController<LobbyRoundResult>.broadcast(
      sync: true,
      onListen: () {
        _forward ??= super.results.listen((result) {
          if (!_countedResults.isClosed) _countedResults.add(result);
        });
      },
    );
  }

  final _FakeSocket fake;
  late final StreamController<LobbyRoundResult> _countedResults;
  StreamSubscription<LobbyRoundResult>? _forward;
  final connectCallers = <String>[];
  List<int> lastDeskIds = const [];

  @override
  Stream<LobbyRoundResult> get results => _countedResults.stream;

  @override
  void connect({
    required String token,
    required Iterable<int> deskIds,
    String diagnosticCaller = 'direct',
    bool? diagnosticSessionActive,
  }) {
    connectCallers.add(diagnosticCaller);
    lastDeskIds = deskIds.toList()..sort();
    super.connect(
      token: token,
      deskIds: deskIds,
      diagnosticCaller: diagnosticCaller,
      diagnosticSessionActive: diagnosticSessionActive,
    );
  }

  @override
  void updateDeskIds(Iterable<int> deskIds) {
    lastDeskIds = deskIds.where((id) => id > 0).toList()..sort();
    super.updateDeskIds(deskIds);
  }

  void emitResult(LobbyRoundResult result) => _countedResults.add(result);

  @override
  void dispose() {
    unawaited(_forward?.cancel());
    unawaited(_countedResults.close());
    super.dispose();
  }
}

class _CountingSocketService extends LobbySocketService {
  _CountingSocketService()
    : super(apiBaseUrl: 'https://api.example.test/api') {
    _results = StreamController<LobbyRoundResult>.broadcast(sync: true);
  }

  late final StreamController<LobbyRoundResult> _results;

  @override
  Stream<LobbyRoundResult> get results => _results.stream;

  void emitResult(LobbyRoundResult result) => _results.add(result);

  @override
  void dispose() {
    unawaited(_results.close());
    super.dispose();
  }
}

class _ControlledNetworkNotifier extends NetworkConnectivityNotifier {
  _ControlledNetworkNotifier(this.initial);

  final NetworkAvailability initial;

  @override
  NetworkConnectivityState build() =>
      NetworkConnectivityState(availability: initial);

  void setAvailability(NetworkAvailability availability) {
    if (state.availability == availability) return;
    state = NetworkConnectivityState(
      availability: availability,
      transitionId: state.transitionId + 1,
    );
  }
}

class _AppStorage extends SecureStorage {
  _AppStorage() : super(const FlutterSecureStorage());

  bool delayReads = false;
  Completer<void>? _gate;

  void releaseReads() {
    delayReads = false;
    _gate?.complete();
    _gate = null;
  }

  Future<void> _maybeDelay() async {
    if (!delayReads) return;
    _gate ??= Completer<void>();
    await _gate!.future;
  }

  @override
  Future<String?> getAuthToken() async {
    await _maybeDelay();
    return 'member-jwt';
  }

  @override
  Future<String?> getCsrfToken() async => 'csrf-token';

  @override
  Future<String?> getUserId() async => '42';

  @override
  Future<String?> getAccount() async => 'member';

  @override
  Future<String> getBalance() async => '2000';

  @override
  Future<bool> getTrialUser() async => false;

  @override
  Future<void> setAccount(String? account) async {}

  @override
  Future<void> setBalance(String? balance) async {}

  @override
  Future<void> setTrialUser(bool trialUser) async {}

  @override
  Future<void> clearSession() async {}
}

class _AppPreload extends LobbyPreloadNotifier {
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

class _AppClient extends http.BaseClient {
  bool failDesk5 = false;
  Completer<void>? holdDesk5;
  final rooms = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (request.method == 'PATCH' && path.endsWith('/user/room')) {
      if (request is http.Request) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        rooms.add('${body['room']}');
      }
      return _json({'success': true});
    }
    if (path.endsWith('/auth/player_verify')) {
      return _json({'success': true, 'data': {}});
    }
    if (path.endsWith('/auth/player_logout')) {
      return _json({'success': true});
    }
    if (path.endsWith('/user/profile')) {
      return _json({
        'success': true,
        'data': {
          'user': {'id': 42, 'account': 'member', 'balance': 2000},
        },
      });
    }
    if (path.endsWith('/user/desks')) {
      return _json({
        'success': true,
        'data': {
          'desks': [
            _deskJson(id: 4, name: 'A1'),
            if (!failDesk5) _deskJson(id: 5, name: 'A2'),
          ],
        },
      });
    }
    if (path.contains('/user/results_by_desk/5') && holdDesk5 != null) {
      await holdDesk5!.future;
    }
    if (path.contains('/user/results_by_desk/5') && failDesk5) {
      return _json({'success': false, 'message': '桌台不可用'}, status: 500);
    }
    if (path.contains('/user/results_by_desk/')) {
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
    if (path.contains('/user/last_round_status/')) {
      return _json({
        'success': true,
        'data': {
          'lastRound': {'status': 'active', 'id': 2},
          'remaining_seconds': 0,
        },
      });
    }
    if (path.contains('/user/confirm_bets/')) {
      return _json({
        'success': true,
        'data': {'confirmedBets': const {}, 'totalBetAmount': 0},
      });
    }
    if (path.contains('/user/round_pool_totals/')) {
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

class _FakeSocket implements LobbySocketConnection {
  final Map<String, List<void Function(dynamic)>> _listeners = {};
  final List<void Function(String, dynamic)> _any = [];
  @override
  bool connected = false;
  int connectCalls = 0;

  @override
  void connect() {
    connectCalls++;
    connected = true;
    trigger('connect');
  }

  @override
  void disconnect() {
    connected = false;
    trigger('disconnect', 'io client disconnect');
  }

  @override
  void dispose() {
    _listeners.clear();
    _any.clear();
  }

  @override
  void emit(String event, [dynamic data]) {}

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

  void trigger(String event, [dynamic payload]) {
    if (event == 'connect') connected = true;
    if (event == 'disconnect') connected = false;
    for (final handler in List.of(_listeners[event] ?? const [])) {
      handler(payload);
    }
    for (final handler in List.of(_any)) {
      handler(event, payload);
    }
  }
}
