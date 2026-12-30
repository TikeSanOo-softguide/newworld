import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/lobby/realtime/lobby_watch_set.dart';
import 'package:newsworld/features/preload/lobby_preload.dart';

void main() {
  const snapshot = LobbySnapshot(
    games: [
      {'id': 2, 'type': 'BACCARAT'},
    ],
    desks: [
      {
        'id': 4,
        'game_id': 2,
        'game': {'type': 'BACCARAT'},
      },
      {
        'id': 5,
        'game_id': 2,
        'game': {'type': 'BACCARAT'},
      },
    ],
    cameras: [],
    parameterSettings: [],
    failures: [],
  );

  test('effective watch set unions lobby desks with the open desk', () {
    expect(
      effectiveLobbyWatchDeskIds(
        snapshot: snapshot,
        watches: const LobbyWatchSetState(detailDeskId: 9),
        activeDeskId: 9,
      ),
      {4, 5, 9},
    );
  });

  test('an older Detail release cannot drop a newer declared desk', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final watches = container.read(lobbyWatchSetProvider.notifier);
    final older = Object();
    final newer = Object();

    watches.declareDetailDesk(4, owner: older);
    watches.declareDetailDesk(5, owner: newer);
    watches.releaseDetailDesk(4, owner: older);

    expect(container.read(lobbyWatchSetProvider).detailDeskId, 5);
  });

  test('a newer same-desk release restores the remaining owner', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final watches = container.read(lobbyWatchSetProvider.notifier);
    final older = Object();
    final newer = Object();

    watches.declareDetailDesk(4, owner: older);
    watches.declareDetailDesk(4, owner: newer);
    watches.releaseDetailDesk(4, owner: newer);

    expect(container.read(lobbyWatchSetProvider).detailDeskId, 4);

    watches.releaseDetailDesk(4, owner: older);
    expect(container.read(lobbyWatchSetProvider).detailDeskId, isNull);
  });

  test('clearing lobby declarations keeps preload desks in the effective set', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final watches = container.read(lobbyWatchSetProvider.notifier);
    watches.declareLobbyDesks(const [4, 5]);
    watches.clearLobbyDesks();

    expect(
      effectiveLobbyWatchDeskIds(
        snapshot: snapshot,
        watches: container.read(lobbyWatchSetProvider),
      ),
      {4, 5},
    );
  });
}
