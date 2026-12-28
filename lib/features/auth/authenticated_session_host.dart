import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_client.dart';
import '../../core/network/network_connectivity.dart';
import '../../core/network/network_status_layer.dart';
import '../../core/router/app_router.dart';
import '../../core/storage/secure_storage.dart';
import '../lobby/lobby_repository.dart';
import '../lobby/realtime/lobby_socket_service.dart';
import '../lobby/realtime/live_table_events.dart';
import '../lobby/realtime/lobby_watch_set.dart';
import '../preload/lobby_preload.dart';
import 'auth_service.dart';
import 'no_bet_auto_logout_watcher.dart';
import 'widgets/no_bet_auto_logout_dialog.dart';

enum SessionExitReason {
  manual,
  noBet,
  forced,
  authenticationExpired,
  superseded,
}

class AuthenticatedSessionHost extends ConsumerStatefulWidget {
  const AuthenticatedSessionHost({required this.child, super.key});

  final Widget child;

  static Future<void> requestExit(
    BuildContext context, {
    required SessionExitReason reason,
    int? sessionGeneration,
    bool? waitForRemote,
    bool navigateToLogin = true,
  }) {
    final host = context
        .findAncestorStateOfType<_AuthenticatedSessionHostState>();
    if (host != null) {
      return host.requestExit(
        reason: reason,
        sessionGeneration: sessionGeneration,
        waitForRemote: waitForRemote,
        navigateToLogin: navigateToLogin,
      );
    }
    return _fallbackExit(
      context,
      sessionGeneration: sessionGeneration,
      waitForRemote: waitForRemote ?? _defaultWaitForRemote(reason),
      navigateToLogin: navigateToLogin,
    );
  }

  /// Completes a deferred shell exit after cleanup. Does not log out again.
  static Future<void> completeDeferredExit(
    BuildContext context, {
    required int sessionGeneration,
  }) async {
    final host = context
        .findAncestorStateOfType<_AuthenticatedSessionHostState>();
    if (host != null) {
      host.completeDeferredExit(sessionGeneration: sessionGeneration);
      return;
    }
    _fallbackCompleteDeferredExit(
      context,
      sessionGeneration: sessionGeneration,
    );
  }

  static bool _defaultWaitForRemote(SessionExitReason reason) {
    return switch (reason) {
      SessionExitReason.manual || SessionExitReason.noBet => false,
      SessionExitReason.forced ||
      SessionExitReason.authenticationExpired ||
      SessionExitReason.superseded => true,
    };
  }

  static Future<void> _fallbackExit(
    BuildContext context, {
    required int? sessionGeneration,
    required bool waitForRemote,
    required bool navigateToLogin,
  }) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final auth = container.read(authServiceProvider);
    final generation = sessionGeneration ?? auth.sessionGeneration;
    try {
      await auth.logout(
        waitForRemote: waitForRemote,
        sessionGeneration: generation,
      );
    } catch (error) {
      debugPrint('Authenticated session logout failed: ${error.runtimeType}');
    }
    if (!navigateToLogin || !context.mounted) return;
    _fallbackNavigateIfExited(context, generation);
  }

  static void _fallbackCompleteDeferredExit(
    BuildContext context, {
    required int sessionGeneration,
  }) {
    _fallbackNavigateIfExited(context, sessionGeneration);
  }

  static void _fallbackNavigateIfExited(
    BuildContext context,
    int sessionGeneration,
  ) {
    final container = ProviderScope.containerOf(context, listen: false);
    final auth = container.read(authServiceProvider);
    final sessionActive = container
        .read(noBetAutoLogoutWatcherProvider)
        .sessionActive;
    if (sessionActive || !context.mounted) return;
    if (!auth.isCurrentSession(sessionGeneration) &&
        (auth.isSessionExiting || !sessionActive)) {
      context.go(AppRoutes.login);
    }
  }

  @override
  ConsumerState<AuthenticatedSessionHost> createState() =>
      _AuthenticatedSessionHostState();
}

class _AuthenticatedSessionHostState
    extends ConsumerState<AuthenticatedSessionHost>
    with WidgetsBindingObserver {
  late final LobbySocketService _socket;
  late ProviderContainer _container;
  StreamSubscription<LobbySocketStatus>? _statusSubscription;
  StreamSubscription<MemberForceLogout>? _forceLogoutSubscription;
  Future<void>? _logoutInFlight;
  int _socketSyncGeneration = 0;
  bool _backgrounded = false;
  bool _networkRecoveryPending = false;
  bool _checkingSocketAuthentication = false;
  bool _logoutProcessing = false;
  bool _navigatedToLogin = false;
  bool _deferLoginNavigation = false;
  int? _deferredExitGeneration;
  String? _deferredExitRoute;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _container = ProviderScope.containerOf(context, listen: false);
    _socket = _container.read(lobbySocketServiceProvider);
    _statusSubscription = _socket.statuses.listen(_onSocketStatus);
    _forceLogoutSubscription = _socket.forceLogouts.listen(_onForceLogout);
    unawaited(_syncSocket());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _container = ProviderScope.containerOf(context, listen: false);
  }

  @override
  void dispose() {
    _clearDeferredExitState();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_statusSubscription?.cancel());
    unawaited(_forceLogoutSubscription?.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      if (!_backgrounded) {
        _backgrounded = true;
        _socketSyncGeneration++;
        _socket.disconnect(
          resetSession: false,
          diagnosticReason: 'app_backgrounded',
          diagnosticSessionActive: _container
              .read(noBetAutoLogoutWatcherProvider)
              .sessionActive,
        );
      }
    } else if (state == AppLifecycleState.resumed) {
      _backgrounded = false;
      unawaited(_syncSocket());
    }
  }

  @override
  Widget build(BuildContext context) {
    final watcherState = ref.watch(noBetAutoLogoutWatcherProvider);
    final connectivity = ref.watch(networkConnectivityProvider);
    final router = ref.read(appRouterProvider);
    ref.listen(noBetAutoLogoutWatcherProvider, (previous, next) {
      if (next.sessionActive) {
        _navigatedToLogin = false;
        _clearDeferredExitState();
      }
      if (previous?.sessionActive != next.sessionActive ||
          previous?.activeDeskId != next.activeDeskId) {
        unawaited(_syncSocket());
      }
    });
    ref.listen(lobbyWatchSetProvider, (previous, next) {
      if (previous?.syncRequestId != next.syncRequestId) {
        unawaited(_syncSocket());
        return;
      }
      _applyWatchSet();
    });
    ref.listen(lobbyPreloadProvider, (previous, next) {
      _applyWatchSet();
    });
    ref.listen(networkConnectivityProvider, (previous, next) {
      if (next.isOffline) {
        _networkRecoveryPending = true;
        _socketSyncGeneration++;
        _socket.suspendForNetwork();
      } else if (next.isOnline && previous?.isOnline != true) {
        if (ref.read(noBetAutoLogoutWatcherProvider).logoutPending) {
          unawaited(_confirmPendingNoBetLogout());
        } else {
          unawaited(_syncSocket());
        }
      }
    });

    final showOfflineOverlay = connectivity.isOffline;
    final showPendingOverlay = watcherState.logoutPending;

    return BackButtonListener(
      onBackButtonPressed: _handleBackButton,
      child: ListenableBuilder(
        listenable: router.routerDelegate,
        builder: (context, _) {
          final currentPath = _currentRoutePath(context);
          final isDetailRoute = currentPath.startsWith(
            '${AppRoutes.baccaratDetail}/',
          );
          if (_deferLoginNavigation) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _maybeRecoverAbandonedDeferredExit();
            });
          }
          return Stack(
            fit: StackFit.expand,
            children: [
              widget.child,
              if (showOfflineOverlay && !showPendingOverlay)
                NetworkOfflineOverlay(showBanner: !isDetailRoute),
              if (showPendingOverlay)
                NoBetOfflinePendingOverlay(
                  onConfirm: _confirmNoBetLogout,
                  showNetworkMessage: showOfflineOverlay,
                ),
              if (watcherState.dialogRequested &&
                  !watcherState.logoutPending &&
                  !watcherState.logoutStarted)
                Positioned.fill(
                  child: NoBetAutoLogoutDialog(
                    onConfirm: _confirmNoBetLogout,
                    onAutoConfirm: _autoConfirmNoBetLogout,
                  ),
                ),
              if (_logoutProcessing)
                const Positioned.fill(
                  child: ColoredBox(
                    color: Color(0x66000000),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<bool> _handleBackButton() async {
    return ref.read(noBetAutoLogoutWatcherProvider).dialogRequested ||
        _logoutProcessing;
  }

  Future<void> requestExit({
    required SessionExitReason reason,
    int? sessionGeneration,
    bool? waitForRemote,
    bool navigateToLogin = true,
  }) {
    final auth = _container.read(authServiceProvider);
    final generation = sessionGeneration ?? auth.sessionGeneration;
    if (_canFinishDeferredExitWithoutLogout(navigateToLogin: navigateToLogin)) {
      completeDeferredExit(
        sessionGeneration: _deferredExitGeneration ?? generation,
      );
      return Future<void>.value();
    }
    if (!auth.isCurrentSession(generation) &&
        !(auth.isSessionExiting && _logoutInFlight != null)) {
      return Future<void>.value();
    }
    return _endSession(
      waitForRemote:
          waitForRemote ??
          AuthenticatedSessionHost._defaultWaitForRemote(reason),
      sessionGeneration: generation,
      navigateToLogin: navigateToLogin,
    );
  }

  void completeDeferredExit({required int sessionGeneration}) {
    final deferredGeneration = _deferredExitGeneration;
    if (deferredGeneration != null && sessionGeneration != deferredGeneration) {
      return;
    }
    final auth = _container.read(authServiceProvider);
    if (_container.read(noBetAutoLogoutWatcherProvider).sessionActive) return;
    if (auth.isCurrentSession(sessionGeneration)) return;
    _clearDeferredExitState();
    _navigateToLoginOnce();
  }

  Future<void> _confirmNoBetLogout() async {
    if (_logoutProcessing ||
        !ref.read(noBetAutoLogoutWatcherProvider.notifier).beginLogout()) {
      return;
    }

    setState(() => _logoutProcessing = true);
    try {
      await requestExit(reason: SessionExitReason.noBet);
    } finally {
      if (mounted) setState(() => _logoutProcessing = false);
    }
  }

  Future<void> _autoConfirmNoBetLogout() async {
    if (ref.read(networkConnectivityProvider).isOnline) {
      await _confirmNoBetLogout();
      return;
    }
    ref.read(noBetAutoLogoutWatcherProvider.notifier).markLogoutPending();
  }

  Future<void> _confirmPendingNoBetLogout() async {
    await _confirmNoBetLogout();
  }

  Future<void> _endSession({
    required bool waitForRemote,
    required int sessionGeneration,
    required bool navigateToLogin,
  }) {
    final current = _logoutInFlight;
    if (current != null) {
      if (navigateToLogin) _clearDeferredExitState();
      return current;
    }

    _deferLoginNavigation = !navigateToLogin;
    if (_deferLoginNavigation) {
      _deferredExitGeneration = sessionGeneration;
      _deferredExitRoute = _currentRoutePath();
    } else {
      _deferredExitGeneration = null;
      _deferredExitRoute = null;
    }
    final operation = _performSessionLogout(
      waitForRemote: waitForRemote,
      sessionGeneration: sessionGeneration,
    );
    _logoutInFlight = operation;
    return operation.whenComplete(() {
      if (identical(_logoutInFlight, operation)) _logoutInFlight = null;
    });
  }

  Future<void> _performSessionLogout({
    required bool waitForRemote,
    required int sessionGeneration,
  }) async {
    try {
      await ref
          .read(authServiceProvider)
          .logout(
            waitForRemote: waitForRemote,
            sessionGeneration: sessionGeneration,
          );
    } catch (error) {
      debugPrint('Authenticated session logout failed: ${error.runtimeType}');
    } finally {
      if (!_deferLoginNavigation) {
        _navigateToLoginOnce();
      } else {
        _maybeRecoverAbandonedDeferredExit();
      }
    }
  }

  void _navigateToLoginOnce() {
    if (!mounted || _navigatedToLogin) return;
    _clearDeferredExitState();
    _navigatedToLogin = true;
    ref.read(appRouterProvider).go(AppRoutes.login);
  }

  bool _canFinishDeferredExitWithoutLogout({required bool navigateToLogin}) {
    if (!navigateToLogin || !_deferLoginNavigation || _logoutInFlight != null) {
      return false;
    }
    if (_container.read(noBetAutoLogoutWatcherProvider).sessionActive) {
      return false;
    }
    final deferredGeneration = _deferredExitGeneration;
    if (deferredGeneration == null) return false;
    return !_container
        .read(authServiceProvider)
        .isCurrentSession(deferredGeneration);
  }

  void _maybeRecoverAbandonedDeferredExit() {
    if (!mounted || !_deferLoginNavigation || _logoutInFlight != null) return;
    final route = _deferredExitRoute;
    final generation = _deferredExitGeneration;
    if (route == null || generation == null) return;
    final currentPath = _currentRoutePath();
    if (currentPath == route) return;
    if (currentPath == AppRoutes.login) {
      _clearDeferredExitState();
      return;
    }
    completeDeferredExit(sessionGeneration: generation);
  }

  void _clearDeferredExitState() {
    _deferLoginNavigation = false;
    _deferredExitGeneration = null;
    _deferredExitRoute = null;
  }

  Future<void> _syncSocket() async {
    final generation = ++_socketSyncGeneration;
    final auth = _container.read(authServiceProvider);
    final sessionGeneration = auth.sessionGeneration;
    final state = _container.read(noBetAutoLogoutWatcherProvider);
    if (!state.sessionActive || auth.isSessionExiting) {
      _socket.disconnect(
        diagnosticReason: 'authenticated_session_inactive',
        diagnosticSessionActive: false,
      );
      return;
    }
    if (_container.read(networkConnectivityProvider).isOffline) {
      _networkRecoveryPending = true;
      _socket.suspendForNetwork();
      return;
    }
    if (_backgrounded) return;

    String? token;
    try {
      token = await _container.read(secureStorageProvider).getAuthToken();
    } catch (error) {
      debugPrint(
        'Authenticated socket could not read session token: '
        '${error.runtimeType}',
      );
      return;
    }

    if (!mounted ||
        generation != _socketSyncGeneration ||
        !auth.isCurrentSession(sessionGeneration) ||
        !_container.read(noBetAutoLogoutWatcherProvider).sessionActive) {
      return;
    }
    if (token == null || token.isEmpty) {
      await requestExit(
        reason: SessionExitReason.authenticationExpired,
        sessionGeneration: sessionGeneration,
        waitForRemote: false,
      );
      return;
    }

    final deskIds = _effectiveDeskIds();
    if (_networkRecoveryPending) {
      final restored = await _restoreRoomMembership(
        token,
        sessionGeneration: sessionGeneration,
      );
      if (!mounted ||
          generation != _socketSyncGeneration ||
          !auth.isCurrentSession(sessionGeneration) ||
          !_container.read(noBetAutoLogoutWatcherProvider).sessionActive) {
        return;
      }
      _networkRecoveryPending = !restored;
    }
    if (!auth.isCurrentSession(sessionGeneration)) return;
    _socket.resumeAfterNetwork(
      token: token,
      deskIds: deskIds,
      diagnosticCaller: 'authenticated_session_host',
      diagnosticSessionActive: state.sessionActive,
    );
  }

  Set<int> _effectiveDeskIds() {
    return effectiveLobbyWatchDeskIds(
      snapshot: _container.read(lobbyPreloadProvider),
      watches: _container.read(lobbyWatchSetProvider),
      activeDeskId: _container.read(noBetAutoLogoutWatcherProvider).activeDeskId,
    );
  }

  void _applyWatchSet() {
    final auth = _container.read(authServiceProvider);
    if (!_container.read(noBetAutoLogoutWatcherProvider).sessionActive) return;
    if (auth.isSessionExiting) return;
    if (_backgrounded) return;
    if (_container.read(networkConnectivityProvider).isOffline) return;
    _socket.updateDeskIds(_effectiveDeskIds());
  }

  String _currentRoutePath([BuildContext? context]) {
    if (context != null) {
      final statePath = GoRouterState.of(context).uri.path;
      if (statePath.isNotEmpty) return statePath;
    }
    final router = ref.read(appRouterProvider);
    final configPath = router.routerDelegate.currentConfiguration.uri.path;
    if (configPath.isNotEmpty) return configPath;
    return router.routeInformationProvider.value.uri.path;
  }

  Future<bool> _restoreRoomMembership(
    String token, {
    required int sessionGeneration,
  }) async {
    final auth = _container.read(authServiceProvider);
    if (!auth.isCurrentSession(sessionGeneration)) return false;
    final room = roomForVisibleRoute(
      path: _currentRoutePath(),
      activeDeskId: _container
          .read(noBetAutoLogoutWatcherProvider)
          .activeDeskId,
    );
    if (room == null) return true;

    try {
      final csrf = await ref.read(secureStorageProvider).getCsrfToken();
      if (!auth.isCurrentSession(sessionGeneration)) return false;
      await ref
          .read(lobbyRepositoryProvider)
          .updateRoom(token: token, csrfToken: csrf, room: room);
      return auth.isCurrentSession(sessionGeneration);
    } catch (error) {
      debugPrint(
        'Could not restore member room after connectivity recovery: '
        '${error.runtimeType}',
      );
      return false;
    }
  }

  void _onSocketStatus(LobbySocketStatus status) {
    if (!status.authenticationFailed) return;
    unawaited(_verifySocketAuthentication());
  }

  Future<void> _verifySocketAuthentication() async {
    final auth = ref.read(authServiceProvider);
    final sessionGeneration = auth.sessionGeneration;
    if (_checkingSocketAuthentication ||
        !ref.read(noBetAutoLogoutWatcherProvider).sessionActive ||
        !auth.isCurrentSession(sessionGeneration)) {
      return;
    }
    _checkingSocketAuthentication = true;
    try {
      final token = await ref.read(secureStorageProvider).getAuthToken();
      if (!auth.isCurrentSession(sessionGeneration)) return;
      if (token == null || token.isEmpty) {
        await requestExit(
          reason: SessionExitReason.authenticationExpired,
          sessionGeneration: sessionGeneration,
        );
        return;
      }
      await ref.read(lobbyRepositoryProvider).verify(token);
    } on ApiException catch (error) {
      if (!auth.isCurrentSession(sessionGeneration)) return;
      if (error.code == 'SESSION_SUPERSEDED' ||
          error.statusCode == 401 ||
          error.statusCode == 403) {
        await requestExit(
          reason: error.code == 'SESSION_SUPERSEDED'
              ? SessionExitReason.superseded
              : SessionExitReason.authenticationExpired,
          sessionGeneration: sessionGeneration,
        );
      } else {
        debugPrint(
          'Authenticated socket verification failed: '
          'status=${error.statusCode} code=${error.code}',
        );
      }
    } catch (error) {
      debugPrint(
        'Authenticated socket verification failed: ${error.runtimeType}',
      );
    } finally {
      _checkingSocketAuthentication = false;
    }
  }

  Future<void> _onForceLogout(MemberForceLogout logout) async {
    final auth = ref.read(authServiceProvider);
    final sessionGeneration = auth.sessionGeneration;
    if (!ref.read(noBetAutoLogoutWatcherProvider).sessionActive) return;
    if (!auth.isCurrentSession(sessionGeneration)) return;

    int? userId;
    try {
      userId = int.tryParse(
        (await ref.read(secureStorageProvider).getUserId()) ?? '',
      );
    } catch (error) {
      debugPrint(
        'Could not read member ID for force logout: ${error.runtimeType}',
      );
      return;
    }

    if (!mounted ||
        !auth.isCurrentSession(sessionGeneration) ||
        userId != logout.userId ||
        !_socket.claimForceLogout(logout)) {
      return;
    }
    await requestExit(
      reason: SessionExitReason.forced,
      sessionGeneration: sessionGeneration,
    );
  }
}

/// Room membership follows the visible route. Table switches keep the original
/// `/lobby/desk/:id` path, so Detail recovery uses the successfully loaded desk.
String? roomForVisibleRoute({
  required String path,
  required int? activeDeskId,
}) {
  if (path == AppRoutes.lobby) return 'home';
  if (path.startsWith('${AppRoutes.baccaratDetail}/')) {
    if (activeDeskId != null && activeDeskId > 0) return '$activeDeskId';
    return 'home';
  }
  return null;
}
