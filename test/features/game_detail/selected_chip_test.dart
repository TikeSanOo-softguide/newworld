import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/selected_chip.dart';

void main() {
  const displayed = [1, 5, 10, 50, 100, 500, 1000, 5000, 10000, 50000];

  test('a chosen coin survives another desk and a return from the lobby', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final chips = container.read(selectedChipProvider.notifier);

    chips.useDefaultIfUnset(displayed);
    expect(container.read(selectedChipProvider), 50);

    for (final value in [50000, 10, 100, 10000]) {
      chips.select(value);
      chips.useDefaultIfUnset(displayed);
      expect(container.read(selectedChipProvider), value);
    }
  });

  test('an unsupported coin is not replaced by another denomination', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(selectedChipProvider.notifier).select(3);
    container.read(selectedChipProvider.notifier).useDefaultIfUnset(displayed);
    expect(container.read(selectedChipProvider), 3);
  });
}
