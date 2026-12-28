import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../preload/lobby_preload.dart';
import '../supported_desk_ids.dart';

final lobbyWatchSetProvider =
    NotifierProvider<LobbyWatchSet, LobbyWatchSetState>(LobbyWatchSet.new);

final Object _defaultDetailOwner = Object();

class LobbyWatchSetState {
  const LobbyWatchSetState({
    this.lobbyDeskIds = const <int>{},
    this.detailDeskId,
    this.syncRequestId = 0,
  });

  final Set<int> lobbyDeskIds;
  final int? detailDeskId;
  final int syncRequestId;

  LobbyWatchSetState copyWith({
    Set<int>? lobbyDeskIds,
    int? detailDeskId,
    bool clearDetailDesk = false,
    int? syncRequestId,
  }) {
    return LobbyWatchSetState(
      lobbyDeskIds: lobbyDeskIds ?? this.lobbyDeskIds,
      detailDeskId: clearDetailDesk ? null : detailDeskId ?? this.detailDeskId,
      syncRequestId: syncRequestId ?? this.syncRequestId,
    );
  }
}

class _DetailDeskOwner {
  _DetailDeskOwner(this.owner, this.deskId);

  final Object owner;
  int deskId;
}

/// Pages declare the desks they need. The session host applies the effective
/// union to the shared socket. Removing one Detail owner cannot drop another
/// owner's declaration, even when both published the same desk id.
class LobbyWatchSet extends Notifier<LobbyWatchSetState> {
  final List<_DetailDeskOwner> _detailOwners = <_DetailDeskOwner>[];

  @override
  LobbyWatchSetState build() => const LobbyWatchSetState();

  int? get currentDetailDeskId {
    if (!ref.mounted) return null;
    return state.detailDeskId;
  }

  void declareLobbyDesks(Iterable<int> deskIds) {
    if (!ref.mounted) return;
    final next = deskIds.where((id) => id > 0).toSet();
    if (state.lobbyDeskIds.length == next.length &&
        state.lobbyDeskIds.containsAll(next)) {
      return;
    }
    state = state.copyWith(lobbyDeskIds: Set.unmodifiable(next));
  }

  void clearLobbyDesks() {
    if (!ref.mounted || state.lobbyDeskIds.isEmpty) return;
    state = state.copyWith(lobbyDeskIds: const <int>{});
  }

  /// Clears lobby desks only when they still match [ownedDeskIds].
  void releaseLobbyDesks(Set<int> ownedDeskIds) {
    if (!ref.mounted || ownedDeskIds.isEmpty) return;
    if (state.lobbyDeskIds.length != ownedDeskIds.length ||
        !state.lobbyDeskIds.containsAll(ownedDeskIds)) {
      return;
    }
    clearLobbyDesks();
  }

  void declareDetailDesk(int deskId, {Object? owner}) {
    if (!ref.mounted || deskId <= 0) return;
    final resolvedOwner = owner ?? _defaultDetailOwner;
    _detailOwners.removeWhere((entry) => identical(entry.owner, resolvedOwner));
    _detailOwners.add(_DetailDeskOwner(resolvedOwner, deskId));
    state = state.copyWith(detailDeskId: deskId);
  }

  /// Clears [deskId] only when that owner still holds the declaration.
  /// A remaining owner is restored, including another owner of the same desk.
  void releaseDetailDesk(int deskId, {Object? owner}) {
    if (!ref.mounted) return;
    final resolvedOwner = owner ?? _defaultDetailOwner;
    final index = _detailOwners.indexWhere(
      (entry) => identical(entry.owner, resolvedOwner),
    );
    if (index < 0) return;
    if (owner == null && _detailOwners[index].deskId != deskId) return;
    _detailOwners.removeAt(index);
    _publishCurrentDetailDesk();
  }

  void requestSync() {
    if (!ref.mounted) return;
    state = state.copyWith(syncRequestId: state.syncRequestId + 1);
  }

  void _publishCurrentDetailDesk() {
    if (_detailOwners.isEmpty) {
      if (state.detailDeskId == null) return;
      state = state.copyWith(clearDetailDesk: true);
      return;
    }
    state = state.copyWith(detailDeskId: _detailOwners.last.deskId);
  }
}

/// Existing product rule: watch every supported lobby desk, plus the open desk.
Set<int> effectiveLobbyWatchDeskIds({
  required LobbySnapshot snapshot,
  required LobbyWatchSetState watches,
  int? activeDeskId,
}) {
  final deskIds = <int>{
    ...supportedLobbyDeskIds(snapshot),
    ...watches.lobbyDeskIds,
  };
  final extraDeskId = watches.detailDeskId ?? activeDeskId;
  if (extraDeskId != null && extraDeskId > 0) {
    deskIds.add(extraDeskId);
  }
  if (activeDeskId != null && activeDeskId > 0) {
    deskIds.add(activeDeskId);
  }
  return Set.unmodifiable(deskIds);
}
