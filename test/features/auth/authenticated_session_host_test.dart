import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:newsworld/core/network/api_client.dart';
import 'package:newsworld/core/network/network_connectivity.dart';
import 'package:newsworld/core/router/app_router.dart';
import 'package:newsworld/features/auth/network_offline_overlays.dart';
import 'package:newsworld/core/storage/local_storage.dart';
import 'package:newsworld/features/auth/authenticated_session_host.dart';
import 'package:newsworld/features/auth/auth_service.dart';
import 'package:newsworld/features/auth/no_bet_auto_logout_watcher.dart';
import 'package:newsworld/features/auth/widgets/no_bet_auto_logout_dialog.dart';
import 'package:newsworld/features/game_detail/detail_status_notice.dart';
import 'package:newsworld/features/lobby/models/lobby_round_result.dart';
import 'package:newsworld/features/lobby/realtime/lobby_socket_service.dart';
import 'package:newsworld/core/storage/secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('builds below the router in an authenticated shell', (
    tester,
  ) async {
    final router = GoRouter(
      routes: [
        ShellRoute(
          builder: (context, state, child) =>
              AuthenticatedSessionHost(child: child),
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => const Text('Authenticated route'),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(child: MaterialApp.router(routerConfig: router)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Authenticated route'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'does not disconnect on inactive and disconnects once in background',
    (tester) async {
      final socket = _CountingSocketService();
      final router = GoRouter(
        routes: [
          ShellRoute(
            builder: (context, state, child) =>
                AuthenticatedSessionHost(child: child),
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => const Text('Authenticated route'),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      addTearDown(socket.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [lobbySocketServiceProvider.overrideWithValue(socket)],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      final initialResetDisconnects = socket.resetDisconnects;

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(socket.preservedDisconnects, 0);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();

      expect(socket.preservedDisconnects, 1);
      expect(socket.resetDisconnects, initialResetDisconnects);
    },
  );

  testWidgets('does not throw on lifecycle change while host is deactivated', (
    tester,
  ) async {
    final socket = _CountingSocketService();
    final router = GoRouter(
      initialLocation: '/lobby',
      routes: [
        GoRoute(
          path: '/login',
          builder: (context, state) => const Text('Login'),
        ),
        ShellRoute(
          builder: (context, state, child) =>
              AuthenticatedSessionHost(child: child),
          routes: [
            GoRoute(
              path: '/lobby',
              builder: (context, state) => const Text('Lobby'),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    addTearDown(socket.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [lobbySocketServiceProvider.overrideWithValue(socket)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    router.go('/login');
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpAndSettle();

    expect(find.text('Login'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'keeps one watcher and socket across authenticated routes and dialog',
    (tester) async {
      final socket = _TestSocketService();
      final router = GoRouter(
        initialLocation: '/agreement',
        routes: [
          ShellRoute(
            builder: (context, state, child) =>
                AuthenticatedSessionHost(child: child),
            routes: [
              GoRoute(
                path: '/agreement',
                builder: (context, state) =>
                    const _SessionStarter(child: Text('Agreement')),
              ),
              GoRoute(
                path: '/lobby',
                builder: (context, state) => const Text('Lobby'),
              ),
              GoRoute(
                path: '/baccarat',
                builder: (context, state) => const Text('Baccarat'),
              ),
              GoRoute(
                path: '/longhu',
                builder: (context, state) => const Text('LONGHU'),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      addTearDown(socket.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            lobbySocketServiceProvider.overrideWithValue(socket),
            secureStorageProvider.overrideWithValue(_TestSecureStorage()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump();

      expect(find.text('Agreement'), findsOneWidget);
      expect(socket.connected, isTrue);
      expect(socket.watchedDeskIds, contains(7));
      expect(socket.resultListenerCount, 1);
      final disconnectsBeforeThreshold = socket.disconnectCalls;

      for (final route in ['/lobby', '/baccarat', '/longhu', '/agreement']) {
        router.go(route);
        await tester.pumpAndSettle();
        expect(socket.resultListenerCount, 1);
        expect(
          ProviderScope.containerOf(
            tester.element(
              find.text(
                route == '/agreement'
                    ? 'Agreement'
                    : {
                        '/lobby': 'Lobby',
                        '/baccarat': 'Baccarat',
                        '/longhu': 'LONGHU',
                      }[route]!,
              ),
            ),
          ).read(noBetAutoLogoutWatcherProvider).activeDeskId,
          7,
        );
      }

      for (var roundId = 1; roundId <= 10; roundId++) {
        socket.emitResult(
          LobbyRoundResult(deskId: 7, roundId: roundId, key: 'banker'),
        );
      }
      await tester.pumpAndSettle();

      expect(find.text('您的账号已经被踢出'), findsOneWidget);
      expect(find.text('Agreement'), findsOneWidget);
      expect(socket.connected, isTrue);
      expect(socket.disconnectCalls, disconnectsBeforeThreshold);
      expect(socket.resultListenerCount, 1);
    },
  );

  testWidgets(
    'shows the no-bet dialog on the agreement page and other routes',
    (tester) async {
      final socket = _TestSocketService();
      final router = GoRouter(
        initialLocation: '/agreement',
        routes: [
          ShellRoute(
            builder: (context, state, child) =>
                AuthenticatedSessionHost(child: child),
            routes: [
              GoRoute(
                path: '/agreement',
                builder: (context, state) => const _SessionStarter(
                  selectDesk: false,
                  child: Text('Agreement'),
                ),
              ),
              GoRoute(
                path: '/lobby',
                builder: (context, state) => const Text('Lobby'),
              ),
              GoRoute(
                path: '/settings',
                builder: (context, state) => const Text('Settings'),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      addTearDown(socket.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            lobbySocketServiceProvider.overrideWithValue(socket),
            secureStorageProvider.overrideWithValue(_TestSecureStorage()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump();

      expect(find.text('Agreement'), findsOneWidget);
      expect(find.text('您的账号已经被踢出'), findsNothing);

      for (var roundId = 1; roundId <= 10; roundId++) {
        socket.emitResult(
          LobbyRoundResult(
            deskId: roundId.isEven ? 8 : 7,
            roundId: roundId,
            key: 'banker',
          ),
        );
      }
      await tester.pumpAndSettle();

      expect(find.text('您的账号已经被踢出'), findsOneWidget);
      expect(find.text('Agreement'), findsOneWidget);

      router.go('/lobby');
      await tester.pumpAndSettle();
      expect(find.text('您的账号已经被踢出'), findsOneWidget);
      expect(find.text('Lobby'), findsOneWidget);

      router.go('/settings');
      await tester.pumpAndSettle();
      expect(find.text('您的账号已经被踢出'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);

      router.go('/agreement');
      await tester.pumpAndSettle();
      expect(find.text('您的账号已经被踢出'), findsOneWidget);
      expect(find.text('Agreement'), findsOneWidget);
    },
  );

  testWidgets(
    'uses the same offline banner on lobby and both detail desk routes',
    (tester) async {
      final socket = _TestSocketService();
      final network = _ControlledNetworkNotifier(NetworkAvailability.offline);
      final router = GoRouter(
        initialLocation: '/lobby',
        routes: [
          ShellRoute(
            builder: (context, state, child) =>
                AuthenticatedSessionHost(child: child),
            routes: [
              GoRoute(
                path: '/lobby',
                builder: (context, state) => const Text('Lobby'),
              ),
              GoRoute(
                path: '/settings',
                builder: (context, state) => const Text('Settings'),
              ),
              GoRoute(
                path: '/lobby/desk/:deskId',
                name: 'gameTableDetail',
                builder: (context, state) => Text(
                  state.pathParameters['deskId'] == '7'
                      ? 'Baccarat detail'
                      : 'LONGHU detail',
                ),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      addTearDown(socket.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appRouterProvider.overrideWithValue(router),
            networkConnectivityProvider.overrideWith(() => network),
            lobbySocketServiceProvider.overrideWithValue(socket),
            secureStorageProvider.overrideWithValue(_TestSecureStorage()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      for (final route in const [
        '/lobby',
        '/settings',
        '/lobby/desk/7',
        '/lobby/desk/8',
      ]) {
        router.go(route);
        await tester.pumpAndSettle();
        if (!route.startsWith('/lobby/desk/')) {
          expect(find.byType(DetailStatusNoticeBand), findsOneWidget);
          expect(find.text('网络异常,台面信息获取失败'), findsOneWidget);
        } else {
          expect(find.byType(DetailStatusNoticeBand), findsNothing);
          expect(
            tester
                .widget<NetworkOfflineOverlay>(
                  find.byType(NetworkOfflineOverlay),
                )
                .showBanner,
            isFalse,
          );
        }
      }

      router.go('/lobby');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<NetworkOfflineOverlay>(find.byType(NetworkOfflineOverlay))
            .showBanner,
        isTrue,
      );

      unawaited(
        router.pushNamed<void>(
          'gameTableDetail',
          pathParameters: {'deskId': '7'},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Baccarat detail'), findsOneWidget);
      expect(find.byType(DetailStatusNoticeBand), findsNothing);
      expect(
        tester
            .widget<NetworkOfflineOverlay>(find.byType(NetworkOfflineOverlay))
            .showBanner,
        isFalse,
      );
    },
  );

  testWidgets(
    'keeps offline auto-logout pending and executes it once when online',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final socket = _TestSocketService();
      final storage = _TestSecureStorage();
      final network = _ControlledNetworkNotifier(NetworkAvailability.online);
      final apiHttpClient = http.Client();
      late _RecordingAuthService authService;
      final router = GoRouter(
        initialLocation: '/agreement',
        routes: [
          GoRoute(
            path: '/login',
            builder: (context, state) => const Text('Login'),
          ),
          ShellRoute(
            builder: (context, state, child) =>
                AuthenticatedSessionHost(child: child),
            routes: [
              GoRoute(
                path: '/agreement',
                builder: (context, state) =>
                    const _SessionStarter(child: Text('Agreement')),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      addTearDown(socket.dispose);
      addTearDown(apiHttpClient.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            lobbySocketServiceProvider.overrideWithValue(socket),
            secureStorageProvider.overrideWithValue(storage),
            networkConnectivityProvider.overrideWith(() => network),
            appRouterProvider.overrideWithValue(router),
            authServiceProvider.overrideWith(
              (ref) => authService = _RecordingAuthService(
                apiClient: ApiClient(
                  client: apiHttpClient,
                  baseUrl: 'https://api.example.test/api',
                ),
                secureStorage: storage,
                localStorage: LocalStorage(preferences),
                lobbySocketService: socket,
                noBetAutoLogoutWatcher: ref.read(
                  noBetAutoLogoutWatcherProvider.notifier,
                ),
              ),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump();

      for (var roundId = 1; roundId <= 10; roundId++) {
        socket.emitResult(
          LobbyRoundResult(deskId: 7, roundId: roundId, key: 'banker'),
        );
      }
      await tester.pump();
      network.setAvailability(NetworkAvailability.offline);
      await tester.pump();

      await tester.pump(noBetAutoLogoutDialogDuration);
      await tester.pump();
      expect(find.text('无下注结果'), findsOneWidget);
      expect(find.text('确认'), findsOneWidget);
      expect(
        ProviderScope.containerOf(tester.element(find.text('Agreement')))
            .read(noBetAutoLogoutWatcherProvider)
            .logoutPending,
        isTrue,
      );

      network.setAvailability(NetworkAvailability.online);
      await tester.pumpAndSettle();
      expect(find.text('Login'), findsOneWidget);
      expect(authService.logoutCalls, 1);
      network.setAvailability(NetworkAvailability.offline);
      await tester.pump();
      network.setAvailability(NetworkAvailability.online);
      await tester.pumpAndSettle();
      expect(authService.logoutCalls, 1);
    },
  );
}

class _CountingSocketService extends LobbySocketService {
  _CountingSocketService() : super(apiBaseUrl: 'https://api.example.test/api');

  int resetDisconnects = 0;
  int preservedDisconnects = 0;

  @override
  void disconnect({
    bool resetSession = true,
    String diagnosticReason = 'explicit_disconnect',
    bool? diagnosticSessionActive,
  }) {
    if (resetSession) {
      resetDisconnects++;
    } else {
      preservedDisconnects++;
    }
    super.disconnect(
      resetSession: resetSession,
      diagnosticReason: diagnosticReason,
      diagnosticSessionActive: diagnosticSessionActive,
    );
  }
}

class _SessionStarter extends ConsumerStatefulWidget {
  const _SessionStarter({required this.child, this.selectDesk = true});

  final Widget child;
  final bool selectDesk;

  @override
  ConsumerState<_SessionStarter> createState() => _SessionStarterState();
}

class _SessionStarterState extends ConsumerState<_SessionStarter> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final watcher = ref.read(noBetAutoLogoutWatcherProvider.notifier);
      watcher.startSession(token: 'member-token', memberUserId: 42);
      if (widget.selectDesk) watcher.setActiveDesk(7);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _TestSecureStorage extends SecureStorage {
  _TestSecureStorage() : super(const FlutterSecureStorage());

  @override
  Future<String?> getAuthToken() async => 'member-token';

  @override
  Future<String?> getUserId() async => '42';
}

class _TestSocketService extends LobbySocketService {
  _TestSocketService() : super(apiBaseUrl: 'https://api.example.test/api') {
    _results = StreamController<LobbyRoundResult>.broadcast(
      sync: true,
      onListen: () => resultListenerCount++,
    );
  }

  late final StreamController<LobbyRoundResult> _results;
  int resultListenerCount = 0;
  int disconnectCalls = 0;
  bool _isConnected = false;
  List<int> watchedDeskIds = const [];

  @override
  Stream<LobbyRoundResult> get results => _results.stream;

  @override
  bool get connected => _isConnected;

  @override
  void connect({
    required String token,
    required Iterable<int> deskIds,
    String diagnosticCaller = 'direct',
    bool? diagnosticSessionActive,
  }) {
    _isConnected = true;
    watchedDeskIds = deskIds.toList();
  }

  @override
  void disconnect({
    bool resetSession = true,
    String diagnosticReason = 'explicit_disconnect',
    bool? diagnosticSessionActive,
  }) {
    disconnectCalls++;
    _isConnected = false;
  }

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

class _RecordingAuthService extends AuthService {
  _RecordingAuthService({
    required super.apiClient,
    required super.secureStorage,
    required super.localStorage,
    required super.lobbySocketService,
    required super.noBetAutoLogoutWatcher,
  });

  int logoutCalls = 0;

  @override
  Future<void> logout({
    bool waitForRemote = true,
    int? sessionGeneration,
  }) async {
    logoutCalls++;
  }
}
