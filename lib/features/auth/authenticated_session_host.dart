import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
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
  StreamSubscription<LobbySocketStatus>? _statusSubscription;
  StreamSubscription<MemberForceLogout>? _forceLogoutSubscription;
  Future<void>? _logoutInFlight;
  int _socketSyncGeneration = 0;
  bool _backgrounded = false;
  bool _checkingSocketAuthentication = false;
  bool _logoutProcessing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _socket = ref.read(lobbySocketServiceProvider);
    _statusSubscription = _socket.statuses.listen(_onSocketStatus);
    _forceLogoutSubscription = _socket.forceLogouts.listen(_onForceLogout);
    unawaited(_syncSocket());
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
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      if (!_backgrounded) {
        _backgrounded = true;
        _socketSyncGeneration++;
        _socket.disconnect(resetSession: false);
      }
    } else if (state == AppLifecycleState.resumed) {
      _backgrounded = false;
      unawaited(_syncSocket());
    }
  }

  @override
  Widget build(BuildContext context) {
    final watcherState = ref.watch(noBetAutoLogoutWatcherProvider);
    ref.listen(noBetAutoLogoutWatcherProvider, (previous, next) {
      if (previous?.sessionActive != next.sessionActive ||
          previous?.activeDeskId != next.activeDeskId) {
        unawaited(_syncSocket());
      }
    });

    return BackButtonListener(
      onBackButtonPressed: _handleBackButton,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (watcherState.dialogRequested || _logoutProcessing)
            Positioned.fill(
              child: NoBetAutoLogoutDialog(onConfirm: _confirmNoBetLogout),
            ),
        ],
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
      await ref.read(authServiceProvider).logout();
    } catch (error) {
      debugPrint('Authenticated session logout failed: ${error.runtimeType}');
    } finally {
      if (mounted) ref.read(appRouterProvider).go(AppRoutes.login);
    }
  }

  Future<void> _syncSocket() async {
    final generation = ++_socketSyncGeneration;
    final state = ref.read(noBetAutoLogoutWatcherProvider);
    if (!state.sessionActive) {
      _socket.disconnect();
      return;
    }
    if (_backgrounded) return;

    String? token;
    try {
      token = await ref.read(secureStorageProvider).getAuthToken();
    } catch (error) {
      debugPrint(
        'Authenticated socket could not read session token: '
        '${error.runtimeType}',
      );
      return;
    }

    if (!mounted ||
        generation != _socketSyncGeneration ||
        !ref.read(noBetAutoLogoutWatcherProvider).sessionActive) {
      return;
    }
    if (token == null || token.isEmpty) {
      await _endSession();
      return;
    }

    final activeDeskId = ref.read(noBetAutoLogoutWatcherProvider).activeDeskId;
    final deskIds = supportedLobbyDeskIds(
      ref.read(lobbyPreloadProvider),
      activeDeskId: activeDeskId,
    );
    _socket.connect(token: token, deskIds: deskIds);
  }

  void _onSocketStatus(LobbySocketStatus status) {
    if (!status.authenticationFailed || _hasPageAuthHandler()) return;
    unawaited(_verifySocketAuthentication());
  }

  bool _hasPageAuthHandler() {
    final path = ref
        .read(appRouterProvider)
        .routeInformationProvider
        .value
        .uri
        .path;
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
