import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:newsworld/core/router/app_router.dart';
import 'package:newsworld/core/storage/secure_storage.dart';
import 'package:newsworld/features/auth/auth_service.dart';
import 'package:newsworld/features/auth/no_bet_auto_logout_watcher.dart';
import 'package:newsworld/features/loading/loading_page.dart';
import 'package:newsworld/features/preload/lobby_preload.dart';

class _FakeAuthService extends Fake implements AuthService {
  _FakeAuthService({required this.hasSession});

  final bool hasSession;
  int restoreCalls = 0;
  int generation = 1;

  @override
  int get sessionGeneration => generation;

  @override
  bool isCurrentSession(int sessionGeneration) =>
      sessionGeneration == generation;

  @override
  Future<bool> restoreSession() async {
    restoreCalls += 1;
    if (hasSession) generation += 1;
    return hasSession;
  }
}

class _MemoryStorage extends SecureStorage {
  _MemoryStorage() : super(const FlutterSecureStorage());

  String? token = 'member-jwt';
  String? userId = '42';
  bool oldUser = true;

  @override
  Future<String?> getAuthToken() async => token;

  @override
  Future<String?> getUserId() async => userId;

  @override
  Future<bool> getOldUserFlag() async => oldUser;
}

class _ImmediatePreload implements PreloadLoader {
  _ImmediatePreload({this.gate});

  final Completer<void>? gate;
  int loadCalls = 0;

  @override
  Future<LobbySnapshot> load({
    required void Function(int completed, int total) onProgress,
  }) async {
    loadCalls += 1;
    final pending = gate;
    if (pending != null) await pending.future;
    onProgress(4, 4);
    return LobbySnapshot.empty;
  }
}

Future<ProviderContainer> _pumpLoading(
  WidgetTester tester, {
  required _FakeAuthService auth,
  required _MemoryStorage storage,
  required _ImmediatePreload preload,
  required GoRouter router,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(router.dispose);

  final container = ProviderContainer(
    overrides: [
      authServiceProvider.overrideWithValue(auth),
      secureStorageProvider.overrideWithValue(storage),
      preloadLoaderProvider.overrideWithValue(preload),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump();
  return container;
}

GoRouter _loadingRouter() {
  return GoRouter(
    initialLocation: AppRoutes.loading,
    routes: [
      GoRoute(
        path: AppRoutes.loading,
        builder: (context, state) => const LoadingPage(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const Text('LOGIN'),
      ),
      GoRoute(
        path: AppRoutes.lobby,
        builder: (context, state) => const Text('LOBBY'),
      ),
      GoRoute(
        path: AppRoutes.changePassword,
        builder: (context, state) => const Text('CHANGE_PASSWORD'),
      ),
    ],
  );
}

Future<void> _finishLoading(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 280));
  await tester.pump();
}

void main() {
  testWidgets('shows preload progress before routing', (tester) async {
    final gate = Completer<void>();
    final preload = _ImmediatePreload(gate: gate);
    final container = await _pumpLoading(
      tester,
      auth: _FakeAuthService(hasSession: false),
      storage: _MemoryStorage(),
      preload: preload,
      router: _loadingRouter(),
    );

    expect(find.byType(LoadingPage), findsOneWidget);
    expect(find.text('加载背景资源'), findsOneWidget);
    expect(find.textContaining('正在加载游戏'), findsOneWidget);

    gate.complete();
    await _finishLoading(tester);
    expect(find.text('LOGIN'), findsOneWidget);
    expect(container.read(lobbyPreloadProvider).games, isEmpty);
  });

  testWidgets('missing session restores to LoginPage', (tester) async {
    final auth = _FakeAuthService(hasSession: false);
    await _pumpLoading(
      tester,
      auth: auth,
      storage: _MemoryStorage()..token = null,
      preload: _ImmediatePreload(),
      router: _loadingRouter(),
    );
    await _finishLoading(tester);

    expect(auth.restoreCalls, 1);
    expect(find.text('LOGIN'), findsOneWidget);
    expect(find.byType(LoadingPage), findsNothing);
  });

  testWidgets('restored old-user session starts the watcher and opens lobby', (
    tester,
  ) async {
    final auth = _FakeAuthService(hasSession: true);
    final container = await _pumpLoading(
      tester,
      auth: auth,
      storage: _MemoryStorage()..oldUser = true,
      preload: _ImmediatePreload(),
      router: _loadingRouter(),
    );
    await _finishLoading(tester);

    expect(auth.restoreCalls, 1);
    expect(find.text('LOBBY'), findsOneWidget);
    expect(container.read(noBetAutoLogoutWatcherProvider).sessionActive, isTrue);
  });

  testWidgets('restored new-user session opens change-password', (tester) async {
    await _pumpLoading(
      tester,
      auth: _FakeAuthService(hasSession: true),
      storage: _MemoryStorage()..oldUser = false,
      preload: _ImmediatePreload(),
      router: _loadingRouter(),
    );
    await _finishLoading(tester);

    expect(find.text('CHANGE_PASSWORD'), findsOneWidget);
    expect(find.text('LOBBY'), findsNothing);
  });
}
