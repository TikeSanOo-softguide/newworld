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
import '../lobby/supported_desk_ids.dart';
import '../preload/lobby_preload.dart';
import 'auth_service.dart';
import 'no_bet_auto_logout_watcher.dart';
import 'widgets/no_bet_auto_logout_dialog.dart';

class AuthenticatedSessionHost extends ConsumerStatefulWidget {
  const AuthenticatedSessionHost({required this.child, super.key});

  final Widget child;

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
      if (previous?.sessionActive != next.sessionActive ||
          previous?.activeDeskId != next.activeDeskId) {
        unawaited(_syncSocket());
      }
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

  Future<void> _confirmNoBetLogout() async {
    if (_logoutProcessing ||
        !ref.read(noBetAutoLogoutWatcherProvider.notifier).beginLogout()) {
      return;
    }

    setState(() => _logoutProcessing = true);
    try {
      await _endSession();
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

  Future<void> _endSession() {
    final current = _logoutInFlight;
    if (current != null) return current;

    final operation = _performSessionLogout();
    _logoutInFlight = operation;
    return operation.whenComplete(() {
      if (identical(_logoutInFlight, operation)) _logoutInFlight = null;
    });
  }

  Future<void> _performSessionLogout() async {
    try {
      await ref.read(authServiceProvider).logout(waitForRemote: false);
    } catch (error) {
      debugPrint('Authenticated session logout failed: ${error.runtimeType}');
    } finally {
      if (mounted) ref.read(appRouterProvider).go(AppRoutes.login);
    }
  }

  Future<void> _syncSocket() async {
    final generation = ++_socketSyncGeneration;
    final state = _container.read(noBetAutoLogoutWatcherProvider);
    if (!state.sessionActive) {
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
        !_container.read(noBetAutoLogoutWatcherProvider).sessionActive) {
      return;
    }
    if (token == null || token.isEmpty) {
      await _endSession();
      return;
    }

    final activeDeskId = _container
        .read(noBetAutoLogoutWatcherProvider)
        .activeDeskId;
    final deskIds = supportedLobbyDeskIds(
      _container.read(lobbyPreloadProvider),
      activeDeskId: activeDeskId,
    );
    if (_networkRecoveryPending) {
      final restored = await _restoreRoomMembership(token, activeDeskId);
      if (!mounted || generation != _socketSyncGeneration) return;
      _networkRecoveryPending = !restored;
    }
    _socket.resumeAfterNetwork(
      token: token,
      deskIds: deskIds,
      diagnosticCaller: 'authenticated_session_host',
      diagnosticSessionActive: state.sessionActive,
    );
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

  Future<bool> _restoreRoomMembership(String token, int? activeDeskId) async {
    final path = _currentRoutePath();
    if (path != AppRoutes.lobby &&
        !path.startsWith('${AppRoutes.baccaratDetail}/')) {
      return true;
    }

    try {
      final csrf = await ref.read(secureStorageProvider).getCsrfToken();
      await ref
          .read(lobbyRepositoryProvider)
          .updateRoom(
            token: token,
            csrfToken: csrf,
            room: activeDeskId?.toString() ?? 'home',
          );
      return true;
    } catch (error) {
      debugPrint(
        'Could not restore member room after connectivity recovery: '
        '${error.runtimeType}',
      );
      return false;
    }
  }

  void _onSocketStatus(LobbySocketStatus status) {
    if (!status.authenticationFailed || _hasPageAuthHandler()) return;
    unawaited(_verifySocketAuthentication());
  }

  bool _hasPageAuthHandler() {
    final path = _currentRoutePath();
    return path == AppRoutes.lobby ||
        path.startsWith('${AppRoutes.baccaratDetail}/');
  }

  Future<void> _verifySocketAuthentication() async {
    if (_checkingSocketAuthentication ||
        !ref.read(noBetAutoLogoutWatcherProvider).sessionActive) {
      return;
    }
    _checkingSocketAuthentication = true;
    try {
      final token = await ref.read(secureStorageProvider).getAuthToken();
      if (token == null || token.isEmpty) {
        await _endSession();
        return;
      }
      await ref.read(lobbyRepositoryProvider).verify(token);
    } on ApiException catch (error) {
      if (error.code == 'SESSION_SUPERSEDED' ||
          error.statusCode == 401 ||
          error.statusCode == 403) {
        await _endSession();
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
    if (!ref.read(noBetAutoLogoutWatcherProvider).sessionActive) return;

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
        userId != logout.userId ||
        !_socket.claimForceLogout(logout)) {
      return;
    }
    await _endSession();
  }
}
