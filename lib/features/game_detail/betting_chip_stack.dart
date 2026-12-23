List<int> breakAmountIntoChipDenominations(
  num amount,
  Iterable<int> denominations,
) {
  if (amount <= 0) return const [];

  final sorted = denominations.where((value) => value > 0).toSet().toList()
    ..sort((a, b) => b.compareTo(a));
  var remaining = amount;
  final chips = <int>[];

  for (final denomination in sorted) {
    final count = (remaining / denomination).floor();
    if (count == 0) continue;
    chips.addAll(List<int>.filled(count, denomination));
    remaining -= count * denomination;
  }

  return List.unmodifiable(chips);
}
