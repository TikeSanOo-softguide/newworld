import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/lobby/supported_desk_ids.dart';
import 'package:newsworld/features/preload/lobby_preload.dart';

void main() {
  test('includes the active desk even when it is absent from the snapshot', () {
    expect(supportedLobbyDeskIds(LobbySnapshot.empty, activeDeskId: 83), {83});
  });

  test('ignores invalid active desk IDs', () {
    expect(
      supportedLobbyDeskIds(LobbySnapshot.empty, activeDeskId: 0),
      isEmpty,
    );
  });
}
