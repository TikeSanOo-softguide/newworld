import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/betting_chip_stack.dart';

void main() {
  const denominations = [
    1,
    5,
    10,
    50,
    100,
    500,
    1000,
    5000,
    10000,
    50000,
    100000,
  ];

  test('greedily decomposes repeated 50-unit bets by aggregate amount', () {
    expect(breakAmountIntoChipDenominations(50, denominations), [50]);
    expect(breakAmountIntoChipDenominations(100, denominations), [100]);
    expect(breakAmountIntoChipDenominations(150, denominations), [100, 50]);
    expect(breakAmountIntoChipDenominations(200, denominations), [100, 100]);
    expect(breakAmountIntoChipDenominations(250, denominations), [
      100,
      100,
      50,
    ]);
  });

  test('uses available denominations in descending order', () {
    expect(breakAmountIntoChipDenominations(250000, [50, 100000, 50000, 100]), [
      100000,
      100000,
      50000,
    ]);
  });

  test('returns no chips for non-positive amounts and ignores remainders', () {
    expect(breakAmountIntoChipDenominations(0, denominations), isEmpty);
    expect(breakAmountIntoChipDenominations(-50, denominations), isEmpty);
    expect(breakAmountIntoChipDenominations(7, [5]), [5]);
  });
}
