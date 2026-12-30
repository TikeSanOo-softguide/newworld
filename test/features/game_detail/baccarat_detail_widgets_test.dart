import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/selected_chip.dart';
import 'package:newsworld/features/game_detail/baccarat_detail_models.dart';
import 'package:newsworld/features/game_detail/detail_portrait_layout.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_betting_panel.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_roadmap_panel.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_video_panel.dart';
import 'package:newsworld/features/lobby/models/lobby_round_result.dart';
import 'package:newsworld/features/lobby/roadmap/roadmap_metrics.dart';
import 'package:newsworld/features/lobby/roadmap/roadmap_painter.dart';

void main() {
  testWidgets('betting panel fits a narrow mobile viewport and stages bets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final placedOptions = <String>[];
    final pendingBets = <int, num>{};
    var longhu = false;
    var selectedChip = 50;
    late StateSetter rebuildPanel;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                rebuildPanel = setState;
                final viewSize = MediaQuery.sizeOf(context);
                final layout = detailPortraitLayout(
                  width: viewSize.width,
                  availableHeight: viewSize.height,
                );
                return ListView(
                  children: [
                    SizedBox(
                      height: layout.bettingHeight,
                      child: BaccaratBettingPanel(
                      longhu: longhu,
                      options: const [
                        BaccaratResultOption(
                          id: 1,
                          key: 'player',
                          name: '闲',
                          ratio: 1,
                          position: 1,
                        ),
                        BaccaratResultOption(
                          id: 2,
                          key: 'banker',
                          name: '庄',
                          ratio: 0.95,
                          position: 2,
                        ),
                        BaccaratResultOption(
                          id: 3,
                          key: 'tie',
                          name: '和',
                          ratio: 8,
                          position: 3,
                        ),
                        BaccaratResultOption(
                          id: 4,
                          key: 'playerPair',
                          name: '闲对',
                          ratio: 11,
                          position: 4,
                        ),
                        BaccaratResultOption(
                          id: 5,
                          key: 'bankerPair',
                          name: '庄对',
                          ratio: 11,
                          position: 5,
                        ),
                        BaccaratResultOption(
                          id: 9,
                          key: 'big',
                          name: '大',
                          ratio: 0.5,
                          position: 6,
                        ),
                        BaccaratResultOption(
                          id: 10,
                          key: 'small',
                          name: '小',
                          ratio: 1.5,
                          position: 7,
                        ),
                        BaccaratResultOption(
                          id: 11,
                          key: 'lucky7Two',
                          name: '幸运7',
                          ratio: 6,
                          position: 8,
                        ),
                        BaccaratResultOption(
                          id: 12,
                          key: 'lucky7Three',
                          name: '幸运7',
                          ratio: 15,
                          position: 9,
                        ),
                        BaccaratResultOption(
                          id: 13,
                          key: 'lucky6Two',
                          name: '幸运6',
                          ratio: 12,
                          position: 10,
                        ),
                        BaccaratResultOption(
                          id: 14,
                          key: 'lucky6Three',
                          name: '幸运6',
                          ratio: 20,
                          position: 11,
                        ),
                        BaccaratResultOption(
                          id: 6,
                          key: 'dragon',
                          name: '龙',
                          ratio: 1,
                          position: 6,
                        ),
                        BaccaratResultOption(
                          id: 8,
                          key: 'tiger',
                          name: '虎',
                          ratio: 1,
                          position: 8,
                        ),
                      ],
                      confirmedBets: const {},
                      confirmedTotalAmount: 0,
                      pendingBets: pendingBets,
                      poolTotals: const {},
                      chipDenominations: const [
                        50,
                        100,
                        1000,
                        5000,
                        10000,
                        50000,
                      ],
                      selectedChip: selectedChip,
                      balance: 1000,
                      minBet: 100,
                      maxBet: 50000,
                      bettingOpen: true,
                      secondsRemaining: 20,
                      submitting: false,
                      canceling: false,
                      onSelectChip: (chip) {
                        setState(() => selectedChip = chip);
                      },
                      onPlaceBet: (option) {
                        placedOptions.add(option.key);
                        setState(() {
                          pendingBets.update(
                            option.id,
                            (amount) => amount + selectedChip,
                            ifAbsent: () => selectedChip,
                          );
                        });
                      },
                      onConfirmZone: (_) {},
                      onCancelZone: (_) {},
                      onCancel: () {},
                      onHistory: () {},
                      onCustomerService: () {},
                      ),
                    ),
                    BaccaratRoadmapPanel(
                      results: List.generate(
                        40,
                        (index) => LobbyRoundResult(
                          deskId: 4,
                          roundId: index + 1,
                          key: index.isEven ? 'banker|bankerPair' : 'player',
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('庄对'), findsWidgets);
    expect(find.text('幸运7'), findsOneWidget);
    expect(find.text('幸运6'), findsOneWidget);
    expect(find.text('1:6'), findsOneWidget);
    expect(find.text('1:15'), findsOneWidget);
    expect(find.text('1:12'), findsOneWidget);
    expect(find.text('1:20'), findsOneWidget);
    final playerPairRect = tester.getRect(
      find.byKey(const ValueKey('bet-zone-playerPair')),
    );
    final playerRect = tester.getRect(
      find.byKey(const ValueKey('bet-zone-player')),
    );
    final bankerPairRect = tester.getRect(
      find.byKey(const ValueKey('bet-zone-bankerPair')),
    );
    final bankerRect = tester.getRect(
      find.byKey(const ValueKey('bet-zone-banker')),
    );
    final lucky7TwoRect = tester.getRect(
      find.byKey(const ValueKey('bet-zone-lucky7Two')),
    );
    final lucky7ThreeRect = tester.getRect(
      find.byKey(const ValueKey('bet-zone-lucky7Three')),
    );
    final lucky6TwoRect = tester.getRect(
      find.byKey(const ValueKey('bet-zone-lucky6Two')),
    );
    final lucky6ThreeRect = tester.getRect(
      find.byKey(const ValueKey('bet-zone-lucky6Three')),
    );
    final lucky7GroupRect = tester.getRect(
      find.byKey(const ValueKey('baccarat-lucky7-group')),
    );
    final lucky6GroupRect = tester.getRect(
      find.byKey(const ValueKey('baccarat-lucky6-group')),
    );
    final bigRect = tester.getRect(find.byKey(const ValueKey('bet-zone-big')));
    final smallRect = tester.getRect(
      find.byKey(const ValueKey('bet-zone-small')),
    );
    final tieRect = tester.getRect(find.byKey(const ValueKey('bet-zone-tie')));
    final boardRect = tester.getRect(
      find.byKey(const ValueKey('baccarat-betting-board')),
    );
    final centerWidth =
        lucky7TwoRect.width +
        lucky7ThreeRect.width +
        lucky6TwoRect.width +
        lucky6ThreeRect.width;
    expect(playerPairRect.width, closeTo(playerRect.width, 0.1));
    expect(bankerPairRect.width, closeTo(bankerRect.width, 0.1));
    expect(playerPairRect.height / playerRect.height, closeTo(0.5, 0.01));
    expect(bankerPairRect.height / bankerRect.height, closeTo(0.5, 0.01));
    expect(playerPairRect.width / boardRect.width, closeTo(0.29, 0.015));
    expect(centerWidth / boardRect.width, closeTo(0.42, 0.015));
    expect(bankerPairRect.width / boardRect.width, closeTo(0.29, 0.015));
    expect(lucky7TwoRect.height, closeTo(lucky7ThreeRect.height, 0.1));
    expect(lucky6TwoRect.height, closeTo(lucky6ThreeRect.height, 0.1));
    expect(lucky7TwoRect.top, closeTo(lucky6TwoRect.top, 0.1));
    expect(lucky7TwoRect.left, lessThan(lucky7ThreeRect.left));
    expect(lucky7GroupRect.height, closeTo(bigRect.height, 0.1));
    expect(lucky7GroupRect.height, closeTo(tieRect.height, 0.1));
    expect(lucky7GroupRect.height, closeTo(lucky6GroupRect.height, 0.1));
    expect(bigRect.height, closeTo(smallRect.height, 0.1));
    final lucky7TitleRect = tester.getRect(find.text('幸运7'));
    final lucky7TwoOddsRect = tester.getRect(find.text('1:6'));
    final lucky7ThreeOddsRect = tester.getRect(find.text('1:15'));
    final lucky6TitleRect = tester.getRect(find.text('幸运6'));
    final lucky6TwoOddsRect = tester.getRect(find.text('1:12'));
    final lucky6ThreeOddsRect = tester.getRect(find.text('1:20'));
    expect(
      lucky7TwoOddsRect.center.dy,
      closeTo(lucky7ThreeOddsRect.center.dy, 0.1),
    );
    expect(
      lucky6TwoOddsRect.center.dy,
      closeTo(lucky6ThreeOddsRect.center.dy, 0.1),
    );
    expect(
      lucky7TwoOddsRect.top - lucky7TitleRect.bottom,
      lessThanOrEqualTo(4),
    );
    expect(
      lucky6TwoOddsRect.top - lucky6TitleRect.bottom,
      lessThanOrEqualTo(4),
    );
    expect(
      lucky7ThreeOddsRect.left - lucky7TwoOddsRect.right,
      lessThanOrEqualTo(5),
    );
    expect(
      lucky6ThreeOddsRect.left - lucky6TwoOddsRect.right,
      lessThanOrEqualTo(5),
    );
    expect(
      lucky7TwoOddsRect.center.dx,
      lessThan(lucky7ThreeOddsRect.center.dx),
    );
    expect(
      lucky6TwoOddsRect.center.dx,
      lessThan(lucky6ThreeOddsRect.center.dx),
    );
    expect(
      (lucky7TitleRect.top + lucky7ThreeOddsRect.bottom) / 2,
      closeTo(lucky7GroupRect.center.dy, 1),
    );
    expect(
      (lucky6TitleRect.top + lucky6ThreeOddsRect.bottom) / 2,
      closeTo(lucky6GroupRect.center.dy, 1),
    );
    final luckyOddsSize = tester
        .widget<Text>(find.text('1:6').first)
        .style!
        .fontSize!;
    expect(luckyOddsSize, greaterThanOrEqualTo(lucky7TwoRect.height * 0.20));
    expect(find.byKey(const ValueKey('selected-chip-50')), findsOneWidget);
    // Compact tray shows exactly four complete chips; later denominations
    // stay reachable by scrolling (not as a partial fifth peek).
    expect(find.bySemanticsLabel('筹码 50'), findsOneWidget);
    expect(find.bySemanticsLabel('筹码 100'), findsOneWidget);
    expect(find.bySemanticsLabel('筹码 1000'), findsOneWidget);
    expect(find.bySemanticsLabel('筹码 5000'), findsOneWidget);
    expect(find.bySemanticsLabel('筹码 10000'), findsNothing);
    expect(find.bySemanticsLabel('筹码 50000'), findsNothing);
    await tester.drag(
      find.byKey(const ValueKey('baccarat-chip-selector')),
      const Offset(-240, 0),
    );
    await tester.pump();
    expect(find.bySemanticsLabel('筹码 10000'), findsOneWidget);
    await tester.drag(
      find.byKey(const ValueKey('baccarat-chip-selector')),
      const Offset(240, 0),
    );
    await tester.pump();
    await tester.tap(find.text('闲').first);
    await tester.tap(find.text('庄').first);
    await tester.tap(find.text('闲').first);
    await tester.pump();
    final playerHundredChip = find.byKey(const ValueKey('zone-chip-1'));
    final bankerFiftyChip = find.byKey(const ValueKey('zone-chip-2'));
    expect(playerHundredChip, findsOneWidget);
    expect(bankerFiftyChip, findsOneWidget);
    expect(
      (tester.widget<Image>(playerHundredChip).image as AssetImage).assetName,
      'assets/images/coins/100chip.png',
    );
    expect(
      (tester.widget<Image>(bankerFiftyChip).image as AssetImage).assetName,
      'assets/images/coins/50chip.png',
    );
    expect(find.byKey(const ValueKey('bet-chip-flight-0')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('zone-amount-1'))).data,
      '100',
    );
    expect(placedOptions, ['player', 'banker', 'player']);

    await tester.tap(find.bySemanticsLabel('筹码 1000'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(selectedChip, 1000);

    rebuildPanel(() {
      longhu = true;
      pendingBets.clear();
    });
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('bet-zone-dragon')));
    await tester.pump();
    expect(tester.takeException(), isNull);
    final longhuChip = find.byKey(const ValueKey('zone-chip-6'));
    expect(longhuChip, findsOneWidget);
    expect(
      (tester.widget<Image>(longhuChip).image as AssetImage).assetName,
      'assets/images/coins/1000chip.png',
    );
    tester.view.physicalSize = const Size(844, 390);
    await tester.pump();
    expect(longhuChip, findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('zone-amount-6'))).data,
      '1000',
    );
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    expect(placedOptions, ['player', 'banker', 'player', 'dragon']);

    await tester.drag(
      find.byKey(const ValueKey('baccarat-chip-selector')),
      const Offset(-240, 0),
    );
    for (var step = 0; step < 20; step++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.bySemanticsLabel('筹码 50000').evaluate().isNotEmpty) break;
    }
    expect(find.bySemanticsLabel('筹码 50000'), findsOneWidget);
  });

  testWidgets(
    'Baccarat board uses API labels and odds and keeps lucky variants selectable',
    (tester) async {
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const options = [
        BaccaratResultOption(
          id: 701,
          key: 'player',
          name: 'API Player',
          ratio: 1.25,
          position: 1,
        ),
        BaccaratResultOption(
          id: 702,
          key: 'playerPair',
          name: 'API Player Pair',
          ratio: 12.5,
          position: 2,
        ),
        BaccaratResultOption(
          id: 703,
          key: 'bankerPair',
          name: 'API Banker Pair',
          ratio: 13.5,
          position: 3,
        ),
        BaccaratResultOption(
          id: 704,
          key: 'tie',
          name: 'API Tie',
          ratio: 7.75,
          position: 4,
        ),
        BaccaratResultOption(
          id: 705,
          key: 'banker',
          name: 'API Banker',
          ratio: 0.9,
          position: 5,
        ),
        BaccaratResultOption(
          id: 706,
          key: 'big',
          name: 'API Big',
          ratio: 0.6,
          position: 6,
        ),
        BaccaratResultOption(
          id: 707,
          key: 'small',
          name: 'API Small',
          ratio: 1.4,
          position: 7,
        ),
        BaccaratResultOption(
          id: 708,
          key: 'lucky7Two',
          name: 'API Lucky Seven',
          ratio: 6.25,
          position: 8,
        ),
        BaccaratResultOption(
          id: 709,
          key: 'lucky7Three',
          name: 'API Lucky Seven',
          ratio: 14.5,
          position: 9,
        ),
        BaccaratResultOption(
          id: 710,
          key: 'lucky6Two',
          name: 'API Lucky Six',
          ratio: 17.5,
          position: 10,
        ),
        BaccaratResultOption(
          id: 711,
          key: 'lucky6Three',
          name: 'API Lucky Six',
          ratio: 19.5,
          position: 11,
        ),
      ];
      final placedIds = <int>[];
      final confirmedIds = <int>[];
      final pending = <int, num>{};

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => BaccaratBettingPanel(
                options: options,
                confirmedBets: const {},
                confirmedTotalAmount: 0,
                pendingBets: pending,
                poolTotals: const {},
                chipDenominations: const [50, 100],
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
                  placedIds.add(option.id);
                  setState(() {
                    pending.update(
                      option.id,
                      (amount) => amount + 50,
                      ifAbsent: () => 50,
                    );
                  });
                },
                onConfirmZone: (option) {
                  confirmedIds.add(option.id);
                  setState(() => pending.remove(option.id));
                },
                onCancelZone: (option) {
                  setState(() => pending.remove(option.id));
                },
                onCancel: () {},
                onHistory: () {},
                onCustomerService: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      for (final name in const [
        'API Player Pair',
        'API Player',
        'API Lucky Seven',
        'API Lucky Six',
        'API Big',
        'API Small',
        'API Tie',
        'API Banker Pair',
        'API Banker',
      ]) {
        expect(find.text(name), findsOneWidget);
      }
      for (final odds in const [
        '1:1.25',
        '1:12.5',
        '1:13.5',
        '1:7.75',
        '1:0.9',
        '1:0.6',
        '1:1.4',
        '1:6.25',
        '1:14.5',
        '1:17.5',
        '1:19.5',
      ]) {
        expect(find.text(odds), findsOneWidget);
      }

      const bettingKeys = [
        'playerPair',
        'player',
        'big',
        'small',
        'tie',
        'bankerPair',
        'banker',
      ];
      for (final key in bettingKeys) {
        await tester.tap(find.byKey(ValueKey('bet-zone-$key')));
        await tester.pump();
      }
      for (final odds in const ['1:6.25', '1:14.5', '1:17.5', '1:19.5']) {
        await tester.tap(find.text(odds));
        await tester.pump();
      }
      expect(placedIds, [
        702,
        701,
        706,
        707,
        704,
        703,
        705,
        708,
        709,
        710,
        711,
      ]);

      for (final id in const [708, 709, 710, 711]) {
        await tester.tap(find.byKey(ValueKey('zone-confirm-$id')));
        await tester.pump();
      }
      expect(confirmedIds, [708, 709, 710, 711]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('staged overlay and selected coin follow the recorded layout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Future<void> pumpPanel({
      required num confirmedTotal,
      required Map<int, num> pending,
      Map<String, BaccaratConfirmedBet> confirmedBets = const {},
      Map<String, bool> settlementMotion = const {},
      Map<String, num> settlementAmounts = const {},
      Set<String> settlementFinished = const {},
      int settlementAnimationId = 0,
    }) {
      return tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 390,
                height: 420,
                child: BaccaratBettingPanel(
                  options: const [
                    BaccaratResultOption(
                      id: 1,
                      key: 'player',
                      name: '闲',
                      ratio: 1,
                      position: 1,
                    ),
                    BaccaratResultOption(
                      id: 2,
                      key: 'banker',
                      name: '庄',
                      ratio: 0.95,
                      position: 2,
                    ),
                    BaccaratResultOption(
                      id: 3,
                      key: 'tie',
                      name: '和',
                      ratio: 8,
                      position: 3,
                    ),
                    BaccaratResultOption(
                      id: 4,
                      key: 'playerPair',
                      name: '闲对',
                      ratio: 11,
                      position: 4,
                    ),
                    BaccaratResultOption(
                      id: 5,
                      key: 'bankerPair',
                      name: '庄对',
                      ratio: 11,
                      position: 5,
                    ),
                  ],
                  confirmedBets: confirmedBets,
                  confirmedTotalAmount: confirmedTotal,
                  pendingBets: pending,
                  poolTotals: const {},
                  chipDenominations: const [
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
                  ],
                  selectedChip: 100,
                  balance: 1000,
                  minBet: 100,
                  maxBet: 50000,
                  bettingOpen: true,
                  secondsRemaining: 20,
                  submitting: false,
                  canceling: false,
                  onSelectChip: (_) {},
                  onPlaceBet: (_) => false,
                  onConfirmZone: (_) {},
                  onCancelZone: (_) {},
                  onCancel: () {},
                  onHistory: () {},
                  onCustomerService: () {},
                  settlementMotion: settlementMotion,
                  settlementAmounts: settlementAmounts,
                  settlementFinished: settlementFinished,
                  settlementAnimationId: settlementAnimationId,
                ),
              ),
            ),
          ),
        ),
      );
    }

    await pumpPanel(confirmedTotal: 0, pending: const {1: 200});
    await tester.pump();

    expect(find.text('投注:0', findRichText: true), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('zone-amount-1'))).data,
      '200',
    );
    final chip = tester.widget<Image>(
      find.byKey(const ValueKey('zone-chip-1')),
    );
    expect(chip.width, greaterThan(22));
    final amountTop = tester.getTopLeft(
      find.byKey(const ValueKey('zone-amount-1')),
    );
    final chipTop = tester.getTopLeft(
      find.byKey(const ValueKey('zone-chip-1')),
    );
    final confirmTop = tester.getTopLeft(
      find.byKey(const ValueKey('zone-confirm-1')),
    );
    expect(amountTop.dy, lessThan(chipTop.dy));
    expect(amountTop.dx, greaterThan(chipTop.dx));
    expect(confirmTop.dy, greaterThan(chipTop.dy));
    expect(find.byKey(const ValueKey('zone-cancel-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('zone-confirm-2')), findsNothing);

    final selected = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('selected-chip-100')),
    );
    final decoration = selected.decoration as BoxDecoration;
    expect(decoration.shape, BoxShape.circle);
    final selectedChipImage = tester.getSize(
      find.byKey(const ValueKey('chip-image-100')),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('selected-chip-100'))).width -
          selectedChipImage.width,
      closeTo(selectedChipImage.width * 2 / 15, 0.1),
    );
    expect(
      decoration.boxShadow!.single.color,
      const Color.fromRGBO(255, 230, 0, 0.48),
    );
    final ring = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byKey(const ValueKey('chip-spin-100')),
        matching: find.byType(DecoratedBox),
      ),
    );
    final gradient =
        (ring.decoration as BoxDecoration).gradient! as SweepGradient;
    expect(gradient.colors.first, const Color(0xFFFFE94D));
    expect(gradient.colors[1], const Color(0xFFFF9F1A));
    expect(
      tester
          .widget<Transform>(find.byKey(const ValueKey('chip-scale-100')))
          .transform
          .getMaxScaleOnAxis(),
      closeTo(1.05, 0.02),
    );

    await pumpPanel(
      confirmedTotal: 200,
      pending: const {1: 50},
      confirmedBets: const {
        'player': BaccaratConfirmedBet(resultId: 1, amount: 200, image: ''),
      },
    );
    await tester.pump();
    expect(find.text('投注:200', findRichText: true), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('zone-amount-1'))).data,
      '250',
    );

    await pumpPanel(
      confirmedTotal: 200,
      pending: const {},
      confirmedBets: const {
        'player': BaccaratConfirmedBet(resultId: 1, amount: 200, image: ''),
      },
      settlementMotion: const {'player': false},
      settlementAmounts: const {'player': 250},
      settlementAnimationId: 1,
    );
    await tester.pump();
    final losingChip = find.byKey(const ValueKey('settlement-chip-image-1'));
    final losingSecondChip = find.byKey(
      const ValueKey('settlement-chip-image-1-1'),
    );
    final losingStart = tester.getTopLeft(losingChip);
    final losingSecondStart = tester.getTopLeft(losingSecondChip);
    await tester.pump(const Duration(milliseconds: 49));
    expect(tester.getTopLeft(losingChip).dy, closeTo(losingStart.dy, 0.001));
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 1750));
    expect(tester.getTopLeft(losingChip).dy, lessThan(losingStart.dy));
    expect(
      tester.getTopLeft(losingSecondChip).dy - losingSecondStart.dy,
      closeTo(tester.getTopLeft(losingChip).dy - losingStart.dy, 0.1),
    );
    final losingOpacity = tester.widget<Opacity>(
      find.ancestor(of: losingChip, matching: find.byType(Opacity)).first,
    );
    expect(losingOpacity.opacity, closeTo(0.5, 0.02));

    await pumpPanel(
      confirmedTotal: 200,
      pending: const {},
      confirmedBets: const {
        'player': BaccaratConfirmedBet(resultId: 1, amount: 200, image: ''),
      },
      settlementMotion: const {'player': true},
      settlementAmounts: const {'player': 250},
      settlementAnimationId: 2,
    );
    await tester.pump();
    final winningChip = find.byKey(const ValueKey('settlement-chip-image-1'));
    final winningStart = tester.getTopLeft(winningChip);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 1750));
    expect(tester.getTopLeft(winningChip).dy, greaterThan(winningStart.dy));

    await pumpPanel(
      confirmedTotal: 200,
      pending: const {},
      confirmedBets: const {
        'player': BaccaratConfirmedBet(resultId: 1, amount: 200, image: ''),
      },
      settlementAmounts: const {'player': 250},
      settlementFinished: const {'player'},
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('settlement-chip-image-1')), findsNothing);
    expect(find.byKey(const ValueKey('zone-chip-1')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('zone-amount-1'))).data,
      '250',
    );

    await pumpPanel(confirmedTotal: 0, pending: const {1: 100000});
    await tester.pump();
    expect(
      (tester.widget<Image>(find.byKey(const ValueKey('zone-chip-1'))).image
              as AssetImage)
          .assetName,
      'assets/images/coins/100000chip.png',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('chip selection scales over 200ms and spins one gold ring', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var selected = 100;
    late StateSetter rebuild;

    double scaleOf(int value) {
      return tester
          .widget<Transform>(find.byKey(ValueKey('chip-scale-$value')))
          .transform
          .getMaxScaleOnAxis();
    }

    Future<void> show() {
      return tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  rebuild = setState;
                  return SizedBox(
                    width: 390,
                    height: 420,
                    child: BaccaratBettingPanel(
                      options: const [
                        BaccaratResultOption(
                          id: 1,
                          key: 'player',
                          name: '闲',
                          ratio: 1,
                          position: 1,
                        ),
                        BaccaratResultOption(
                          id: 2,
                          key: 'banker',
                          name: '庄',
                          ratio: 0.95,
                          position: 2,
                        ),
                        BaccaratResultOption(
                          id: 3,
                          key: 'tie',
                          name: '和',
                          ratio: 8,
                          position: 3,
                        ),
                      ],
                      confirmedBets: const {},
                      confirmedTotalAmount: 0,
                      pendingBets: const {},
                      poolTotals: const {},
                      chipDenominations: const [50, 100, 500, 1000],
                      selectedChip: selected,
                      balance: 1000,
                      minBet: 100,
                      maxBet: 50000,
                      bettingOpen: true,
                      secondsRemaining: 20,
                      submitting: false,
                      canceling: false,
                      onSelectChip: (value) => setState(() => selected = value),
                      onPlaceBet: (_) => false,
                      onConfirmZone: (_) {},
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
        ),
      );
    }

    await show();
    await tester.pump();

    expect(find.byKey(const ValueKey('selected-chip-100')), findsOneWidget);
    expect(find.byKey(const ValueKey('selected-chip-500')), findsNothing);
    expect(scaleOf(100), closeTo(1.05, 0.02));
    expect(scaleOf(500), closeTo(1, 0.02));
    final spin = tester
        .widget<Transform>(find.byKey(const ValueKey('chip-spin-100')))
        .transform
        .storage;
    expect(spin[0], closeTo(1, 0.08));
    expect(spin[1], closeTo(0, 0.08));

    await tester.pump(const Duration(milliseconds: 800));
    final turned = tester
        .widget<Transform>(find.byKey(const ValueKey('chip-spin-100')))
        .transform
        .storage;
    expect(turned[0], closeTo(0, 0.12));
    expect(turned[1], closeTo(1, 0.12));

    rebuild(() => selected = 500);
    await tester.pump();
    expect(find.byKey(const ValueKey('selected-chip-500')), findsOneWidget);
    expect(find.byKey(const ValueKey('selected-chip-100')), findsNothing);
    expect(scaleOf(500), closeTo(1, 0.05));

    await tester.pump(const Duration(milliseconds: 100));
    expect(scaleOf(500), closeTo(1.025, 0.04));
    expect(scaleOf(100), greaterThan(1));

    await tester.pump(const Duration(milliseconds: 100));
    expect(scaleOf(500), closeTo(1.05, 0.03));
    expect(scaleOf(100), closeTo(1, 0.03));
    expect(find.byKey(const ValueKey('chip-spin-100')), findsNothing);
    expect(find.byKey(const ValueKey('chip-spin-500')), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('筹码 100'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(selected, 100);
    expect(find.byKey(const ValueKey('selected-chip-100')), findsOneWidget);
    expect(find.byKey(const ValueKey('selected-chip-500')), findsNothing);
    expect(scaleOf(100), closeTo(1.05, 0.04));

    await tester.tap(find.bySemanticsLabel('筹码 500'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tap(find.bySemanticsLabel('筹码 1000'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tap(find.bySemanticsLabel('筹码 50'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(selected, 50);
    expect(find.byKey(const ValueKey('selected-chip-50')), findsOneWidget);
    expect(find.byKey(const ValueKey('selected-chip-100')), findsNothing);
    expect(find.byKey(const ValueKey('selected-chip-500')), findsNothing);
    expect(find.byKey(const ValueKey('selected-chip-1000')), findsNothing);
    expect(scaleOf(50), closeTo(1.05, 0.05));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'coins stay selectable while waiting, after scrolling, and in both orientations',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const coins = [10, 50, 100, 500, 1000, 5000, 10000];
      const options = [
        BaccaratResultOption(
          id: 1,
          key: 'player',
          name: '闲',
          ratio: 1,
          position: 1,
        ),
        BaccaratResultOption(
          id: 2,
          key: 'banker',
          name: '庄',
          ratio: 0.95,
          position: 2,
        ),
        BaccaratResultOption(
          id: 3,
          key: 'tie',
          name: '和',
          ratio: 8,
          position: 3,
        ),
        BaccaratResultOption(
          id: 4,
          key: 'dragon',
          name: '龙',
          ratio: 1,
          position: 4,
        ),
        BaccaratResultOption(
          id: 5,
          key: 'tiger',
          name: '虎',
          ratio: 1,
          position: 5,
        ),
      ];

      Future<void> exercise({required Size size, required bool longhu}) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        var selected = 50;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: StatefulBuilder(
                  builder: (context, setState) {
                    return SizedBox(
                      width: size.width,
                      height: size.height,
                      child: BaccaratBettingPanel(
                        longhu: longhu,
                        options: options,
                        confirmedBets: const {},
                        confirmedTotalAmount: 0,
                        pendingBets: const {},
                        poolTotals: const {},
                        chipDenominations: coins,
                        selectedChip: selected,
                        balance: 2000,
                        minBet: 10,
                        maxBet: 50000,
                        bettingOpen: false,
                        secondsRemaining: 0,
                        submitting: false,
                        canceling: false,
                        onSelectChip: (value) =>
                            setState(() => selected = value),
                        onPlaceBet: (_) => false,
                        onConfirmZone: (_) {},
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
          ),
        );
        await tester.pump();
        await tester.pump();

        expect(find.byKey(const ValueKey('selected-chip-50')), findsOneWidget);
        final rowBounds = tester.getRect(
          find.byKey(const ValueKey('baccarat-chip-row')),
        );
        final selectorBounds = tester.getRect(
          find.byKey(const ValueKey('baccarat-chip-selector')),
        );
        final selectedBounds = tester.getRect(
          find.byKey(const ValueKey('selected-chip-50')),
        );
        final glowMargin =
            tester.getSize(find.byKey(const ValueKey('chip-image-50'))).width *
            2 /
            65;
        final selectedVisualBounds = selectedBounds.inflate(glowMargin);
        const geometryTolerance = 0.1;
        expect(
          selectedVisualBounds.left,
          greaterThanOrEqualTo(rowBounds.left - geometryTolerance),
        );
        expect(
          selectedVisualBounds.top,
          greaterThanOrEqualTo(rowBounds.top - geometryTolerance),
        );
        expect(
          selectedVisualBounds.right,
          lessThanOrEqualTo(rowBounds.right + geometryTolerance),
        );
        expect(
          selectedVisualBounds.bottom,
          lessThanOrEqualTo(rowBounds.bottom + geometryTolerance),
        );
        expect(
          selectedVisualBounds.left,
          greaterThanOrEqualTo(selectorBounds.left - geometryTolerance),
        );
        expect(
          selectedVisualBounds.top,
          greaterThanOrEqualTo(selectorBounds.top - geometryTolerance),
        );
        expect(
          selectedVisualBounds.right,
          lessThanOrEqualTo(selectorBounds.right + geometryTolerance),
        );
        expect(
          selectedVisualBounds.bottom,
          lessThanOrEqualTo(selectorBounds.bottom + geometryTolerance),
        );
        expect(
          selectedVisualBounds.overlaps(tester.getRect(find.text('取消'))),
          isFalse,
        );
        expect(
          selectedVisualBounds.overlaps(tester.getRect(find.text('续投'))),
          isFalse,
        );
        for (final coin in [50, 100, 500]) {
          await tester.tap(find.bySemanticsLabel('筹码 $coin'));
          await tester.pump();
          expect(selected, coin);
          expect(find.byKey(ValueKey('selected-chip-$coin')), findsOneWidget);
        }

        final strip = find.byKey(const ValueKey('baccarat-chip-selector'));
        await tester.drag(strip, const Offset(-2000, 0));
        await tester.pump();
        await tester.tap(find.bySemanticsLabel('筹码 10000'));
        await tester.pump();
        expect(selected, 10000);
        expect(
          find.byKey(const ValueKey('selected-chip-10000')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('selected-chip-500')), findsNothing);

        await tester.drag(strip, const Offset(2000, 0));
        await tester.pump();
        await tester.tap(find.bySemanticsLabel('筹码 10'));
        await tester.pump();
        expect(selected, 10);
        expect(find.byKey(const ValueKey('selected-chip-10')), findsOneWidget);
        expect(find.text('取消'), findsOneWidget);
        expect(find.text('续投'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }

      await exercise(size: const Size(390, 844), longhu: false);
      await exercise(size: const Size(844, 390), longhu: false);
      await exercise(size: const Size(390, 844), longhu: true);
      await exercise(size: const Size(844, 390), longhu: true);
      await exercise(size: const Size(320, 568), longhu: false);
      await exercise(size: const Size(430, 932), longhu: false);
      await exercise(size: const Size(768, 1024), longhu: false);
      await exercise(size: const Size(1024, 768), longhu: false);
      await exercise(size: const Size(1280, 800), longhu: false);
    },
  );

  testWidgets('desk switch places the selected coin as far left as it can go', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const coins = [1, 5, 10, 50, 100, 500, 1000, 5000, 10000, 50000];
    const options = [
      BaccaratResultOption(
        id: 1,
        key: 'player',
        name: '闲',
        ratio: 1,
        position: 1,
      ),
    ];

    ScrollPosition position() {
      return tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byKey(const ValueKey('baccarat-chip-selector')),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
    }

    double extent() {
      return tester
          .widget<ListView>(
            find.byKey(const ValueKey('baccarat-chip-selector')),
          )
          .itemExtent!;
    }

    void expectLeading(int coin) {
      final tray = tester.getRect(
        find.byKey(const ValueKey('baccarat-chip-selector')),
      );
      final center = tester.getCenter(find.bySemanticsLabel('筹码 $coin'));
      expect(center.dx, greaterThan(tray.left));
      expect(center.dx, lessThan(tray.left + extent()));
    }

    Future<void> exercise({required Size size, required bool longhu}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      var selected = 500;

      Future<void> show(int deskId) {
        return tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: size.width,
                height: size.height,
                child: StatefulBuilder(
                  builder: (context, setState) {
                    return BaccaratBettingPanel(
                      deskId: deskId,
                      longhu: longhu,
                      options: options,
                      confirmedBets: const {},
                      confirmedTotalAmount: 0,
                      pendingBets: const {},
                      poolTotals: const {},
                      chipDenominations: coins,
                      selectedChip: selected,
                      balance: 2000,
                      minBet: 10,
                      maxBet: 50000,
                      bettingOpen: false,
                      secondsRemaining: 0,
                      submitting: false,
                      canceling: false,
                      onSelectChip: (value) => setState(() => selected = value),
                      onPlaceBet: (_) => false,
                      onConfirmZone: (_) {},
                      onCancelZone: (_) {},
                      onCancel: () {},
                      onHistory: () {},
                      onCustomerService: () {},
                    );
                  },
                ),
              ),
            ),
          ),
        );
      }

      await show(1);
      await tester.pump();
      expect(position().pixels, closeTo(5 * extent(), 0.5));
      expectLeading(500);
      expect(selected, 500);
      expect(find.byKey(const ValueKey('selected-chip-500')), findsOneWidget);
      final coin1 = find.bySemanticsLabel('筹码 1');
      if (coin1.evaluate().isNotEmpty) {
        expect(
          tester.getCenter(coin1).dx,
          lessThan(
            tester
                .getRect(find.byKey(const ValueKey('baccarat-chip-selector')))
                .left,
          ),
        );
      }

      final beforeSelect = position().pixels;
      await tester.tap(find.bySemanticsLabel('筹码 1000'));
      await tester.pump();
      expect(selected, 1000);
      expect(find.byKey(const ValueKey('selected-chip-1000')), findsOneWidget);
      expect(find.byKey(const ValueKey('selected-chip-500')), findsNothing);
      expect(position().pixels, closeTo(beforeSelect, 0.5));

      await show(4);
      await tester.pump();
      expect(selected, 1000);
      expect(position().pixels, closeTo(position().maxScrollExtent, 0.5));
      expectLeading(1000);
      expect(find.byKey(const ValueKey('selected-chip-1000')), findsOneWidget);

      selected = 10000;
      await show(3);
      await tester.pump();
      expect(selected, 10000);
      expect(position().pixels, closeTo(position().maxScrollExtent, 0.5));
      expect(8 * extent(), greaterThan(position().maxScrollExtent));
      expectLeading(1000);
      expect(find.byKey(const ValueKey('selected-chip-10000')), findsOneWidget);
      expect(
        tester.getCenter(find.bySemanticsLabel('筹码 1000')).dx,
        lessThan(tester.getCenter(find.bySemanticsLabel('筹码 10000')).dx),
      );

      selected = 50000;
      await show(1);
      await tester.pump();
      expect(selected, 50000);
      expect(position().pixels, closeTo(position().maxScrollExtent, 0.5));
      expect(find.byKey(const ValueKey('selected-chip-50000')), findsOneWidget);
      expect(
        tester.getCenter(find.bySemanticsLabel('筹码 10000')).dx,
        lessThan(tester.getCenter(find.bySemanticsLabel('筹码 50000')).dx),
      );
      expect(find.bySemanticsLabel('筹码 1'), findsNothing);

      position().jumpTo(0);
      await tester.pump();
      expect(position().pixels, 0);
      await show(16);
      await tester.pump();
      expect(selected, 50000);
      expect(position().pixels, closeTo(position().maxScrollExtent, 0.5));
      expect(position().pixels, greaterThan(0));
      expect(find.byKey(const ValueKey('selected-chip-50000')), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    await exercise(size: const Size(390, 844), longhu: false);
    await exercise(size: const Size(844, 390), longhu: false);
    await exercise(size: const Size(390, 844), longhu: true);
    await exercise(size: const Size(844, 390), longhu: true);
  });

  testWidgets(
    'orientation keeps the scrolled coin without moving the selection',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const coins = [1, 5, 10, 50, 100, 500, 1000, 5000, 10000, 50000];
      var selected = 50;

      Future<void> show(Size size) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        return tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: size.width,
                height: size.height,
                child: StatefulBuilder(
                  builder: (context, setState) {
                    return BaccaratBettingPanel(
                      deskId: 1,
                      options: const [
                        BaccaratResultOption(
                          id: 1,
                          key: 'player',
                          name: '闲',
                          ratio: 1,
                          position: 1,
                        ),
                      ],
                      confirmedBets: const {},
                      confirmedTotalAmount: 0,
                      pendingBets: const {},
                      poolTotals: const {},
                      chipDenominations: coins,
                      selectedChip: selected,
                      balance: 2000,
                      minBet: 10,
                      maxBet: 50000,
                      bettingOpen: false,
                      secondsRemaining: 0,
                      submitting: false,
                      canceling: false,
                      onSelectChip: (value) => setState(() => selected = value),
                      onPlaceBet: (_) => false,
                      onConfirmZone: (_) {},
                      onCancelZone: (_) {},
                      onCancel: () {},
                      onHistory: () {},
                      onCustomerService: () {},
                    );
                  },
                ),
              ),
            ),
          ),
        );
      }

      double logical() {
        final pixels = tester
            .state<ScrollableState>(
              find.descendant(
                of: find.byKey(const ValueKey('baccarat-chip-selector')),
                matching: find.byType(Scrollable),
              ),
            )
            .position
            .pixels;
        final itemExtent = tester
            .widget<ListView>(
              find.byKey(const ValueKey('baccarat-chip-selector')),
            )
            .itemExtent!;
        return pixels / itemExtent;
      }

      await show(const Size(390, 844));
      await tester.pump();
      expect(logical(), closeTo(3, 0.02));
      final itemExtent = tester
          .widget<ListView>(
            find.byKey(const ValueKey('baccarat-chip-selector')),
          )
          .itemExtent!;
      tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byKey(const ValueKey('baccarat-chip-selector')),
              matching: find.byType(Scrollable),
            ),
          )
          .position
          .jumpTo(4 * itemExtent);
      await tester.pump();
      expect(logical(), closeTo(4, 0.02));
      expect(
        tester.getCenter(find.bySemanticsLabel('筹码 100')).dx,
        lessThan(tester.getCenter(find.bySemanticsLabel('筹码 500')).dx),
      );

      await show(const Size(844, 390));
      await tester.pump();
      expect(logical(), closeTo(4, 0.02));
      expect(selected, 50);
      expect(
        tester.getCenter(find.bySemanticsLabel('筹码 100')).dx,
        lessThan(tester.getCenter(find.bySemanticsLabel('筹码 500')).dx),
      );
      final tray = tester.getRect(
        find.byKey(const ValueKey('baccarat-chip-selector')),
      );
      expect(
        tester.getCenter(find.bySemanticsLabel('筹码 100')).dx,
        greaterThan(tray.left),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'lobby then another desk keeps the coin and aligns the tray to it',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const coins = [1, 5, 10, 50, 100, 500, 1000, 5000, 10000, 50000];
      final container = ProviderContainer();
      addTearDown(container.dispose);

      Future<void> show(int? deskId) {
        return tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: deskId == null
                  ? const Scaffold(body: Text('lobby'))
                  : _VisitedDesk(deskId: deskId, coins: coins),
            ),
          ),
        );
      }

      ScrollPosition tray() {
        return tester
            .state<ScrollableState>(
              find.descendant(
                of: find.byKey(const ValueKey('baccarat-chip-selector')),
                matching: find.byType(Scrollable),
              ),
            )
            .position;
      }

      double itemExtent() {
        return tester
            .widget<ListView>(
              find.byKey(const ValueKey('baccarat-chip-selector')),
            )
            .itemExtent!;
      }

      await show(1);
      await tester.pump();
      expect(container.read(selectedChipProvider), 50);
      expect(tray().pixels / itemExtent(), closeTo(3, 0.05));

      container.read(selectedChipProvider.notifier).select(500);
      await show(1);
      await tester.pump();
      tray().jumpTo(tray().maxScrollExtent);
      await tester.pump();
      expect(container.read(selectedChipProvider), 500);

      await show(null);
      await tester.pump();
      expect(find.byType(BaccaratBettingPanel), findsNothing);
      expect(container.read(selectedChipProvider), 500);

      await show(16);
      await tester.pump();
      expect(container.read(selectedChipProvider), 500);
      final extent = tester
          .widget<ListView>(
            find.byKey(const ValueKey('baccarat-chip-selector')),
          )
          .itemExtent!;
      expect(tray().pixels, closeTo(5 * extent, 0.5));
      expect(tray().pixels, lessThan(tray().maxScrollExtent));
      expect(find.byKey(const ValueKey('selected-chip-500')), findsOneWidget);
      expect(
        tester.getCenter(find.bySemanticsLabel('筹码 500')).dx,
        lessThan(tester.getCenter(find.bySemanticsLabel('筹码 1000')).dx),
      );

      container.read(selectedChipProvider.notifier).select(50000);
      await show(6);
      await tester.pump();
      expect(container.read(selectedChipProvider), 50000);
      expect(tray().pixels, closeTo(tray().maxScrollExtent, 0.5));
      expect(find.byKey(const ValueKey('selected-chip-50000')), findsOneWidget);
      expect(find.bySemanticsLabel('筹码 1'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('video panel presents an explicit empty-source state', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: BaccaratVideoPanel(
              deskName: '百家乐 A1',
              status: 'active',
              remainingSeconds: 0,
              cameraLabel: '',
              cameraCount: 0,
              onBack: _noop,
              onSwitchTable: _noop,
              onSwitchCamera: _noop,
              soundEnabled: true,
              onSoundChanged: _noopBool,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();

    expect(find.text('此桌暂时没有可播放的 HLS 视频源'), findsNothing);
    expect(find.text('直播暂不可用'), findsOneWidget);
    expect(find.text('限红[滑动]'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('video header shows round, ticker, and actionable controls', (
    tester,
  ) async {
    var soundEnabled = true;
    var backCount = 0;
    var tableSwitchCount = 0;
    var cameraSwitchCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BaccaratVideoPanel(
            deskName: '百家乐 A1',
            roundLabel: '第 7 局',
            status: 'betting',
            remainingSeconds: 9,
            ticker: '实时公告',
            cameraLabel: '1/2',
            cameraCount: 2,
            onBack: () => backCount++,
            onSwitchTable: () => tableSwitchCount++,
            onSwitchCamera: () => cameraSwitchCount++,
            soundEnabled: soundEnabled,
            onSoundChanged: (enabled) => soundEnabled = enabled,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('第 7 局'), findsOneWidget);
    expect(find.text('实时公告'), findsOneWidget);
    expect(find.text('9'), findsOneWidget);
    expect(find.text('停止'), findsNothing);
    expect(find.byKey(const ValueKey('video-countdown')), findsOneWidget);
    expect(tester.widget<Text>(find.text('9')).style?.color, Colors.white);
    expect(find.text('限红[滑动]'), findsOneWidget);
    await tester.tap(find.byTooltip('声音'));
    await tester.tap(find.byTooltip('1/2'));
    await tester.tap(find.byTooltip('切换台桌'));
    await tester.tap(find.byTooltip('返回'));

    expect(soundEnabled, isFalse);
    expect(cameraSwitchCount, 1);
    expect(tableSwitchCount, 1);
    expect(backCount, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('video header marquee widens responsively across widths', (
    tester,
  ) async {
    Future<double> pumpAtWidth(double width) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: width,
              height: 400,
              child: BaccaratVideoPanel(
                deskName: '极速百家乐旗舰1台',
                roundLabel: '430166771靴-27局',
                status: 'betting',
                remainingSeconds: 9,
                ticker: '实时公告滚动测试内容',
                cameraLabel: '1/2',
                cameraCount: 2,
                onBack: () {},
                onSwitchTable: () {},
                onSwitchCamera: () {},
                soundEnabled: true,
                onSoundChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      return tester
          .getSize(find.byKey(const ValueKey('video-announcement-viewport')))
          .width;
    }

    final compactMarqueeWidth = await pumpAtWidth(390);
    final wideMarqueeWidth = await pumpAtWidth(800);

    expect(compactMarqueeWidth, greaterThan(390 * 0.52));
    expect(wideMarqueeWidth, greaterThan(800 * 0.58));
    expect(wideMarqueeWidth, greaterThan(compactMarqueeWidth * 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('camera options appear only after the swap button', (
    tester,
  ) async {
    var menuOpen = false;
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return BaccaratVideoPanel(
                deskName: '百家乐1台',
                status: 'active',
                remainingSeconds: 0,
                cameraLabel: '切换画面',
                cameraCount: 2,
                cameraMenuOpen: menuOpen,
                cameraOptions: const ['全景1', '全景2', '全台', '全屏'],
                onSelectCameraOption: (label) => selected = label,
                onBack: _noop,
                onSwitchTable: _noop,
                onSwitchCamera: () => setState(() => menuOpen = !menuOpen),
                soundEnabled: false,
                onSoundChanged: _noopBool,
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('全景1'), findsNothing);
    expect(find.text('牌面'), findsNothing);
    await tester.tap(find.byTooltip('切换画面'));
    await tester.pump();

    expect(find.text('全景1'), findsOneWidget);
    expect(find.text('全景2'), findsOneWidget);
    expect(find.text('全台'), findsOneWidget);
    expect(find.text('全屏'), findsOneWidget);
    expect(find.text('牌面'), findsNothing);
    await tester.tap(find.text('全屏'));
    await tester.pump();
    expect(selected, '全屏');
    await tester.tap(find.text('全景1'));
    expect(selected, '全景1');
    expect(tester.takeException(), isNull);
  });

  testWidgets('closed round shows status text and hides the countdown', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: BaccaratVideoPanel(
            deskName: '百家乐1台',
            status: 'dealing',
            remainingSeconds: 12,
            countdownSeconds: 35,
            cameraLabel: '1/2',
            cameraCount: 2,
            onBack: _noop,
            onSwitchTable: _noop,
            onSwitchCamera: _noop,
            soundEnabled: false,
            onSoundChanged: _noopBool,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('全景1'), findsNothing);
    expect(find.text('停止'), findsOneWidget);
    expect(find.text('12'), findsNothing);
    expect(find.byKey(const ValueKey('video-countdown')), findsNothing);
    expect(find.byKey(const ValueKey('video-status')), findsOneWidget);
    expect(tester.widget<Text>(find.text('停止')).style?.color, Colors.white);
    expect(tester.takeException(), isNull);
  });

  testWidgets('roadmap columns extend and scroll without shrinking cells', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var results = List.generate(
      31,
      (index) => LobbyRoundResult(
        deskId: 4,
        roundId: index + 1,
        key: index.isEven ? 'banker' : 'player',
      ),
    );
    late StateSetter updateResults;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              updateResults = setState;
              return BaccaratRoadmapPanel(results: results);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final bigRoadFinder = find.byKey(const ValueKey('road-grid-big'));
    expect(
      find.descendant(of: bigRoadFinder, matching: find.byType(Scrollable)),
      findsNothing,
    );

    final initialPainter = tester.widget<CustomPaint>(
      find.descendant(of: bigRoadFinder, matching: find.byType(CustomPaint)),
    );
    final initialGrid = (initialPainter.painter! as RoadmapGridPainter).grid;
    final initialCellWidth =
        (initialPainter.painter! as RoadmapGridPainter).cellWidth;
    final initialBoardSize = tester.getSize(bigRoadFinder);
    expect(initialGrid.columnCount, bigRoadColumns);
    expect(find.byType(RoadmapGridView), findsNWidgets(6));
    expect(find.text('最后10秒'), findsNothing);
    expect(find.text('庄问路'), findsOneWidget);
    expect(find.byKey(const ValueKey('ask-ring-庄问路')), findsOneWidget);
    expect(find.byKey(const ValueKey('ask-dot-庄问路')), findsOneWidget);
    expect(find.byKey(const ValueKey('ask-slash-庄问路')), findsOneWidget);
    expect(find.byKey(const ValueKey('ask-ring-闲问路')), findsOneWidget);

    updateResults(() {
      results = [
        ...results,
        const LobbyRoundResult(deskId: 4, roundId: 32, key: 'player'),
      ];
    });
    await tester.pumpAndSettle();

    final updatedPainter = tester.widget<CustomPaint>(
      find.descendant(of: bigRoadFinder, matching: find.byType(CustomPaint)),
    );
    final updatedGrid = (updatedPainter.painter! as RoadmapGridPainter).grid;
    expect(find.text('珠盘路'), findsNothing);
    expect(find.text('大眼仔'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('roadmap-page')));
    await tester.pump();
    expect(find.text('珠盘路'), findsOneWidget);
    expect(find.text('大路'), findsOneWidget);
    expect(find.text('大眼仔'), findsNothing);
    _expectRoadTitleStyle(tester, '珠盘路');
    _expectRoadTitleStyle(tester, '大路');
    final titledMarkerGrid = tester.widget<RoadmapGridView>(
      find.byKey(const ValueKey('road-grid-marker')),
    );
    final titledBigGrid = tester.widget<RoadmapGridView>(
      find.byKey(const ValueKey('road-grid-big')),
    );
    expect(titledMarkerGrid.visibleRows, 6);
    expect(titledMarkerGrid.visibleColumns, 6);
    expect(titledBigGrid.visibleRows, 6);
    expect(titledBigGrid.visibleColumns, detailBigResultColumns);
    await tester.tap(find.byKey(const ValueKey('roadmap-page')));
    await tester.pump();
    expect(find.text('大眼仔'), findsWidgets);
    expect(find.text('曱甴路'), findsWidgets);
    final derivedPainter =
        tester
                .widget<CustomPaint>(
                  find.descendant(
                    of: find.byKey(const ValueKey('road-grid-bigEye')),
                    matching: find.byType(CustomPaint),
                  ),
                )
                .painter!
            as RoadmapGridPainter;
    expect(derivedPainter.subcellGrid, isTrue);
    expect(derivedPainter.visualRows, 3);
    expect(derivedPainter.ovalMarkers, isTrue);
    final derivedGrid = tester.widget<RoadmapGridView>(
      find.byKey(const ValueKey('road-grid-bigEye')),
    );
    expect(derivedGrid.visibleColumns, detailDerivedColumns);
    expect(derivedGrid.reservedTrailingColumns, 0);
    expect(derivedGrid.subcellGrid, isTrue);
    expect(find.text('小眼仔'), findsWidgets);
    expect(find.text('三星路'), findsWidgets);
    for (final title in const ['大眼仔', '曱甴路', '小眼仔', '三星路']) {
      _expectPage2RoadTitleStyle(tester, title);
    }
    final bigEyeRect = tester.getRect(
      find.byKey(const ValueKey('road-grid-bigEye')),
    );
    final cockroachRect = tester.getRect(
      find.byKey(const ValueKey('road-grid-cockroach')),
    );
    final smallRect = tester.getRect(
      find.byKey(const ValueKey('road-grid-small')),
    );
    final secondBigRect = tester.getRect(
      find.byKey(const ValueKey('road-grid-secondBig')),
    );
    expect(
      cockroachRect.left - bigEyeRect.right,
      closeTo(detailDerivedBoardGap, 0.6),
    );
    expect(
      smallRect.top - bigEyeRect.bottom,
      closeTo(detailDerivedBoardGap, 0.6),
    );
    expect(smallRect.width, closeTo(bigEyeRect.width, 0.8));
    expect(cockroachRect.width, closeTo(bigEyeRect.width, 0.8));
    expect(secondBigRect.width, closeTo(bigEyeRect.width, 0.8));
    expect(secondBigRect.left, closeTo(cockroachRect.left, 0.6));
    final cockroachGrid = tester.widget<RoadmapGridView>(
      find.byKey(const ValueKey('road-grid-cockroach')),
    );
    final smallGrid = tester.widget<RoadmapGridView>(
      find.byKey(const ValueKey('road-grid-small')),
    );
    final secondBigGrid = tester.widget<RoadmapGridView>(
      find.byKey(const ValueKey('road-grid-secondBig')),
    );
    expect(cockroachGrid.reservedTrailingColumns, 1);
    expect(cockroachGrid.visibleColumns, detailDerivedColumns);
    expect(smallGrid.reservedTrailingColumns, 0);
    expect(smallGrid.visibleColumns, detailDerivedColumns);
    expect(smallGrid.subcellGrid, isTrue);
    expect(secondBigGrid.reservedTrailingColumns, 1);
    expect(secondBigGrid.visibleColumns, detailDerivedColumns * 2);
    expect(find.text('珠盘路'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('roadmap-page')));
    await tester.pump();
    expect(find.text('珠盘路'), findsNothing);
    expect(find.byKey(const ValueKey('big-road')), findsOneWidget);

    expect(updatedGrid.columnCount, bigRoadColumns);
    expect(
      updatedGrid.markers.length,
      lessThanOrEqualTo(initialGrid.markers.length + 1),
    );
    expect(
      (updatedPainter.painter! as RoadmapGridPainter).cellWidth,
      initialCellWidth,
    );
    expect(tester.getSize(bigRoadFinder), initialBoardSize);
    expect(find.text('最后10秒'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

void _expectRoadTitleStyle(WidgetTester tester, String title) {
  final style = tester.widget<Text>(find.text(title)).style!;
  expect(style.color, const Color(0x4D9A9A9A));
  expect(style.fontWeight, FontWeight.w500);
  expect(style.letterSpacing, closeTo(style.fontSize! * 0.42, 0.01));
}

void _expectPage2RoadTitleStyle(WidgetTester tester, String title) {
  final style = tester.widget<Text>(find.text(title)).style!;
  expect(style.color, const Color(0xFF7D7D7D));
  expect(style.fontWeight, FontWeight.w400);
}

void _noop() {}

void _noopBool(bool _) {}

/// Same provider wiring as the desk page: default only when unset, and the
/// choice stays in the root scope when this widget is removed.
class _VisitedDesk extends ConsumerStatefulWidget {
  const _VisitedDesk({required this.deskId, required this.coins});

  final int deskId;
  final List<int> coins;

  @override
  ConsumerState<_VisitedDesk> createState() => _VisitedDeskState();
}

class _VisitedDeskState extends ConsumerState<_VisitedDesk> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(selectedChipProvider.notifier).useDefaultIfUnset(widget.coins);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BaccaratBettingPanel(
        deskId: widget.deskId,
        options: const [
          BaccaratResultOption(
            id: 1,
            key: 'player',
            name: '闲',
            ratio: 1,
            position: 1,
          ),
        ],
        confirmedBets: const {},
        confirmedTotalAmount: 0,
        pendingBets: const {},
        poolTotals: const {},
        chipDenominations: widget.coins,
        selectedChip: ref.watch(selectedChipProvider),
        balance: 2000,
        minBet: 10,
        maxBet: 50000,
        bettingOpen: false,
        secondsRemaining: 0,
        submitting: false,
        canceling: false,
        onSelectChip: (chip) =>
            ref.read(selectedChipProvider.notifier).select(chip),
        onPlaceBet: (_) => false,
        onConfirmZone: (_) {},
        onCancelZone: (_) {},
        onCancel: () {},
        onHistory: () {},
        onCustomerService: () {},
      ),
    );
  }
}
