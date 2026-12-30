import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/baccarat_detail_models.dart';
import 'package:newsworld/features/game_detail/detail_amount_format.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_betting_panel.dart';

void main() {
  test(
    'whole amounts omit decimals and fractional amounts keep their digits',
    () {
      expect(formatDetailAmount(1500), '1500');
      expect(formatDetailAmount(2970), '2970');
      expect(formatDetailAmount(2100), '2100');
      expect(formatDetailAmount(0), '0');
      expect(formatDetailAmount(970.5), '970.5');
      expect(formatDetailAmount(970.25), '970.25');
      expect(formatDetailAmount(1500.5), '1500.5');
    },
  );

  test('API decimal strings collapse only when the value is whole', () {
    for (final raw in ['1500.00', '970.00', '2100.00', 1500, 2970]) {
      final profile = BaccaratMemberProfile.fromApi({
        'data': {
          'user': {'balance': raw},
        },
      });
      expect(formatDetailAmount(profile.balance), isNot(contains('.')));
      expect(
        formatDetailAmount(profile.balance),
        profile.balance.round().toString(),
      );
    }

    final fractional = BaccaratMemberProfile.fromApi({
      'data': {
        'user': {'balance': '970.50'},
      },
    });
    expect(fractional.balance, 970.5);
    expect(formatDetailAmount(fractional.balance), '970.5');
  });

  testWidgets('summary row shows the formatted balance and confirmed bet', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: BaccaratBettingPanel(
              options: const [
                BaccaratResultOption(
                  id: 1,
                  key: 'player',
                  name: '闲',
                  ratio: 1,
                  position: 1,
                ),
              ],
              confirmedBets: const {
                'player': BaccaratConfirmedBet(
                  resultId: 1,
                  amount: 970.5,
                  image: '',
                ),
              },
              confirmedTotalAmount: 970.5,
              pendingBets: const {},
              poolTotals: const {},
              chipDenominations: const [50, 100, 500, 1000],
              selectedChip: 50,
              balance: 1500,
              minBet: 10,
              maxBet: 10000,
              bettingOpen: true,
              secondsRemaining: 20,
              submitting: false,
              canceling: false,
              onSelectChip: (_) {},
              onPlaceBet: (_) {},
              onConfirmZone: (_) {},
              onCancelZone: (_) {},
              onCancel: () {},
              onHistory: () {},
              onCustomerService: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('总分:1500', findRichText: true), findsOneWidget);
    expect(find.text('投注:970.5', findRichText: true), findsOneWidget);
    expect(find.text('总分:1500.00', findRichText: true), findsNothing);
    expect(find.text('投注:970.50', findRichText: true), findsNothing);
  });
}
