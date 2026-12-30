import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/baccarat_detail_models.dart';
import 'package:newsworld/features/lobby/realtime/live_table_events.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_betting_panel.dart';

const _options = [
  BaccaratResultOption(id: 1, key: 'player', name: '闲', ratio: 1, position: 1),
  BaccaratResultOption(
    id: 2,
    key: 'banker',
    name: '庄',
    ratio: 0.95,
    position: 2,
  ),
  BaccaratResultOption(id: 3, key: 'tie', name: '和', ratio: 8, position: 3),
  BaccaratResultOption(id: 4, key: 'dragon', name: '龙', ratio: 1, position: 4),
  BaccaratResultOption(id: 5, key: 'tiger', name: '虎', ratio: 1, position: 5),
];

const _denominations = [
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

void main() {
  testWidgets(
    'winning settlement chip remains visible as it passes dealt cards',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const cards = DeskCardSnapshot(
        deskId: 1,
        kind: DeskCardKind.baccarat,
        slots: {'p1': 'S2', 'p2': 'H3', 'b1': 'D4', 'b2': 'C5'},
      );
      var settlementActive = false;
      var showCards = true;
      var finished = false;
      late StateSetter rebuild;

      Widget panel() => SizedBox(
        width: 1280,
        height: 900,
        child: StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return Stack(
              children: [
                BaccaratBettingPanel(
                  options: _options,
                  confirmedBets: const {
                    'player': BaccaratConfirmedBet(
                      resultId: 1,
                      amount: 50,
                      image: '',
                    ),
                  },
                  confirmedTotalAmount: 50,
                  pendingBets: const {},
                  poolTotals: const {},
                  chipDenominations: _denominations,
                  selectedChip: 50,
                  balance: 1000,
                  minBet: 50,
                  maxBet: 50000,
                  bettingOpen: false,
                  secondsRemaining: 0,
                  submitting: false,
                  canceling: false,
                  onSelectChip: (_) {},
                  onPlaceBet: (_) {},
                  onConfirmZone: (_) {},
                  onCancelZone: (_) {},
                  onCancel: () {},
                  onHistory: () {},
                  onCustomerService: () {},
                  cards: showCards ? cards : null,
                  settlementMotion: settlementActive
                      ? const {'player': true}
                      : const {},
                  settlementAmounts: settlementActive
                      ? const {'player': 50}
                      : const {},
                  settlementFinished: finished ? const {'player'} : const {},
                  settlementAnimationId: 7,
                ),
                if (settlementActive)
                  const Positioned.fill(
                    child: IgnorePointer(
                      child: Center(
                        child: DecoratedBox(
                          key: ValueKey('page-result-badge'),
                          decoration: BoxDecoration(color: Color(0xE6222222)),
                          child: SizedBox(width: 120, height: 76),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      );

      await tester.pumpWidget(MaterialApp(home: Scaffold(body: panel())));
      final chip = find.byKey(const ValueKey('settlement-chip-image-1'));
      final card = find.byKey(const ValueKey('card-p1'));
      final boardHeight = tester
          .getSize(find.byKey(const ValueKey('baccarat-betting-board-slot')))
          .height;
      final travelDistance =
          256.0 < (boardHeight * 0.72 > 900 * 0.28
              ? boardHeight * 0.72
              : 900 * 0.28)
          ? 256.0
          : (boardHeight * 0.72 > 900 * 0.28
                ? boardHeight * 0.72
                : 900 * 0.28);

      rebuild(() => settlementActive = true);
      await tester.pump();
      expect(chip, findsOneWidget);
      expect(card, findsOneWidget);
      final start = tester.getTopLeft(chip);

      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 800));
      final middle = tester.getTopLeft(chip);
      expect(middle.dy, greaterThan(start.dy + 12));
      expect(find.byKey(const ValueKey('page-result-badge')), findsOneWidget);
      expect(card, findsOneWidget);
      // Early in the motion the chip still crosses the dealt-card band.
      expect(tester.getRect(chip).overlaps(tester.getRect(card)), isTrue);

      await tester.pump(const Duration(milliseconds: 1200));
      final late = tester.getTopLeft(chip);
      expect(late.dy, greaterThan(middle.dy + 12));
      final opacity = find.ancestor(of: chip, matching: find.byType(Opacity));
      expect(tester.widget<Opacity>(opacity.first).opacity, greaterThan(0));
      expect(tester.takeException(), isNull);

      await tester.pump(const Duration(milliseconds: 1500));
      expect(card, findsOneWidget);
      expect(tester.getTopLeft(chip).dy, greaterThan(late.dy));
      expect(
        tester.getTopLeft(chip).dy,
        closeTo(start.dy + travelDistance, 2),
      );
      expect(tester.widget<Opacity>(opacity.first).opacity, 0);

      rebuild(() => finished = true);
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.byKey(const ValueKey('settlement-chip-image-1')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('zone-chip-1')), findsNothing);

      rebuild(() {
        settlementActive = false;
        finished = false;
      });
      await tester.pump();
      rebuild(() {
        settlementActive = true;
        showCards = false;
      });
      await tester.pump();
      expect(card, findsNothing);
      final noCardStart = tester.getTopLeft(chip);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 1200));
      expect(tester.getTopLeft(chip).dy, greaterThan(noCardStart.dy + 20));
      expect(tester.widget<Opacity>(opacity.first).opacity, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 2400));
      expect(tester.widget<Opacity>(opacity.first).opacity, 0);
      rebuild(() => finished = true);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('settlement chips paint above cards in either arrival order', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const cards = DeskCardSnapshot(
      deskId: 1,
      kind: DeskCardKind.baccarat,
      slots: {'p1': 'S2', 'p2': 'H3', 'b1': 'D4', 'b2': 'C5'},
    );
    final pending = <int, num>{};
    var settlementActive = false;
    var showCards = true;
    late StateSetter rebuild;

    Widget panel() => SizedBox(
      width: 800,
      height: 420,
      child: StatefulBuilder(
        builder: (context, setState) {
          rebuild = setState;
          return BaccaratBettingPanel(
            options: _options,
            confirmedBets: const {
              'player': BaccaratConfirmedBet(
                resultId: 1,
                amount: 50,
                image: '',
              ),
            },
            confirmedTotalAmount: 50,
            pendingBets: pending,
            poolTotals: const {},
            chipDenominations: _denominations,
            selectedChip: 50,
            balance: 1000,
            minBet: 50,
            maxBet: 50000,
            bettingOpen: false,
            secondsRemaining: 0,
            submitting: false,
            canceling: false,
            onSelectChip: (_) {},
            onPlaceBet: (_) {},
            onConfirmZone: (_) {},
            onCancelZone: (_) {},
            onCancel: () {},
            onHistory: () {},
            onCustomerService: () {},
            cards: showCards ? cards : null,
            settlementMotion: settlementActive
                ? const {'player': false}
                : const {},
            settlementAmounts: settlementActive
                ? const {'player': 50}
                : const {},
            settlementAnimationId: 1,
          );
        },
      ),
    );

    Future<void> pumpPanel() =>
        tester.pumpWidget(MaterialApp(home: Scaffold(body: panel())));

    void expectPaintOrder({required bool cardsAboveZones}) {
      final board = tester.widget<Stack>(
        find.byKey(const ValueKey('baccarat-board-stack')),
      );
      final children = board.children;
      final cardsIndex = children.indexWhere(
        (child) => child.key == const ValueKey('baccarat-card-overlay'),
      );
      final zonesIndex = children.indexWhere(
        (child) => child.key == const ValueKey('baccarat-betting-zones'),
      );
      expect(cardsIndex, isNonNegative);
      expect(zonesIndex, isNonNegative);
      if (cardsAboveZones) {
        expect(cardsIndex, greaterThan(zonesIndex));
      } else {
        expect(cardsIndex, lessThan(zonesIndex));
      }
    }

    await pumpPanel();
    expectPaintOrder(cardsAboveZones: true);
    expect(find.byKey(const ValueKey('card-p1')), findsOneWidget);

    rebuild(() => settlementActive = true);
    await tester.pump();
    // Cards stay above board zones so grid lines never cover dealt cards.
    expectPaintOrder(cardsAboveZones: true);
    final chip = find.byKey(const ValueKey('settlement-chip-image-1'));
    final chipStart = tester.getTopLeft(chip);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.getTopLeft(chip).dy, lessThan(chipStart.dy));
    expect(find.byKey(const ValueKey('card-p1')), findsOneWidget);

    rebuild(() {
      showCards = false;
      settlementActive = false;
    });
    await tester.pump();

    rebuild(() {
      settlementActive = true;
      showCards = false;
    });
    await tester.pump();
    expectPaintOrder(cardsAboveZones: true);
    final chipBeforeCards = tester.getTopLeft(chip);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 100));
    rebuild(() => showCards = true);
    await tester.pump();
    expectPaintOrder(cardsAboveZones: true);
    expect(find.byKey(const ValueKey('card-p1')), findsOneWidget);
    expect(tester.getTopLeft(chip).dy, lessThan(chipBeforeCards.dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders aggregate chip stacks and keeps them still on confirm', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final pending = <int, num>{};
    var confirmed = <String, BaccaratConfirmedBet>{};
    num confirmedTotal = 0;
    late StateSetter rebuild;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return SizedBox(
                width: 390,
                height: 420,
                child: BaccaratBettingPanel(
                  options: _options,
                  confirmedBets: confirmed,
                  confirmedTotalAmount: confirmedTotal,
                  pendingBets: pending,
                  poolTotals: const {},
                  chipDenominations: _denominations,
                  selectedChip: 50,
                  balance: 1000,
                  minBet: 50,
                  maxBet: 50000,
                  bettingOpen: true,
                  secondsRemaining: 20,
                  submitting: false,
                  canceling: false,
                  onSelectChip: (_) {},
                  onPlaceBet: (option) {
                    rebuild(() {
                      pending.update(
                        option.id,
                        (amount) => amount + 50,
                        ifAbsent: () => 50,
                      );
                    });
                  },
                  onConfirmZone: (option) {
                    rebuild(() {
                      final amount = pending.remove(option.id) ?? 0;
                      confirmed = {
                        ...confirmed,
                        option.key: BaccaratConfirmedBet(
                          resultId: option.id,
                          amount: (confirmed[option.key]?.amount ?? 0) + amount,
                          image: '',
                        ),
                      };
                      confirmedTotal += amount;
                    });
                  },
                  onCancelZone: (_) {},
                  onCancel: () {},
                  onHistory: () {},
                  onCustomerService: () {},
                ),
              );
            },
          ),
        ),
      ),
    );

    final playerZone = find.byKey(const ValueKey('bet-zone-player'));
    for (var index = 0; index < 5; index++) {
      await tester.tap(playerZone);
      await tester.pump();
      final firstChip = find.byKey(const ValueKey('zone-chip-1'));
      expect(firstChip, findsOneWidget);
      if (index == 0) {
        expect(
          (tester.widget<Image>(firstChip).image as AssetImage).assetName,
          'assets/images/coins/50chip.png',
        );
      } else if (index == 1) {
        expect(
          (tester.widget<Image>(firstChip).image as AssetImage).assetName,
          'assets/images/coins/100chip.png',
        );
        expect(find.byKey(const ValueKey('zone-chip-1-1')), findsNothing);
      } else if (index == 2) {
        expect(find.byKey(const ValueKey('zone-chip-1-1')), findsOneWidget);
        expect(
          (tester
                      .widget<Image>(
                        find.byKey(const ValueKey('zone-chip-1-1')),
                      )
                      .image
                  as AssetImage)
              .assetName,
          'assets/images/coins/50chip.png',
        );
      }
    }

    expect(
      tester.widget<Text>(find.byKey(const ValueKey('zone-amount-1'))).data,
      '250',
    );
    final playerChips = [
      find.byKey(const ValueKey('zone-chip-1')),
      find.byKey(const ValueKey('zone-chip-1-1')),
      find.byKey(const ValueKey('zone-chip-1-2')),
    ];
    for (final chip in playerChips) {
      expect(chip, findsOneWidget);
    }
    final assets = playerChips
        .map(
          (finder) =>
              (tester.widget<Image>(finder).image as AssetImage).assetName,
        )
        .toList();
    expect(assets, [
      'assets/images/coins/100chip.png',
      'assets/images/coins/100chip.png',
      'assets/images/coins/50chip.png',
    ]);

    final firstChipRect = tester.getRect(playerChips.first);
    final secondChipRect = tester.getRect(playerChips[1]);
    expect(secondChipRect.left, greaterThan(firstChipRect.left));
    expect(secondChipRect.left, lessThan(firstChipRect.right));
    expect(find.byKey(const ValueKey('bet-chip-flight-0')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('bet-zone-banker')));
    await tester.pump();
    expect(find.byKey(const ValueKey('zone-chip-2')), findsOneWidget);
    expect(
      (tester.widget<Image>(find.byKey(const ValueKey('zone-chip-2'))).image
              as AssetImage)
          .assetName,
      'assets/images/coins/50chip.png',
    );

    final playerChipTopsBeforeConfirm = playerChips
        .map(tester.getTopLeft)
        .toList();
    await tester.tap(find.byKey(const ValueKey('zone-confirm-1')));
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('zone-amount-1'))).data,
      '250',
    );
    for (var index = 0; index < playerChips.length; index++) {
      expect(
        tester.getTopLeft(playerChips[index]),
        playerChipTopsBeforeConfirm[index],
      );
    }
    expect(find.byKey(const ValueKey('zone-confirm-1')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'LONGHU win and loss stacks move together in opposite directions',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 1280,
              height: 360,
              child: BaccaratBettingPanel(
                longhu: true,
                options: _options,
                confirmedBets: const {
                  'dragon': BaccaratConfirmedBet(
                    resultId: 4,
                    amount: 250,
                    image: '',
                  ),
                  'tiger': BaccaratConfirmedBet(
                    resultId: 5,
                    amount: 150,
                    image: '',
                  ),
                },
                confirmedTotalAmount: 400,
                pendingBets: const {},
                poolTotals: const {},
                chipDenominations: _denominations,
                selectedChip: 50,
                balance: 1000,
                minBet: 50,
                maxBet: 50000,
                bettingOpen: false,
                secondsRemaining: 0,
                submitting: false,
                canceling: false,
                onSelectChip: (_) {},
                onPlaceBet: (_) {},
                onConfirmZone: (_) {},
                onCancelZone: (_) {},
                onCancel: () {},
                onHistory: () {},
                onCustomerService: () {},
                settlementMotion: const {'dragon': true, 'tiger': false},
                settlementAmounts: const {'dragon': 250, 'tiger': 150},
                settlementAnimationId: 1,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final dragonChip = find.byKey(const ValueKey('settlement-chip-image-4'));
      final dragonSecondChip = find.byKey(
        const ValueKey('settlement-chip-image-4-1'),
      );
      final tigerChip = find.byKey(const ValueKey('settlement-chip-image-5'));
      final dragonStart = tester.getTopLeft(dragonChip);
      final dragonSecondStart = tester.getTopLeft(dragonSecondChip);
      final tigerStart = tester.getTopLeft(tigerChip);

      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 1750));

      expect(tester.getTopLeft(dragonChip).dy, greaterThan(dragonStart.dy));
      expect(tester.getTopLeft(tigerChip).dy, lessThan(tigerStart.dy));
      expect(
        tester.getTopLeft(dragonSecondChip).dy - dragonSecondStart.dy,
        closeTo(tester.getTopLeft(dragonChip).dy - dragonStart.dy, 0.1),
      );
      expect(
        tester
            .widget<Opacity>(
              find
                  .ancestor(of: dragonChip, matching: find.byType(Opacity))
                  .first,
            )
            .opacity,
        closeTo(0.5, 0.02),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
