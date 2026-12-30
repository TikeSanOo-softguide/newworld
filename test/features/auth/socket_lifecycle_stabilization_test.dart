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
import 'package:newsworld/features/lobby/realtime/lobby_socket_service.dart';
import 'package:newsworld/features/lobby/realtime/lobby_watch_set.dart';
import 'package:newsworld/features/preload/lobby_preload.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('same-desk Detail owners keep the remaining declaration', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final watches = container.read(lobbyWatchSetProvider.notifier);
    final older = Object();
    final newer = Object();

    watches.declareDetailDesk(4, owner: older);
    watches.declareDetailDesk(4, owner: newer);
    watches.releaseDetailDesk(4, owner: newer);

    expect(container.read(lobbyWatchSetProvider).detailDeskId, 4);
  });

  test('same-desk active-desk owners keep the remaining published desk', () {
    final socket = LobbySocketService(apiBaseUrl: 'https://api.example.test/api');
    final container = ProviderContainer(
      overrides: [lobbySocketServiceProvider.overrideWithValue(socket)],
    );
    addTearDown(container.dispose);
    addTearDown(socket.dispose);
    final watcher = container.read(noBetAutoLogoutWatcherProvider.notifier);
    watcher.startSession(token: 'member-jwt', memberUserId: 42);
    final older = Object();
    final newer = Object();

    watcher.publishActiveDesk(4, older);
    watcher.publishActiveDesk(4, newer);
    watcher.releaseActiveDesk(4, owner: newer);

    expect(container.read(noBetAutoLogoutWatcherProvider).activeDeskId, 4);
  });

  testWidgets('UI leave then reopen of the same desk republishes that desk', (
    tester,
  ) async {
    final harness = await _openApp(tester);
    await _openDesk(tester, 'A1');
    expect(_watch(harness).detailDeskId, 4);
    expect(_watcher(harness).activeDeskId, 4);

    await tester.tap(find.byKey(const ValueKey('video-rail-back')));
    await _settlePumps(tester);
    expect(find.byType(GameTableDetailPage), findsNothing);
    expect(_watcher(harness).activeDeskId, isNull);
    expect(_watch(harness).detailDeskId, isNull);

    await _openDesk(tester, 'A1');
    expect(find.byType(GameTableDetailPage), findsOneWidget);
    expect(_watch(harness).detailDeskId, 4);
    expect(_watcher(harness).activeDeskId, 4);
    expect(harness.service.lastDeskIds, containsAll(<int>[4, 5]));
    expect(harness.service.connectCallers, isNot(contains('lobby_page')));
    expect(
      harness.service.connectCallers,
      isNot(contains('game_table_detail_page')),
    );
  });

  testWidgets(
    'system back then immediate same-desk reopen characterizes current ownership',
    (tester) async {
      final harness = await _openApp(tester);
      await _openDesk(tester, 'A1');

      await tester.binding.handlePopRoute();
      await tester.pump();
      final lobbyVisible = find.text('A1').evaluate().isNotEmpty;
      if (lobbyVisible) {
        await tester.tap(find.text('A1'));
      }
      await tester.pump();
      await tester.pump(Duration.zero);
      await _settlePumps(tester);

      expect(lobbyVisible, isTrue);
      expect(find.byType(GameTableDetailPage), findsOneWidget);
      expect(_watcher(harness).activeDeskId, 4);
      expect(_watch(harness).detailDeskId, 4);
    },
  );

  testWidgets(
    'rapid lobby desk-enter taps produce one Detail route',
    (tester) async {
      final harness = await _openApp(tester);
      await tester.tap(find.text('A1'));
      await tester.tap(find.text('A1'), warnIfMissed: false);
      await _settlePumps(tester);

      expect(
        find.byType(GameTableDetailPage, skipOffstage: false),
        findsOneWidget,
      );
      expect(find.byType(LobbyPage, skipOffstage: false), findsOneWidget);
      expect(_watcher(harness).activeDeskId, 4);
      expect(_watch(harness).detailDeskId, 4);

      await tester.binding.handlePopRoute();
      await _settlePumps(tester);
      expect(find.byType(GameTableDetailPage), findsNothing);
      expect(find.byType(LobbyPage), findsOneWidget);

      await _openDesk(tester, 'A2');
      expect(find.byType(GameTableDetailPage), findsOneWidget);
      expect(_watcher(harness).activeDeskId, 5);
    },
  );

  testWidgets('failed desk navigation releases the lobby enter guard', (
    tester,
  ) async {
    final harness = await _openApp(tester, failDetailNavigation: true);
    await tester.tap(find.text('A1'));
    await _settlePumps(tester);
    expect(find.byType(GameTableDetailPage), findsNothing);
    expect(find.byType(LobbyPage), findsOneWidget);

    await _openDesk(tester, 'A1');
    expect(find.byType(GameTableDetailPage), findsOneWidget);
    expect(_watcher(harness).activeDeskId, 4);
  });

  testWidgets(
    'successive same-desk Detail pushes characterize overlapping ownership',
    (tester) async {
      final harness = await _openApp(tester);
      unawaited(
        harness.router.pushNamed<void>(
          'gameTableDetail',
          pathParameters: {'deskId': '4'},
        ),
      );
      await _settlePumps(tester);
      unawaited(
        harness.router.pushNamed<void>(
          'gameTableDetail',
          pathParameters: {'deskId': '4'},
        ),
      );
      await _settlePumps(tester);

      final detailCount = tester
          .widgetList(find.byType(GameTableDetailPage, skipOffstage: false))
          .length;
      expect(detailCount, 2);
      expect(_watcher(harness).activeDeskId, 4);
      expect(_watch(harness).detailDeskId, 4);

      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(Duration.zero);
      await _settlePumps(tester);

      expect(
        find.byType(GameTableDetailPage, skipOffstage: false),
        findsOneWidget,
      );
      expect(_watcher(harness).activeDeskId, 4);
      expect(_watch(harness).detailDeskId, 4);
      expect(harness.client.rooms.last, '4');
      harness.container
          .read(noBetAutoLogoutWatcherProvider.notifier)
          .processResult(
            const LobbyRoundResult(deskId: 5, roundId: 21, key: 'player'),
          );
      expect(_watcher(harness).consecutiveNoBetResults, 0);

      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(Duration.zero);
      await _settlePumps(tester);

      expect(find.byType(GameTableDetailPage), findsNothing);
      expect(_watcher(harness).activeDeskId, isNull);
      expect(_watch(harness).detailDeskId, isNull);
      expect(harness.client.rooms, contains('home'));
      harness.container
          .read(noBetAutoLogoutWatcherProvider.notifier)
          .processResult(
            const LobbyRoundResult(deskId: 5, roundId: 22, key: 'tie'),
          );
      expect(_watcher(harness).consecutiveNoBetResults, 1);
    },
  );

  testWidgets(
    'an older same-desk Detail dispose keeps a newer same-desk declaration',
    (tester) async {
      final harness = await _openApp(
        tester,
        location: '${AppRoutes.baccaratDetail}/4',
        includeLobby: false,
      );
      expect(_watch(harness).detailDeskId, 4);
      final newer = Object();

      harness.container
          .read(lobbyWatchSetProvider.notifier)
          .declareDetailDesk(4, owner: newer);
      harness.container
          .read(noBetAutoLogoutWatcherProvider.notifier)
          .publishActiveDesk(4, newer);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(harness.container.read(lobbyWatchSetProvider).detailDeskId, 4);
      expect(
        harness.container.read(noBetAutoLogoutWatcherProvider).activeDeskId,
        4,
      );
    },
  );

  testWidgets(
    'reconnect during an in-flight table switch keeps the current desk',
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

      harness.client.holdDesk5!.complete();
      await _settlePumps(tester);

      expect(find.text('A1'), findsOneWidget);
      expect(_watcher(harness).activeDeskId, 4);
      expect(_watch(harness).detailDeskId, 4);
      expect(harness.service.lastDeskIds, containsAll(<int>[4, 5]));
      expect(harness.service.connected, isTrue);
    },
  );

  testWidgets(
    'background and foreground during an in-flight table switch keeps the current desk',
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

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();

      harness.client.holdDesk5!.complete();
      await _settlePumps(tester);

      expect(_watcher(harness).activeDeskId, 4);
      expect(find.text('A1'), findsOneWidget);
      expect(harness.service.connected, isTrue);
      expect(harness.service.lastDeskIds, containsAll(<int>[4, 5]));
    },
  );

  testWidgets(
    'logout during token retrieval does not reconnect the previous session',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final storage = _AppStorage();
      final harness = await _openApp(
        tester,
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

      expect(_watcher(harness).sessionActive, isFalse);
      expect(harness.service.connected, isFalse);
    },
  );

  testWidgets(
    'logout during room restore does not reconnect the previous session',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final harness = await _openApp(tester, preferences: preferences);
      harness.client.holdRoom = Completer<void>();

      harness.network.setAvailability(NetworkAvailability.offline);
      await tester.pump();
      harness.network.setAvailability(NetworkAvailability.online);
      await tester.pump();
      await tester.pump();

      final logout = harness.container
          .read(authServiceProvider)
          .logout(waitForRemote: false);
      harness.client.holdRoom!.complete();
      await logout;
      await _settlePumps(tester);

      expect(_watcher(harness).sessionActive, isFalse);
      expect(harness.service.connected, isFalse);
    },
  );

  testWidgets('a new session after logout reconnects through the host', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final harness = await _openApp(tester, preferences: preferences);

    await harness.container
        .read(authServiceProvider)
        .logout(waitForRemote: false);
    await tester.pump();
    expect(harness.service.connected, isFalse);

    harness.container
        .read(noBetAutoLogoutWatcherProvider.notifier)
        .startSession(token: 'member-jwt', memberUserId: 42);
    await _settlePumps(tester);

    expect(_watcher(harness).sessionActive, isTrue);
    expect(harness.service.connected, isTrue);
    expect(harness.service.connectCallers.last, 'authenticated_session_host');
    expect(harness.service.connectCallers, isNot(contains('lobby_page')));
  });

  testWidgets(
    'repeated Detail navigation keeps one Lobby and restores result listeners',
    (tester) async {
      final harness = await _openApp(tester);
      expect(harness.service.resultListenerCount, 2);

      for (var i = 0; i < 3; i++) {
        await _openDesk(tester, 'A1');
        expect(
          find.byType(GameTableDetailPage, skipOffstage: false),
          findsOneWidget,
        );
        expect(find.byType(LobbyPage, skipOffstage: false), findsOneWidget);
        expect(harness.service.resultListenerCount, 3);
        await tester.binding.handlePopRoute();
        await _settlePumps(tester);
        expect(find.byType(GameTableDetailPage), findsNothing);
        expect(find.byType(LobbyPage), findsOneWidget);
        expect(harness.service.resultListenerCount, 2);
      }

      expect(harness.service.connected, isTrue);
      expect(_watch(harness).detailDeskId, isNull);
      expect(_watcher(harness).activeDeskId, isNull);
      expect(harness.service.lastDeskIds, containsAll(<int>[4, 5]));
    },
  );

  testWidgets(
    'effective watch set stays the lobby union across lobby and detail',
    (tester) async {
      final harness = await _openApp(tester);
      expect(harness.service.lastDeskIds, containsAll(<int>[4, 5]));
      expect(_watch(harness).detailDeskId, isNull);

      await _openDesk(tester, 'A1');
      expect(harness.service.lastDeskIds, containsAll(<int>[4, 5]));
      expect(_watch(harness).detailDeskId, 4);

      await tester.tap(find.byTooltip('切换台桌'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('A2'));
      await _settlePumps(tester);
      expect(_watch(harness).detailDeskId, 5);
      expect(harness.service.lastDeskIds, containsAll(<int>[4, 5]));

      await tester.binding.handlePopRoute();
      await _settlePumps(tester);
      expect(_watch(harness).detailDeskId, isNull);
      expect(harness.service.lastDeskIds, containsAll(<int>[4, 5]));
    },
  );

  testWidgets('older Detail dispose still requests room home after leave', (
    tester,
  ) async {
    final harness = await _openApp(tester);
    await _openDesk(tester, 'A1');
    harness.client.rooms.clear();

    await tester.binding.handlePopRoute();
    await _settlePumps(tester);

    expect(harness.client.rooms, contains('home'));
  });

  testWidgets(
    'rapid leave and reopen records the latest room PATCH sequence',
    (tester) async {
      final harness = await _openApp(tester);
      await _openDesk(tester, 'A1');
      harness.client.rooms.clear();

      await tester.binding.handlePopRoute();
      await tester.pump();
      if (find.text('A1').evaluate().isNotEmpty) {
        await tester.tap(find.text('A1'));
      }
      await _settlePumps(tester);

      expect(find.byType(GameTableDetailPage), findsOneWidget);
      expect(_watcher(harness).activeDeskId, 4);
      expect(harness.client.rooms, ['home', '4']);
    },
  );
}

NoBetAutoLogoutState _watcher(_AppHarness harness) {
  return harness.container.read(noBetAutoLogoutWatcherProvider);
}

LobbyWatchSetState _watch(_AppHarness harness) {
  return harness.container.read(lobbyWatchSetProvider);
}

Future<void> _openDesk(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await _settlePumps(tester);
}

Future<_AppHarness> _openApp(
  WidgetTester tester, {
  String location = AppRoutes.lobby,
  bool includeLobby = true,
  bool failDetailNavigation = false,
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
  final navigation = _NavigationFlag(failDetailNavigation);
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
            redirect: (context, state) {
              if (navigation.failDetailNavigation) {
                navigation.failDetailNavigation = false;
                return AppRoutes.lobby;
              }
              return null;
            },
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
  container
      .read(noBetAutoLogoutWatcherProvider.notifier)
      .startSession(token: 'member-jwt', memberUserId: 42);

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
    navigation: navigation,
  );
}

Future<void> _settlePumps(WidgetTester tester) async {
  for (var index = 0; index < 20; index++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

class _AppHarness {
  _AppHarness({
    required this.client,
    required this.container,
    required this.service,
    required this.socket,
    required this.network,
    required this.router,
    required this.navigation,
  });

  final _AppClient client;
  final ProviderContainer container;
  final _RecordingSocketService service;
  final _FakeSocket socket;
  final _ControlledNetworkNotifier network;
  final GoRouter router;
  final _NavigationFlag navigation;

  bool get failDetailNavigation => navigation.failDetailNavigation;
  set failDetailNavigation(bool value) =>
      navigation.failDetailNavigation = value;
}

class _NavigationFlag {
  _NavigationFlag(this.failDetailNavigation);

  bool failDetailNavigation;
}

class _RecordingSocketService extends LobbySocketService {
  _RecordingSocketService(this.fake)
    : super(
        apiBaseUrl: 'https://api.example.test/api',
        socketFactory: (_, _) => fake,
      );

  final _FakeSocket fake;
  final connectCallers = <String>[];
  List<int> lastDeskIds = const [];
  int resultListenerCount = 0;

  @override
  Stream<LobbyRoundResult> get results =>
      _CountingResultStream(super.results, this);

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
}

class _CountingResultStream extends Stream<LobbyRoundResult> {
  _CountingResultStream(this._inner, this._service);

  final Stream<LobbyRoundResult> _inner;
  final _RecordingSocketService _service;

  @override
  StreamSubscription<LobbyRoundResult> listen(
    void Function(LobbyRoundResult event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    _service.resultListenerCount++;
    final subscription = _inner.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
    return _CountingResultSubscription(subscription, _service);
  }
}

class _CountingResultSubscription
    implements StreamSubscription<LobbyRoundResult> {
  _CountingResultSubscription(this._inner, this._service);

  final StreamSubscription<LobbyRoundResult> _inner;
  final _RecordingSocketService _service;
  bool _cancelled = false;

  @override
  Future<void> cancel() {
    if (!_cancelled) {
      _cancelled = true;
      _service.resultListenerCount--;
    }
    return _inner.cancel();
  }

  @override
  void onData(void Function(LobbyRoundResult data)? handleData) {
    _inner.onData(handleData);
  }

  @override
  void onError(Function? handleError) => _inner.onError(handleError);

  @override
  void onDone(void Function()? handleDone) => _inner.onDone(handleDone);

  @override
  void pause([Future<void>? resumeSignal]) => _inner.pause(resumeSignal);

  @override
  void resume() => _inner.resume();

  @override
  bool get isPaused => _inner.isPaused;

  @override
  Future<E> asFuture<E>([E? futureValue]) => _inner.asFuture(futureValue);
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
  Completer<void>? holdDesk5;
  Completer<void>? holdRoom;
  final rooms = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (request.method == 'PATCH' && path.endsWith('/user/room')) {
      if (holdRoom != null) {
        await holdRoom!.future;
      }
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
            _deskJson(id: 5, name: 'A2'),
          ],
        },
      });
    }
    if (path.contains('/user/results_by_desk/5') && holdDesk5 != null) {
      await holdDesk5!.future;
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

  @override
  void connect() {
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
