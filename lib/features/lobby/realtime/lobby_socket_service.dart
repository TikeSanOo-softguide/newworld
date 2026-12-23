import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:socket_io_client/socket_io_client.dart' as socket_io;

import '../../../core/config/app_config.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/secure_storage.dart';
import '../models/lobby_round_result.dart';
import 'live_table_events.dart';

final lobbySocketServiceProvider = Provider<LobbySocketService>((ref) {
  final storage = ref.watch(secureStorageProvider);
  final api = ref.watch(apiClientProvider);
  final service = LobbySocketService(
    apiBaseUrl: AppConfig.apiBaseUrl,
    tokenProvider: storage.getAuthToken,
    cookieHeaderProvider: () => api.cookieHeaderForUrl(AppConfig.apiBaseUrl),
    allowBearerAuth: AppConfig.isSafeAuthenticationUri(
      Uri.parse(AppConfig.apiBaseUrl),
    ),
  );
  ref.onDispose(service.dispose);
  return service;
});

typedef LobbySocketFactory = LobbySocketConnection Function(
  String url,
  Map<String, dynamic> options,
);

typedef LobbySocketTokenProvider = Future<String?> Function();
typedef LobbySocketCookieHeaderProvider = Future<String?> Function();
typedef LobbySocketAuthDiagnostic = void Function(
  String event, {
  required int elapsedMs,
  bool? tokenPresent,
  bool? sessionCurrent,
  String? detail,
});

int _nextLobbySocketServiceId = 0;
int _nextLobbySocketWrapperId = 0;
int _nextLobbySocketAttemptId = 0;
int _nextLobbyEngineInstanceId = 0;

abstract interface class LobbySocketConnection {
  bool get connected;

  void connect();

  void disconnect();

  void dispose();

  void emit(String event, [dynamic data]);

  void on(String event, void Function(dynamic) handler);

  void off(String event, void Function(dynamic) handler);

  void onAny(void Function(String event, dynamic payload) handler);

  void offAny(void Function(String event, dynamic payload) handler);

  void onManagerEvent(String event, void Function(dynamic) handler);

  void offManagerEvent(String event, void Function(dynamic) handler);
}

class LobbySocketStatus {
  const LobbySocketStatus({
    required this.connected,
    this.error,
    this.authenticationFailed = false,
  });

  final bool connected;
  final String? error;
  final bool authenticationFailed;
}

sealed class LobbyDeskUpdate {
  const LobbyDeskUpdate({required this.deskId});

  final int deskId;
}

class LobbyDeskTimerUpdate extends LobbyDeskUpdate {
  const LobbyDeskTimerUpdate({
    required super.deskId,
    required this.remainingSeconds,
  });

  final int remainingSeconds;
}

class LobbyDeskStatusUpdate extends LobbyDeskUpdate {
  const LobbyDeskStatusUpdate({required super.deskId, required this.status});

  final String status;
}

class LobbyDeskPoolTotalsUpdate extends LobbyDeskUpdate {
  const LobbyDeskPoolTotalsUpdate({
    required super.deskId,
    required this.roundId,
    required this.poolType,
    required this.totals,
    required this.displayTotals,
  });

  final int roundId;
  final String poolType;
  final Map<String, num> totals;
  final Map<String, num> displayTotals;
}

class LobbyDeskSessionFinished extends LobbyDeskUpdate {
  const LobbyDeskSessionFinished({required super.deskId});
}

class LobbySocketService {
  LobbySocketService({
    required this.apiBaseUrl,
    LobbySocketFactory? socketFactory,
    this._tokenProvider,
    this._cookieHeaderProvider,
    this.allowBearerAuth = true,
  }) : _socketFactory = socketFactory ?? _createSocket,
       _diagnosticServiceId = ++_nextLobbySocketServiceId {
    _debugLog(
      't=${socketDiagnosticTimestamp()} event=service_created '
      'serviceId=$_diagnosticServiceId generation=$_sessionGeneration',
    );
  }

  final String apiBaseUrl;
  final int _diagnosticServiceId;
  final LobbySocketFactory _socketFactory;
  final LobbySocketTokenProvider? _tokenProvider;
  final LobbySocketCookieHeaderProvider? _cookieHeaderProvider;
  final bool allowBearerAuth;
  final _results = StreamController<LobbyRoundResult>.broadcast(sync: true);
  final _statuses = StreamController<LobbySocketStatus>.broadcast(sync: true);
  final _protocolErrors = StreamController<String>.broadcast(sync: true);
  final _deskUpdates = StreamController<LobbyDeskUpdate>.broadcast(sync: true);
  final _cards = StreamController<DeskCardSnapshot>.broadcast(sync: true);
  final _balances = StreamController<MemberBalanceChange>.broadcast(sync: true);
  final _forceLogouts = StreamController<MemberForceLogout>.broadcast(
    sync: true,
  );
  final Map<int, DeskCardSnapshot> _cardsByDesk = {};
  MemberForceLogout? _unclaimedForceLogout;

  LobbySocketConnection? _socket;
  String? _token;
  Set<int> _deskIds = {};
  bool _connectionStarted = false;
  bool _socketCreationPending = false;
  bool _authenticationBlocked = false;
  bool _networkSuspended = false;
  bool? _diagnosticSessionActive;
  int _sessionGeneration = 0;
  int _socketAttemptSequence = 0;
  Object? _tokenReadError;
  void Function(dynamic)? _onConnect;
  void Function(dynamic)? _onDisconnect;
  void Function(dynamic)? _onConnectError;
  void Function(String, dynamic)? _onAny;
  final Map<String, void Function(dynamic)> _managerListeners = {};

  Stream<LobbyRoundResult> get results => _results.stream;
  Stream<LobbySocketStatus> get statuses => _statuses.stream;
  Stream<String> get protocolErrors => _protocolErrors.stream;
  Stream<LobbyDeskUpdate> get deskUpdates => _deskUpdates.stream;
  Stream<DeskCardSnapshot> get cardSnapshots => _cards.stream;
  Stream<MemberBalanceChange> get balanceChanges => _balances.stream;
  Stream<MemberForceLogout> get forceLogouts => _forceLogouts.stream;
  bool get connected => _socket?.connected ?? false;

  DeskCardSnapshot? cardSnapshotFor(int deskId) => _cardsByDesk[deskId];

  /// Drops the cached hand without emitting. Used when the open round changed
  /// and the cached cards must not be replayed as a live snapshot.
  void dropCardSnapshot(int deskId) {
    _cardsByDesk.remove(deskId);
  }

  /// Drops the hand for [deskId] and emits an empty snapshot.
  void forgetCardSnapshot(int deskId) {
    _cardsByDesk.remove(deskId);
    if (_cards.isClosed) return;
    _cards.add(DeskCardSnapshot.empty(deskId));
  }

  /// The first listener to claim [event] handles logout. Later listeners no-op.
  bool claimForceLogout(MemberForceLogout event) {
    if (!identical(_unclaimedForceLogout, event)) return false;
    _unclaimedForceLogout = null;
    return true;
  }

  void connect({
    required String token,
    required Iterable<int> deskIds,
    String diagnosticCaller = 'direct',
    bool? diagnosticSessionActive,
  }) {
    if (_networkSuspended) return;
    if (diagnosticSessionActive != null) {
      _diagnosticSessionActive = diagnosticSessionActive;
    }

    _debugLog(
      't=${socketDiagnosticTimestamp()} event=connect_requested '
      'serviceId=$_diagnosticServiceId caller=$diagnosticCaller '
      'sessionActive=${_diagnosticSessionActive ?? 'unknown'} '
      'generation=$_sessionGeneration socketPresent=${_socket != null}',
    );
    if (token.trim().isEmpty) {
      throw ArgumentError.value(token, 'token', 'Must not be empty');
    }
    if (_authenticationBlocked) {
      _debugLog('connect skipped until authentication is refreshed');
      return;
    }
    if ((_socket != null || _socketCreationPending) && _token != token) {
      disconnect(
        diagnosticReason: 'connect_token_changed',
        diagnosticSessionActive: _diagnosticSessionActive,
      );
    }
    updateDeskIds(deskIds);
    if (_socket == null && !_socketCreationPending) {
      _token = token;
      if (token != AppConstants.cookieSessionMarker) {
        _createAuthenticatedSocket(token, creationReason: diagnosticCaller);
      } else {
        _socketCreationPending = true;
        unawaited(
          _createSocketWithCookies(token, _sessionGeneration, diagnosticCaller),
        );
      }
    }

    _startConnection();
  }

  void suspendForNetwork() {
    if (_networkSuspended) return;
    _networkSuspended = true;
    disconnect(
      resetSession: false,
      diagnosticReason: 'internet_unavailable',
      diagnosticSessionActive: _diagnosticSessionActive,
    );
  }

  void resumeAfterNetwork({
    required String token,
    required Iterable<int> deskIds,
    String diagnosticCaller = 'network_recovery',
    bool? diagnosticSessionActive,
  }) {
    _networkSuspended = false;
    connect(
      token: token,
      deskIds: deskIds,
      diagnosticCaller: diagnosticCaller,
      diagnosticSessionActive: diagnosticSessionActive,
    );
  }

  void updateDeskIds(Iterable<int> deskIds) {
    final nextDeskIds = deskIds.where((id) => id > 0).toSet().take(80).toSet();
    if (_deskIds.length == nextDeskIds.length &&
        _deskIds.containsAll(nextDeskIds)) {
      return;
    }
    _deskIds = nextDeskIds;
    final socket = _socket;
    if (socket != null) _watchDeskRooms(socket);
  }

  void disconnect({
    bool resetSession = true,
    String diagnosticReason = 'explicit_disconnect',
    bool? diagnosticSessionActive,
  }) {
    if (diagnosticSessionActive != null) {
      _diagnosticSessionActive = diagnosticSessionActive;
    }
    final socket = _socket;
    _debugLog(
      't=${socketDiagnosticTimestamp()} event=disconnect_requested '
      'serviceId=$_diagnosticServiceId resetSession=$resetSession '
      'reason=$diagnosticReason socketPresent=${socket != null} '
      'socketConnected=${socket?.connected ?? false} '
      'sessionActive=${_diagnosticSessionActive ?? 'unknown'} '
      'generation=$_sessionGeneration',
    );
    if (resetSession) {
      _networkSuspended = false;
      _advanceSessionGeneration(reason: diagnosticReason, socket: socket);
      _authenticationBlocked = false;
      _token = null;
      _deskIds = {};
      _connectionStarted = false;
      _socketCreationPending = false;
      _tokenReadError = null;
      _cardsByDesk.clear();
      _unclaimedForceLogout = null;
    }

    if (socket == null) return;
    if (resetSession) {
      _detachListeners(socket);
      _socket = null;
      socket.disconnect();
      socket.dispose();
    } else {
      _connectionStarted = false;
      socket.disconnect();
    }
    _statuses.add(const LobbySocketStatus(connected: false));
  }

  Future<void> _createSocketWithCookies(
    String token,
    int generation,
    String creationReason,
  ) async {
    String? cookieHeader;
    try {
      cookieHeader = await _cookieHeaderProvider?.call();
    } catch (error) {
      if (generation != _sessionGeneration || _token != token) return;
      _socketCreationPending = false;
      _debugLog('cookie header read failed type=${error.runtimeType}');
      _statuses.add(
        const LobbySocketStatus(
          connected: false,
          error: 'Unable to retrieve session credentials',
        ),
      );
      return;
    }

    if (generation != _sessionGeneration ||
        _token != token ||
        _authenticationBlocked ||
        _networkSuspended) {
      if (generation == _sessionGeneration) _socketCreationPending = false;
      return;
    }
    _createAuthenticatedSocket(
      token,
      cookieHeader: cookieHeader,
      creationReason: creationReason,
    );
  }

  void _createAuthenticatedSocket(
    String token, {
    String? cookieHeader,
    required String creationReason,
  }) {
    _socketCreationPending = false;
    if (_socket != null ||
        _token != token ||
        _authenticationBlocked ||
        _networkSuspended) {
      return;
    }

    final url = socketServerUrl(apiBaseUrl);
    final generation = _sessionGeneration;
    final serviceAttempt = ++_socketAttemptSequence;
    final attemptId = ++_nextLobbySocketAttemptId;
    LobbySocketConnection? attemptSocket;
    final options = socketOptions(
      token,
      cookieHeader: cookieHeader,
      tokenProvider: _tokenProvider,
      allowBearerAuth: allowBearerAuth,
      isSessionCurrent: () => generation == _sessionGeneration,
      onAuthDiagnostic:
          (event, {required elapsedMs, tokenPresent, sessionCurrent, detail}) {
            final loggedSocket = attemptSocket;
            final context = loggedSocket is _SocketIoConnection
                ? loggedSocket.diagnosticContext
                : 'serviceId=$_diagnosticServiceId socketWrapperId=pending '
                      'attemptId=$attemptId serviceAttempt=$serviceAttempt '
                      'engineId=- engineAttempt=0 engineSid=- '
                      'transport=- closeReason=- closeDesc=-';
            final currentGeneration = _sessionGeneration;
            _debugLog(
              't=${socketDiagnosticTimestamp()} $context '
              'capturedGeneration=$generation '
              'currentGeneration=$currentGeneration '
              'sessionActive=${_diagnosticSessionActive ?? 'unknown'} '
              'generation=$generation elapsedMs=$elapsedMs '
              'tokenPresent=${tokenPresent ?? 'unknown'} '
              'sessionCurrent=${sessionCurrent ?? generation == currentGeneration} '
              '$event${detail == null ? '' : ' $detail'}',
            );
          },
      onTokenReadError: (error) {
        _tokenReadError = error;
        _debugLog('auth token read failed type=${error.runtimeType}');
      },
    );
    final socket = _socketFactory(url, options);
    attemptSocket = socket;
    if (socket is _SocketIoConnection) {
      socket.socketAttemptId = attemptId;
      socket.serviceId = _diagnosticServiceId;
      socket.serviceAttempt = serviceAttempt;
      socket.creationReason = creationReason;
    }
    _socket = socket;
    _attachListeners(_socket!);
    _lifecycleLog(
      'event=socket_created capturedGeneration=$generation '
      'currentGeneration=$_sessionGeneration creationReason=$creationReason',
    );
    _lifecycleLog(
      'creating connection url=$url path=/socket.io '
      'transport=${(options['transports'] as List).join(',')} '
      'timeoutMs=10000 '
      'reconnectDelayMs=1000..3000 deskCount=${_deskIds.length} '
      'authMode=${token == AppConstants.cookieSessionMarker ? 'cookie' : 'bearer'}',
    );
    _startConnection();
  }

  void _startConnection() {
    final socket = _socket;
    if (socket == null || socket.connected || _connectionStarted) return;
    _connectionStarted = true;
    _lifecycleLog('connect requested');
    _statuses.add(const LobbySocketStatus(connected: false));
    socket.connect();
  }

  void _lifecycleLog(String message) {
    final socket = _socket;
    final context = socket is _SocketIoConnection
        ? socket.diagnosticContext
        : 'serviceId=$_diagnosticServiceId socketWrapperId=- '
              'namespaceSocketId=- attemptId=- '
              'serviceAttempt=- engineId=- engineAttempt=0 engineSid=- '
              'transport=- closeReason=- closeDesc=-';
    _debugLog('t=${socketDiagnosticTimestamp()} $context $message');
  }

  void recordSessionActivation({required String source}) {
    _diagnosticSessionActive = true;
    _debugLog(
      't=${socketDiagnosticTimestamp()} event=session_activated '
      'serviceId=$_diagnosticServiceId generation=$_sessionGeneration '
      'source=$source sessionActive=true',
    );
  }

  void _advanceSessionGeneration({
    required String reason,
    required LobbySocketConnection? socket,
  }) {
    final previousGeneration = _sessionGeneration;
    _sessionGeneration++;
    _debugLog(
      't=${socketDiagnosticTimestamp()} event=generation_changed '
      'serviceId=$_diagnosticServiceId old=$previousGeneration '
      'new=$_sessionGeneration reason=$reason '
      'socketPresent=${socket != null} '
      'socketConnected=${socket?.connected ?? false} '
      'sessionActive=${_diagnosticSessionActive ?? 'unknown'}',
    );
  }

  void dispose() {
    _debugLog(
      't=${socketDiagnosticTimestamp()} event=service_disposed '
      'serviceId=$_diagnosticServiceId generation=$_sessionGeneration',
    );
    disconnect(
      diagnosticReason: 'provider_dispose',
      diagnosticSessionActive: _diagnosticSessionActive,
    );
    unawaited(_results.close());
    unawaited(_statuses.close());
    unawaited(_protocolErrors.close());
    unawaited(_deskUpdates.close());
    unawaited(_cards.close());
    unawaited(_balances.close());
    unawaited(_forceLogouts.close());
  }

  void _attachListeners(LobbySocketConnection socket) {
    final generation = _sessionGeneration;
    _onConnect = (_) {
      if (!identical(_socket, socket) || generation != _sessionGeneration) {
        return;
      }
      if (_networkSuspended) {
        _connectionStarted = false;
        socket.disconnect();
        return;
      }
      _connectionStarted = true;
      _lifecycleLog('event=namespace_connect');
      _watchDeskRooms(socket);
      _statuses.add(const LobbySocketStatus(connected: true));
    };
    _onDisconnect = (reason) {
      _lifecycleLog(
        'event=disconnect reason=${_safeLogText(_errorMessage(reason))}',
      );
      if (!identical(_socket, socket) || generation != _sessionGeneration) {
        return;
      }
      if (reason?.toString() == 'io client disconnect') {
        _statuses.add(const LobbySocketStatus(connected: false));
        return;
      }
      _statuses.add(
        LobbySocketStatus(
          connected: false,
          error: reason?.toString() ?? 'Socket.IO disconnected',
        ),
      );
      if (reason?.toString() == 'io server disconnect') {
        _connectionStarted = false;
        scheduleMicrotask(() {
          if (identical(_socket, socket) &&
              generation == _sessionGeneration &&
              !_socket!.connected &&
              !_connectionStarted) {
            _connectionStarted = true;
            socket.connect();
          }
        });
      }
    };
    _onConnectError = (error) {
      if (!identical(_socket, socket) ||
          generation != _sessionGeneration ||
          _networkSuspended) {
        return;
      }
      _connectionStarted = false;
      final tokenReadError = _tokenReadError;
      _tokenReadError = null;
      final message = tokenReadError == null
          ? _errorMessage(error)
          : 'Unable to retrieve session credentials';
      final authenticationFailed =
          tokenReadError != null || _isAuthenticationError(message);
      _lifecycleLog(
        'event=connect_error type=${error.runtimeType} '
        'authenticationRejected=$authenticationFailed '
        'message=${_safeLogText(message)}',
      );
      if (authenticationFailed) {
        _stopAfterAuthenticationFailure(
          socket,
          reason: tokenReadError == null
              ? 'connect_error_message'
              : 'token_read_error',
          errorType: error.runtimeType.toString(),
        );
      }
      _statuses.add(
        LobbySocketStatus(
          connected: false,
          error: message,
          authenticationFailed: authenticationFailed,
        ),
      );
    };
    _onAny = (event, payload) {
      if (!identical(_socket, socket) ||
          generation != _sessionGeneration ||
          _networkSuspended) {
        return;
      }
      if (event == 'member_balance:change') {
        _emitBalance(payload);
        return;
      }
      if (event == 'online_player:force_logout') {
        _emitForceLogout(payload);
        return;
      }
      final match = RegExp(
        r'^desk:(\d+):(updateResult|updateTimer|updateStatus|roundPoolTotals|finish-session|finish_session|dealCard|deleteLastCard)$',
      ).firstMatch(event);
      if (match == null) return;
      final deskId = int.parse(match.group(1)!);
      if (!_deskIds.contains(deskId)) return;
      switch (match.group(2)) {
        case 'updateResult':
          try {
            final result = LobbyRoundResult.fromSocket(deskId, payload);
            _debugLog(
              'result received deskId=$deskId roundId=${result.roundId}',
            );
            _results.add(result);
          } on FormatException catch (error) {
            _debugLog(
              'invalid result payload deskId=$deskId error=${error.message}',
            );
            _protocolErrors.add(error.message);
          }
        case 'updateTimer':
          final seconds = _asInt(payload);
          if (seconds == null) {
            _invalidDeskUpdate(deskId, 'updateTimer');
            return;
          }
          _deskUpdates.add(
            LobbyDeskTimerUpdate(deskId: deskId, remainingSeconds: seconds),
          );
        case 'updateStatus':
          final status = payload is String
              ? payload
              : payload is Map
              ? payload['status']?.toString()
              : null;
          if (status == null || status.isEmpty) {
            _invalidDeskUpdate(deskId, 'updateStatus');
            return;
          }
          _deskUpdates.add(
            LobbyDeskStatusUpdate(deskId: deskId, status: status),
          );
        case 'roundPoolTotals':
          try {
            _deskUpdates.add(_poolTotalsUpdate(deskId, payload));
          } on FormatException catch (error) {
            _debugLog(
              'invalid pool totals deskId=$deskId error=${error.message}',
            );
            _protocolErrors.add(error.message);
          }
        case 'finish-session':
        case 'finish_session':
          _deskUpdates.add(LobbyDeskSessionFinished(deskId: deskId));
        case 'dealCard':
          _emitDealCard(deskId, payload);
        case 'deleteLastCard':
          _emitDeleteLastCard(deskId, payload);
      }
    };

    socket
      ..on('connect', _onConnect!)
      ..on('disconnect', _onDisconnect!)
      ..on('connect_error', _onConnectError!)
      ..onAny(_onAny!);

    for (final event in const [
      'reconnect_attempt',
      'reconnect',
      'reconnect_error',
      'reconnect_failed',
    ]) {
      void handler(dynamic value) {
        _lifecycleLog(
          'manager event=$event '
          'details=${_safeLogText(_errorMessage(value))}',
        );
      }

      _managerListeners[event] = handler;
      socket.onManagerEvent(event, handler);
    }
  }

  void _stopAfterAuthenticationFailure(
    LobbySocketConnection socket, {
    required String reason,
    required String errorType,
  }) {
    if (!identical(_socket, socket)) return;
    final currentSocket = _socket;
    final wrapperId = socket is _SocketIoConnection
        ? socket.socketWrapperId
        : 'custom';
    final anotherConnectionAttemptActive =
        _socketCreationPending ||
        (_socket != null && !identical(_socket, socket));
    _debugLog(
      't=${socketDiagnosticTimestamp()} event=auth_failure_invalidation '
      'serviceId=$_diagnosticServiceId socketWrapperId=$wrapperId '
      'reason=$reason '
      'errorType=$errorType previousGeneration=$_sessionGeneration '
      'socketPresent=${currentSocket != null} '
      'socketConnected=${currentSocket?.connected ?? false} '
      'anotherConnectionAttemptActive=$anotherConnectionAttemptActive '
      'socketCreationPending=$_socketCreationPending '
      'sessionActive=${_diagnosticSessionActive ?? 'unknown'}',
    );
    _authenticationBlocked = true;
    _advanceSessionGeneration(reason: 'auth_failure_$reason', socket: socket);
    _detachListeners(socket);
    _socket = null;
    _token = null;
    _connectionStarted = false;
    socket.disconnect();
    socket.dispose();
  }

  void _watchDeskRooms(LobbySocketConnection socket) {
    if (!identical(_socket, socket) || !socket.connected) return;
    socket.emit('desks:watch', List<int>.unmodifiable(_deskIds));
  }

  void _emitBalance(Object? payload) {
    try {
      _balances.add(MemberBalanceChange.fromPayload(payload));
    } on FormatException catch (error) {
      _debugLog('invalid balance payload error=${error.message}');
      _protocolErrors.add(error.message);
    }
  }

  void _emitForceLogout(Object? payload) {
    try {
      final logout = MemberForceLogout.fromPayload(payload);
      _unclaimedForceLogout = logout;
      _forceLogouts.add(logout);
    } on FormatException catch (error) {
      _debugLog('invalid force logout payload error=${error.message}');
      _protocolErrors.add(error.message);
    }
  }

  void _emitDealCard(int deskId, Object? payload) {
    try {
      final snapshot = DeskCardSnapshot.fromDeal(deskId, payload);
      _cardsByDesk[deskId] = snapshot;
      _cards.add(snapshot);
    } on FormatException catch (error) {
      _debugLog('invalid dealCard deskId=$deskId error=${error.message}');
      _protocolErrors.add(error.message);
    }
  }

  void _emitDeleteLastCard(int deskId, Object? payload) {
    final current = _cardsByDesk[deskId];
    if (current == null || current.kind != DeskCardKind.baccarat) return;
    final position = payload is Map ? payload['position']?.toString() : null;
    try {
      final snapshot = current.deleteLast(position);
      _cardsByDesk[deskId] = snapshot;
      _cards.add(snapshot);
    } on FormatException catch (error) {
      _debugLog('invalid deleteLastCard deskId=$deskId error=${error.message}');
      _protocolErrors.add(error.message);
    }
  }

  void _invalidDeskUpdate(int deskId, String event) {
    final message = 'Invalid $event payload for desk $deskId';
    _debugLog(message);
    _protocolErrors.add(message);
  }

  void _detachListeners(LobbySocketConnection socket) {
    final onConnect = _onConnect;
    final onDisconnect = _onDisconnect;
    final onConnectError = _onConnectError;
    final onAny = _onAny;
    if (onConnect != null) socket.off('connect', onConnect);
    if (onDisconnect != null) socket.off('disconnect', onDisconnect);
    if (onConnectError != null) socket.off('connect_error', onConnectError);
    if (onAny != null) socket.offAny(onAny);
    for (final entry in _managerListeners.entries) {
      socket.offManagerEvent(entry.key, entry.value);
    }
    _managerListeners.clear();
    _onConnect = null;
    _onDisconnect = null;
    _onConnectError = null;
    _onAny = null;
  }

  static LobbySocketConnection _createSocket(
    String url,
    Map<String, dynamic> options,
  ) {
    return _SocketIoConnection(socket_io.io(url, options));
  }
}

class _SocketIoConnection implements LobbySocketConnection {
  _SocketIoConnection(this._socket)
    : socketWrapperId = ++_nextLobbySocketWrapperId {
    _socket.on('connect', (_) {
      _namespaceId = _socket.id;
    });
    _socket.io.on('reconnect_attempt', (_) {
      scheduleMicrotask(_watchEngine);
    });
  }

  final socket_io.Socket _socket;
  final int socketWrapperId;
  Object? _watchedEngine;
  int? socketAttemptId;
  int? serviceId;
  int? serviceAttempt;
  String? creationReason;
  int? _engineInstanceId;
  int _engineAttempt = 0;
  String? _engineSid;
  String? _namespaceId;
  String? _transport;
  String? _closeReason;
  String? _closeDesc;
  bool _connectPacketAwaitingFlush = false;

  String get diagnosticContext =>
      'serviceId=${serviceId ?? '-'} socketWrapperId=$socketWrapperId '
      'attemptId=${socketAttemptId ?? '-'} '
      'serviceAttempt=${serviceAttempt ?? '-'} '
      'engineId=${_engineInstanceId ?? '-'} '
      'engineAttempt=$_engineAttempt '
      'engineSid=${_engineSid ?? '-'} '
      'namespaceSocketId=${_namespaceId ?? '-'} '
      'transport=${_transport ?? '-'} '
      'closeReason=${_closeReason ?? '-'} '
      'closeDesc=${_closeDesc ?? '-'}';

  @override
  bool get connected => _socket.connected;

  @override
  void connect() {
    _socket.connect();
    _watchEngine();
  }

  void _watchEngine() {
    final engine = _socket.io.engine;
    if (engine == null || identical(engine, _watchedEngine)) return;
    _watchedEngine = engine;
    _engineInstanceId = ++_nextLobbyEngineInstanceId;
    _engineAttempt++;
    _connectPacketAwaitingFlush = false;
    _engineSid = null;
    _namespaceId = null;
    _transport = null;
    _closeReason = null;
    _closeDesc = null;
    engine.on('handshake', (data) {
      if (data is Map && data['sid'] != null) {
        _engineSid = data['sid'].toString();
      }
      _transport = engine.transport?.name?.toString();
    });
    engine.on('open', (_) {
      _transport = engine.transport?.name?.toString() ?? _transport;
      _diagnosticLog('event=engine_open');
    });
    engine.on('packetCreate', (packet) {
      if (!_isSocketIoConnectEnginePacket(packet)) return;
      _connectPacketAwaitingFlush = true;
      _diagnosticLog(
        'event=connect_packet_created_local eioPacketType=message',
      );
    });
    engine.on('flush', (_) {
      if (!_connectPacketAwaitingFlush) return;
      _connectPacketAwaitingFlush = false;
      _diagnosticLog(
        'event=connect_packet_submitted_to_transport source=engine_flush',
      );
    });
    engine.on('close', (data) {
      if (data is Map) {
        _closeReason = data['reason']?.toString();
        _closeDesc = _closeDetail(data['desc']);
      } else {
        _closeReason = data?.toString();
        _closeDesc = '-';
      }
      _transport = engine.transport?.name?.toString() ?? _transport;
    });
  }

  void _diagnosticLog(String event) {
    _debugLog('t=${socketDiagnosticTimestamp()} $diagnosticContext $event');
  }

  String _closeDetail(Object? description) {
    if (description == null) return '-';
    if (description is Map) {
      final parts = [
        description['code'],
        description['type'],
        description['message'],
        description['error'],
      ].where((part) => part != null).map((part) => part.toString());
      final text = parts.join(' ');
      return text.isEmpty ? '-' : _safeLogText(text);
    }
    final text = _safeLogText(description.toString());
    return text.isEmpty ? '-' : text;
  }

  @override
  void disconnect() => _socket.disconnect();

  @override
  void dispose() => _socket.dispose();

  @override
  void emit(String event, [dynamic data]) => _socket.emit(event, data);

  @override
  void on(String event, void Function(dynamic) handler) {
    _socket.on(event, handler);
  }

  @override
  void off(String event, void Function(dynamic) handler) {
    _socket.off(event, handler);
  }

  @override
  void onAny(void Function(String event, dynamic payload) handler) {
    _socket.onAny(handler);
  }

  @override
  void offAny(void Function(String event, dynamic payload) handler) {
    _socket.offAny(handler);
  }

  @override
  void onManagerEvent(String event, void Function(dynamic) handler) {
    _socket.io.on(event, handler);
  }

  @override
  void offManagerEvent(String event, void Function(dynamic) handler) {
    _socket.io.off(event, handler);
  }
}

Map<String, dynamic> socketOptions(
  String token, {
  String? cookieHeader,
  bool isWeb = kIsWeb,
  LobbySocketTokenProvider? tokenProvider,
  bool allowBearerAuth = true,
  bool Function()? isSessionCurrent,
  void Function(Object error)? onTokenReadError,
  LobbySocketAuthDiagnostic? onAuthDiagnostic,
}) {
  final builder = socket_io.OptionBuilder()
    ..setPath('/socket.io')
    ..setTransports(isWeb ? ['polling', 'websocket'] : ['websocket'])
    ..setTimeout(10000)
    ..setReconnectionAttempts(double.infinity)
    ..setReconnectionDelay(1000)
    ..setReconnectionDelayMax(3000)
    ..enableWithCredentials()
    ..enableReconnection()
    ..enableForceNew()
    ..disableAutoConnect();

  if (tokenProvider == null) {
    builder.setAuth({
      if (allowBearerAuth && token != AppConstants.cookieSessionMarker)
        'token': token,
      'audience': 'member',
    });
  } else {
    builder.setAuthFn((callback) {
      final stopwatch = Stopwatch()..start();
      void logAuth(
        String event, {
        bool? tokenPresent,
        bool? sessionCurrent,
        String? detail,
      }) {
        onAuthDiagnostic?.call(
          event,
          elapsedMs: stopwatch.elapsedMilliseconds,
          tokenPresent: tokenPresent,
          sessionCurrent: sessionCurrent,
          detail: detail,
        );
      }

      logAuth('event=auth_callback_start');
      unawaited(() async {
        logAuth('event=token_read_start');
        final pendingTimer = Timer(const Duration(seconds: 20), () {
          logAuth('event=token_read_pending');
        });
        try {
          final latestToken = await tokenProvider();
          pendingTimer.cancel();
          final normalizedToken = latestToken?.trim() ?? '';
          final tokenPresent =
              normalizedToken.isNotEmpty &&
              normalizedToken != AppConstants.cookieSessionMarker;
          final sessionCurrent = isSessionCurrent == null || isSessionCurrent();
          logAuth(
            'event=token_read_complete',
            tokenPresent: tokenPresent,
            sessionCurrent: sessionCurrent,
          );
          if (!sessionCurrent) {
            logAuth(
              'event=auth_callback_skipped',
              tokenPresent: tokenPresent,
              sessionCurrent: false,
              detail: 'reason=session_generation_changed phase=token_read',
            );
            return;
          }
          logAuth(
            'event=auth_callback_invoked',
            tokenPresent: tokenPresent,
            sessionCurrent: true,
          );
          callback({
            if (tokenPresent && allowBearerAuth) 'token': normalizedToken,
            'audience': 'member',
          });
        } catch (error) {
          pendingTimer.cancel();
          final sessionCurrent = isSessionCurrent == null || isSessionCurrent();
          logAuth(
            'event=auth_callback_error',
            tokenPresent: false,
            sessionCurrent: sessionCurrent,
            detail: 'errorType=${error.runtimeType}',
          );
          if (!sessionCurrent) {
            logAuth(
              'event=auth_callback_skipped',
              tokenPresent: false,
              sessionCurrent: false,
              detail:
                  'reason=session_generation_changed phase=token_read_error',
            );
            return;
          }
          onTokenReadError?.call(error);
          logAuth(
            'event=auth_callback_invoked',
            tokenPresent: false,
            sessionCurrent: true,
            detail: 'reason=token_read_error',
          );
          callback({'audience': 'member'});
        }
      }());
    });
  }

  final options = builder.build();
  if (cookieHeader != null && cookieHeader.isNotEmpty) {
    options['extraHeaders'] = {'Cookie': cookieHeader};
  }
  return options;
}

bool _isSocketIoConnectEnginePacket(Object? packet) {
  if (packet is! Map || packet['type'] != 'message') return false;
  final data = packet['data'];
  return data is String && data.startsWith('0');
}

String socketServerUrl(String apiBaseUrl) {
  final uri = Uri.parse(apiBaseUrl);
  final path = uri.path.replaceFirst(RegExp(r'/api/?$'), '');
  return uri.replace(path: path, query: null, fragment: null).toString();
}

String _errorMessage(Object? error) {
  if (error is Map && error['message'] != null) {
    return error['message'].toString();
  }
  return error?.toString() ?? 'Socket.IO connection failed';
}

bool _isAuthenticationError(String message) {
  final normalized = message.toLowerCase();
  return normalized.contains('authentication required') ||
      normalized.contains('invalid token') ||
      normalized.contains('token invalid') ||
      normalized.contains('tokenexpired') ||
      normalized.contains('user not found');
}

LobbyDeskPoolTotalsUpdate _poolTotalsUpdate(int deskId, Object? payload) {
  if (payload is! Map) {
    throw const FormatException('Pool totals payload must be an object');
  }
  final roundId = _asInt(payload['round_id']);
  final poolType = payload['pool_type']?.toString();
  final totals = _numericMap(payload['totals']);
  final displayTotals = _numericMap(payload['display_totals']);
  if (roundId == null ||
      poolType == null ||
      totals == null ||
      displayTotals == null) {
    throw const FormatException('Pool totals payload is missing required data');
  }
  return LobbyDeskPoolTotalsUpdate(
    deskId: deskId,
    roundId: roundId,
    poolType: poolType,
    totals: totals,
    displayTotals: displayTotals,
  );
}

Map<String, num>? _numericMap(Object? value) {
  if (value is! Map) return null;
  final output = <String, num>{};
  for (final entry in value.entries) {
    final number = entry.value;
    if (number is num) {
      output[entry.key.toString()] = number;
    } else {
      final parsed = num.tryParse(number?.toString() ?? '');
      if (parsed == null) return null;
      output[entry.key.toString()] = parsed;
    }
  }
  return output;
}

int? _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}

String socketDiagnosticTimestamp() {
  final now = DateTime.now().toUtc();
  String two(int value) => value.toString().padLeft(2, '0');
  final milliseconds = now.millisecond.toString().padLeft(3, '0');
  return '${now.year.toString().padLeft(4, '0')}-'
      '${two(now.month)}-${two(now.day)}T'
      '${two(now.hour)}:${two(now.minute)}:${two(now.second)}.'
      '${milliseconds}Z';
}

void _debugLog(String message) {
  if (kDebugMode) debugPrint('[LobbySocket] $message');
}

String _safeLogText(String message) {
  return message
      .replaceAll(
        RegExp(r'Bearer\s+\S+', caseSensitive: false),
        'Bearer <redacted>',
      )
      .replaceAll(RegExp(r'\beyJ[\w-]+\.[\w-]+\.[\w-]+\b'), '<redacted-jwt>');
}
