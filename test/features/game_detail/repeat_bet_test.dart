import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/baccarat_detail_models.dart';
import 'package:newsworld/features/game_detail/repeat_bet.dart';

void main() {
  const player = BaccaratResultOption(
    id: 1,
    key: 'player',
    name: '闲',
    ratio: 1,
    position: 1,
  );
  const banker = BaccaratResultOption(
    id: 2,
    key: 'banker',
    name: '庄',
    ratio: 0.95,
    position: 2,
  );
  const playerPair = BaccaratResultOption(
    id: 3,
    key: 'playerPair',
    name: '闲对',
    ratio: 11,
    position: 3,
  );
  const options = [player, banker, playerPair];

  test('parses every position and amount in a stake list', () {
    expect(parseRepeatStakeText('闲: 50, 庄对: 100, 闲对: 20'), {
      '闲': 50,
      '庄对': 100,
      '闲对': 20,
    });
  });

  test('uses this desk’s earlier round and skips another desk', () {
    final amounts = repeatAmountsForDesk(
      rows: const [
        DeskStakeRow(deskName: '11/8/4', betName: '庄: 500'),
        DeskStakeRow(deskName: '1/3/9', betName: '闲: 50'),
        DeskStakeRow(deskName: '1/3/8', betName: '闲: 100, 闲对: 50'),
      ],
      deskName: '1',
      sessionNo: 3,
      roundNo: 9,
      options: options,
    );

    expect(amounts, {1: 100, 3: 50});
  });

  test('a desk with only the current round has nothing to repeat', () {
    expect(
      repeatAmountsForDesk(
        rows: const [DeskStakeRow(deskName: '1/3/9', betName: '闲: 50')],
        deskName: '1',
        sessionNo: 3,
        roundNo: 9,
        options: options,
      ),
      isNull,
    );
  });

  test('an empty stake list has nothing to repeat', () {
    expect(
      repeatAmountsForDesk(
        rows: const [],
        deskName: '1',
        sessionNo: 3,
        roundNo: 9,
        options: options,
      ),
      isNull,
    );
  });

  test('empty history stays empty for every session and round', () {
    const cases = <(int, int)>[
      (1, 0),
      (1, 1),
      (2, 0),
      (2, 8),
      (8, 15),
    ];
    for (final (sessionNo, roundNo) in cases) {
      expect(
        repeatAmountsForDesk(
          rows: [
            DeskStakeRow(
              deskName: '1/$sessionNo/$roundNo',
              betName: '闲: 999',
            ),
          ],
          deskName: '1',
          sessionNo: sessionNo,
          roundNo: roundNo,
          options: options,
        ),
        isNull,
        reason: 'session $sessionNo round $roundNo',
      );
    }
  });

  test('session 1 round 0 still restores an earlier round', () {
    final amounts = repeatAmountsForDesk(
      rows: const [
        DeskStakeRow(deskName: '1/1/0', betName: '闲: 999'),
        DeskStakeRow(deskName: '1/9/40', betName: '闲: 50, 庄: 100'),
        DeskStakeRow(deskName: '2/1/4', betName: '庄: 500'),
      ],
      deskName: '1',
      sessionNo: 1,
      roundNo: 0,
      options: options,
    );

    expect(amounts, {1: 50, 2: 100});
  });
}
