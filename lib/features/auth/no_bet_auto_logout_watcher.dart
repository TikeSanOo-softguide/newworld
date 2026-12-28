import 'dart:async';
import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../lobby/models/lobby_round_result.dart';
import '../lobby/realtime/lobby_socket_service.dart';

const noBetAutoLogoutThreshold = 10;

final Object _defaultActiveDeskOwner = Object();

class _ActiveDeskOwner {
  _ActiveDeskOwner(this.owner, this.deskId);

  final Object owner;
  int deskId;
}

final noBetAutoLogoutWatcherProvider =
    NotifierProvider<NoBetAutoLogoutWatcher, NoBetAutoLogoutState>(
      NoBetAutoLogoutWatcher.new,
    );

class NoBetAutoLogoutState {
  const NoBetAutoLogoutState({
    this.sessionActive = false,
    this.activeDeskId,
    this.consecutiveNoBetResults = 0,
    this.dialogRequested = false,
    this.logoutPending = false,
    this.logoutStarted = false,
  });

  final bool sessionActive;
  final int? activeDeskId;
  final int consecutiveNoBetResults;
  final bool dialogRequested;
  final bool logoutPending;
  final bool logoutStarted;

  NoBetAutoLogoutState copyWith({
    bool? sessionActive,
    int? activeDeskId,
    bool clearActiveDesk = false,
    int? consecutiveNoBetResults,
    bool? dialogRequested,
    bool? logoutPending,
    bool? logoutStarted,
  }) {
    return NoBetAutoLogoutState(
      sessionActive: sessionActive ?? this.sessionActive,
      activeDeskId: clearActiveDesk ? null : activeDeskId ?? this.activeDeskId,
      consecutiveNoBetResults:
          consecutiveNoBetResults ?? this.consecutiveNoBetResults,
      dialogRequested: dialogRequested ?? this.dialogRequested,
      logoutPending: logoutPending ?? this.logoutPending,
      logoutStarted: logoutStarted ?? this.logoutStarted,
    );
  }
}

class NoBetAutoLogoutWatcher extends Notifier<NoBetAutoLogoutState> {
  StreamSubscription<LobbyRoundResult>? _resultSubscription;
  final LinkedHashSet<String> _processedResults = LinkedHashSet<String>();
  final List<_ActiveDeskOwner> _activeDeskOwners = <_ActiveDeskOwner>[];
  int? _activeDeskId;
  int? _memberUserId;
  String? _sessionToken;
  bool _sessionActive = false;

  @override
  NoBetAutoLogoutState build() {
    ref.onDispose(() {
      unawaited(_resultSubscription?.cancel());
    });
    return const NoBetAutoLogoutState();
  }

  void startSession({
    required String token,
    required int? memberUserId,
    String diagnosticSource = 'unspecified',
  }) {
    if (token.trim().isEmpty) {
      stopSession();
      return;
    }

    final isNewSession =
        token != _sessionToken || memberUserId != _memberUserId;
    if (isNewSession) {
      _processedResults.clear();
      _activeDeskOwners.clear();
      _activeDeskId = null;
      state = NoBetAutoLogoutState(sessionActive: true);
    } else {
      state = state.copyWith(sessionActive: true);
    }

    _sessionToken = token;
    _memberUserId = memberUserId;
    _sessionActive = true;
    final socket = ref.read(lobbySocketServiceProvider);
    socket.recordSessionActivation(source: diagnosticSource);
    _resultSubscription ??= socket.results.listen(processResult);
  }

  void setActiveDesk(int? deskId) {
    if (!ref.mounted || !_sessionActive) return;
    final validDeskId = deskId != null && deskId > 0 ? deskId : null;
    if (validDeskId == null) {
      _activeDeskOwners.clear();
      _publishActiveDesk(null);
      return;
    }
    _upsertActiveDeskOwner(_defaultActiveDeskOwner, validDeskId);
  }

  void publishActiveDesk(int deskId, Object owner) {
    if (!ref.mounted || !_sessionActive || deskId <= 0) return;
    _upsertActiveDeskOwner(owner, deskId);
  }

  /// Clears [deskId] only when this session still owns that published desk.
  /// A later Detail instance may already have published a newer desk.
  /// An owner identity keeps another same-desk Detail published.
  void releaseActiveDesk(int deskId, {Object? owner}) {
    if (!ref.mounted || !_sessionActive) return;
    if (owner != null) {
      final index = _activeDeskOwners.indexWhere(
        (entry) => identical(entry.owner, owner),
      );
      if (index < 0) return;
      _activeDeskOwners.removeAt(index);
      _publishActiveDesk(
        _activeDeskOwners.isEmpty ? null : _activeDeskOwners.last.deskId,
      );
      return;
    }
    if (_activeDeskId != deskId) return;
    final index = _activeDeskOwners.indexWhere(
      (entry) => identical(entry.owner, _defaultActiveDeskOwner),
    );
    if (index >= 0) {
      _activeDeskOwners.removeAt(index);
      _publishActiveDesk(
        _activeDeskOwners.isEmpty ? null : _activeDeskOwners.last.deskId,
      );
      return;
    }
    _activeDeskOwners.clear();
    _publishActiveDesk(null);
  }

  void _upsertActiveDeskOwner(Object owner, int deskId) {
    _activeDeskOwners.removeWhere((entry) => identical(entry.owner, owner));
    _activeDeskOwners.add(_ActiveDeskOwner(owner, deskId));
    _publishActiveDesk(deskId);
  }

  void _publishActiveDesk(int? deskId) {
    _activeDeskId = deskId;
    state = state.copyWith(
      activeDeskId: deskId,
      clearActiveDesk: deskId == null,
    );
  }

  void stopSession() {
    _sessionActive = false;
    _activeDeskOwners.clear();
    _activeDeskId = null;
    _memberUserId = null;
    _sessionToken = null;
    _processedResults.clear();
    final subscription = _resultSubscription;
    _resultSubscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    state = const NoBetAutoLogoutState();
  }

  void processResult(LobbyRoundResult result) {
    final memberUserId = _memberUserId;
    if (!_sessionActive || memberUserId == null || state.dialogRequested) {
      return;
    }
    // With a table open, only that table counts. Otherwise every signed-in
    // page, including the agreement notice, counts the desks already in view.
    final deskId = _activeDeskId;
    if (deskId != null && result.deskId != deskId) return;

    final resultKey = '${result.deskId}:${result.roundId}';
    if (!_processedResults.add(resultKey)) return;
    if (_processedResults.length > 512) {
      _processedResults.remove(_processedResults.first);
    }

    if (result.netAmounts.containsKey(memberUserId)) {
      state = state.copyWith(consecutiveNoBetResults: 0);
      return;
    }

    final nextCount = state.consecutiveNoBetResults + 1;
    state = state.copyWith(
      consecutiveNoBetResults: nextCount,
      dialogRequested: nextCount >= noBetAutoLogoutThreshold,
    );
  }

  bool beginLogout() {
    if (!state.dialogRequested || state.logoutStarted) return false;
    state = state.copyWith(logoutPending: false, logoutStarted: true);
    return true;
  }

  bool markLogoutPending() {
    if (!state.dialogRequested || state.logoutStarted) return false;
    state = state.copyWith(logoutPending: true);
    return true;
  }
}
