import '../../core/network/json_numbers.dart';
import '../preload/lobby_preload.dart';

Set<int> supportedLobbyDeskIds(LobbySnapshot snapshot, {int? activeDeskId}) {
  final gameTypes = <int, String>{};
  for (final game in snapshot.games) {
    final id = parseJsonInt(game['id']);
    if (id == null) continue;
    gameTypes[id] = game['type']?.toString().toUpperCase() ?? '';
  }

  final deskIds = <int>{};
  for (final desk in snapshot.desks) {
    final deskId = parseJsonInt(desk['id']);
    if (deskId == null) continue;
    final game = desk['game'];
    final gameType =
        (game is Map ? game['type']?.toString() : null)?.toUpperCase() ??
        gameTypes[parseJsonInt(desk['game_id'])];
    if (gameType == 'BACCARAT' || gameType == 'LONGHU') {
      deskIds.add(deskId);
    }
  }
  if (activeDeskId != null && activeDeskId > 0) {
    deskIds.add(activeDeskId);
  }
  return Set.unmodifiable(deskIds);
}
