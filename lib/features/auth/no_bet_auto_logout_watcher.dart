import 'dart:async';
import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../lobby/models/lobby_round_result.dart';
import '../lobby/realtime/lobby_socket_service.dart';

const noBetAutoLogoutThreshold = 10;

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
    this.logoutStarted = false,
  });

  final bool sessionActive;
  final int? activeDeskId;
  final int consecutiveNoBetResults;
  final bool dialogRequested;
  final bool logoutStarted;

  NoBetAutoLogoutState copyWith({
    bool? sessionActive,
    int? activeDeskId,
    bool clearActiveDesk = false,
    int? consecutiveNoBetResults,
    bool? dialogRequested,
    bool? logoutStarted,
  }) {
    return NoBetAutoLogoutState(
      sessionActive: sessionActive ?? this.sessionActive,
      activeDeskId: clearActiveDesk ? null : activeDeskId ?? this.activeDeskId,
      consecutiveNoBetResults:
          consecutiveNoBetResults ?? this.consecutiveNoBetResults,
      dialogRequested: dialogRequested ?? this.dialogRequested,
      logoutStarted: logoutStarted ?? this.logoutStarted,
    );
  }
}

class NoBetAutoLogoutWatcher extends Notifier<NoBetAutoLogoutState> {
  StreamSubscription<LobbyRoundResult>? _resultSubscription;
  final LinkedHashSet<String> _processedResults = LinkedHashSet<String>();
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

  void startSession({required String token, required int? memberUserId}) {
    if (token.trim().isEmpty) {
      stopSession();
      return;
    }

    final isNewSession =
        token != _sessionToken || memberUserId != _memberUserId;
    if (isNewSession) {
      _processedResults.clear();
      _activeDeskId = null;
      state = NoBetAutoLogoutState(sessionActive: true);
    } else {
      state = state.copyWith(sessionActive: true);
    }

    _sessionToken = token;
    _memberUserId = memberUserId;
    _sessionActive = true;
    _resultSubscription ??= ref
        .read(lobbySocketServiceProvider)
        .results
        .listen(processResult);
  }

  void setActiveDesk(int? deskId) {
    if (!_sessionActive) return;
    final validDeskId = deskId != null && deskId > 0 ? deskId : null;
    _activeDeskId = validDeskId;
    state = state.copyWith(
      activeDeskId: validDeskId,
      clearActiveDesk: validDeskId == null,
    );
  }

  void stopSession() {
    _sessionActive = false;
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
    final deskId = _activeDeskId;
    final memberUserId = _memberUserId;
    if (!_sessionActive ||
        deskId == null ||
        memberUserId == null ||
        result.deskId != deskId ||
        state.dialogRequested) {
      return;
    }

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
    state = state.copyWith(logoutStarted: true);
    return true;
  }
}
