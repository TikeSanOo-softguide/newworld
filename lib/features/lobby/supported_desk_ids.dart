import '../preload/lobby_preload.dart';

Set<int> supportedLobbyDeskIds(LobbySnapshot snapshot, {int? activeDeskId}) {
  final gameTypes = <int, String>{};
  for (final game in snapshot.games) {
    final id = _asInt(game['id']);
    if (id == null) continue;
    gameTypes[id] = game['type']?.toString().toUpperCase() ?? '';
  }

  final deskIds = <int>{};
  for (final desk in snapshot.desks) {
    final deskId = _asInt(desk['id']);
    if (deskId == null) continue;
    final game = desk['game'];
    final gameType =
        (game is Map ? game['type']?.toString() : null)?.toUpperCase() ??
        gameTypes[_asInt(desk['game_id'])];
    if (gameType == 'BACCARAT' || gameType == 'LONGHU') {
      deskIds.add(deskId);
    }
  }
  if (activeDeskId != null && activeDeskId > 0) {
    deskIds.add(activeDeskId);
  }
  return Set.unmodifiable(deskIds);
}

int? _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}
