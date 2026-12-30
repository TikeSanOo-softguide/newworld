import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/baccarat_detail_models.dart';
import 'package:newsworld/features/game_detail/detail_portrait_layout.dart';
import 'package:newsworld/features/game_detail/longhu_board_spec.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_betting_panel.dart';

List<BaccaratResultOption> _buildLonghuOptions({
  String oddPrefix = 'Single',
  String evenPrefix = 'Double',
  num tieRatio = 40,
}) => [
  const BaccaratResultOption(
    id: 1,
    key: 'dragon',
    name: '龙',
    ratio: 0.97,
    position: 1,
  ),
  BaccaratResultOption(
    id: 2,
    key: 'tie',
    name: '和',
    ratio: tieRatio,
    position: 2,
  ),
  const BaccaratResultOption(
    id: 3,
    key: 'tiger',
    name: '虎',
    ratio: 0.97,
    position: 3,
  ),
  BaccaratResultOption(
    id: 4,
    key: 'dragon$oddPrefix',
    name: '龙单',
    ratio: 0.75,
    position: 4,
  ),
  BaccaratResultOption(
    id: 5,
    key: 'dragon$evenPrefix',
    name: '龙双',
    ratio: 1.05,
    position: 5,
  ),
  const BaccaratResultOption(
    id: 6,
    key: 'dragonRed',
    name: '龙红',
    ratio: 0.9,
    position: 6,
  ),
  const BaccaratResultOption(
    id: 7,
    key: 'dragonBlack',
    name: '龙黑',
    ratio: 0.9,
    position: 7,
  ),
  const BaccaratResultOption(
    id: 8,
    key: 'tigerBlack',
    name: '虎黑',
    ratio: 0.9,
    position: 8,
  ),
  const BaccaratResultOption(
    id: 9,
    key: 'tigerRed',
    name: '虎红',
    ratio: 0.9,
    position: 9,
  ),
  BaccaratResultOption(
    id: 10,
    key: 'tiger$evenPrefix',
    name: '虎双',
    ratio: 1.05,
    position: 10,
  ),
  BaccaratResultOption(
    id: 11,
    key: 'tiger$oddPrefix',
    name: '虎单',
    ratio: 0.75,
    position: 11,
  ),
];

Widget _wrapPanel({
  required List<BaccaratResultOption> options,
  int? roundNo = 15,
  bool bettingOpen = true,
  Map<int, num> pendingBets = const {},
  Map<String, BaccaratConfirmedBet> confirmedBets = const {},
  Set<String> resultWinners = const {},
  ValueChanged<BaccaratResultOption>? onPlaceBet,
  ValueChanged<BaccaratResultOption>? onConfirmZone,
  double width = 390,
  double height = 340,
}) {
  return MaterialApp(
    home: Scaffold(
      body: SizedBox(
        width: width,
        height: height,
        child: BaccaratBettingPanel(
          longhu: true,
          roundNo: roundNo,
          options: options,
          confirmedBets: confirmedBets,
          confirmedTotalAmount: 0,
          pendingBets: pendingBets,
          poolTotals: const {},
          chipDenominations: const [10, 50, 100, 500],
          selectedChip: 50,
          balance: 2000,
          minBet: 10,
          maxBet: 10000,
          bettingOpen: bettingOpen,
          secondsRemaining: 15,
          submitting: false,
          canceling: false,
          onSelectChip: (_) {},
          onPlaceBet: onPlaceBet ?? (_) {},
          onConfirmZone: onConfirmZone ?? (_) {},
          onCancelZone: (_) {},
          onCancel: () {},
          onHistory: () {},
          onCustomerService: () {},
          resultWinners: resultWinners,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('renders 8 top-row side bets and 3 bottom-row main zones in order', (
    tester,
  ) async {
    await tester.pumpWidget(_wrapPanel(options: _buildLonghuOptions()));

    const topLabels = ['龙单', '龙双', '龙红', '龙黑', '虎黑', '虎红', '虎双', '虎单'];
    final topCenters = [
      for (final label in topLabels) tester.getCenter(find.text(label)),
    ];
    for (var i = 1; i < topCenters.length; i++) {
      expect(topCenters[i].dx, greaterThan(topCenters[i - 1].dx));
    }

    const bottomLabels = ['龙', '和', '虎'];
    final bottomCenters = [
      for (final label in bottomLabels) tester.getCenter(find.text(label).first),
    ];
    expect(bottomCenters[1].dx, greaterThan(bottomCenters[0].dx));
    expect(bottomCenters[2].dx, greaterThan(bottomCenters[1].dx));
    expect(bottomCenters[0].dy, greaterThan(topCenters[0].dy));
    expect(find.text('1:40'), findsWidgets);
    expect(find.text('1:0.97'), findsWidgets);
  });

  testWidgets('resolves backend key aliases and supports side-bet selection & confirm', (
    tester,
  ) async {
    final options = _buildLonghuOptions(oddPrefix: 'Odd', evenPrefix: 'Even');
    BaccaratResultOption? tapped;
    BaccaratResultOption? confirmed;

    await tester.pumpWidget(
      _wrapPanel(
        options: options,
        onPlaceBet: (option) => tapped = option,
        onConfirmZone: (option) => confirmed = option,
      ),
    );

    await tester.tap(find.byKey(const ValueKey('bet-zone-dragonOdd')));
    await tester.pump();
    expect(tapped?.id, 4);
    expect(tapped?.key, 'dragonOdd');

    await tester.pumpWidget(
      _wrapPanel(
        options: options,
        pendingBets: const {4: 50},
        onConfirmZone: (option) => confirmed = option,
      ),
    );
    await tester.tap(find.byKey(const ValueKey('zone-confirm-4')));
    await tester.pump();
    expect(confirmed?.id, 4);
  });

  testWidgets('disables odd/even side bets when roundNo > 30 while keeping red/black active', (
    tester,
  ) async {
    final options = _buildLonghuOptions();
    final tappedKeys = <String>[];

    await tester.pumpWidget(
      _wrapPanel(
        options: options,
        roundNo: 35,
        onPlaceBet: (option) => tappedKeys.add(option.key),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('bet-zone-dragonSingle')));
    await tester.tap(find.byKey(const ValueKey('bet-zone-tigerDouble')));
    await tester.tap(find.byKey(const ValueKey('bet-zone-dragonRed')));
    await tester.tap(find.byKey(const ValueKey('bet-zone-tigerBlack')));
    await tester.pump();

    expect(tappedKeys, ['dragonRed', 'tigerBlack']);
  });

  test('normalizes winner aliases for settlement and winning animations', () {
    expect(longhuKeyWins('dragonSingle', {'dragonOdd', 'dragon'}), isTrue);
    expect(longhuKeyWins('dragonOdd', {'dragonSingle', 'dragon'}), isTrue);
    expect(longhuKeyWins('tigerDouble', {'tiger_even', 'tiger'}), isTrue);
    expect(longhuKeyWins('dragonRed', {'dragon_red', 'dragon'}), isTrue);
    expect(longhuKeyWins('tigerBlack', {'dragonRed', 'dragon'}), isFalse);
    expect(resultZoneWins('dragonSingle', {'dragonOdd'}), isTrue);
  });

  testWidgets('maintains 50/50 row split, equal zones, and proportional bounds on phone and tablet', (
    tester,
  ) async {
    for (final size in const [Size(390, 340), Size(768, 420)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        _wrapPanel(
          options: _buildLonghuOptions(),
          roundNo: 35,
          bettingOpen: false,
          width: size.width,
          height: size.height,
        ),
      );
      await tester.pump();

      final boardRect = tester.getRect(
        find.byKey(const ValueKey('baccarat-betting-board')),
      );
      const topKeys = [
        'dragonSingle',
        'dragonDouble',
        'dragonRed',
        'dragonBlack',
        'tigerBlack',
        'tigerRed',
        'tigerDouble',
        'tigerSingle',
      ];
      final topRects = [
        for (final key in topKeys)
          tester.getRect(find.byKey(ValueKey('bet-zone-$key'))),
      ];
      for (var i = 0; i < topRects.length; i++) {
        final r = topRects[i];
        expect(r.width / boardRect.width, closeTo(0.104, 0.005));
        expect(r.height / boardRect.height, closeTo(0.35, 0.005));
        expect(r.top, closeTo(topRects.first.top, 0.5));
        expect(r.bottom, closeTo(topRects.first.bottom, 0.5));
        if (i > 0) {
          final gap = r.left - topRects[i - 1].right;
          expect(gap / boardRect.width, closeTo(0.020, 0.002));
        }
      }
      expect(
        (topRects.first.left - boardRect.left) / boardRect.width,
        closeTo(0.014, 0.002),
      );
      expect(
        (topRects.first.top - boardRect.top) / boardRect.height,
        closeTo(0.077, 0.005),
      );

      final dragonZone = tester.getRect(
        find.byKey(const ValueKey('bet-zone-dragon')),
      );
      final tieZone = tester.getRect(
        find.byKey(const ValueKey('bet-zone-tie')),
      );
      final tigerZone = tester.getRect(
        find.byKey(const ValueKey('bet-zone-tiger')),
      );
      expect(dragonZone.width, closeTo(tieZone.width, 1.0));
      expect(tieZone.width, closeTo(tigerZone.width, 1.0));
      expect(dragonZone.height / boardRect.height, closeTo(0.50, 0.02));

      final dragonLabel = tester.getRect(find.text('龙').first);
      final tieLabel = tester.getRect(find.text('和').first);
      final tigerLabel = tester.getRect(find.text('虎').first);
      expect(dragonLabel.center.dy, closeTo(tieLabel.center.dy, 1.0));
      expect(tieLabel.center.dy, closeTo(tigerLabel.center.dy, 1.0));
      expect(
        dragonLabel.height / dragonZone.height,
        inInclusiveRange(0.36, 0.44),
      );
      expect(dragonLabel.center.dx, closeTo(dragonZone.center.dx, 1.0));
      expect(tieLabel.center.dx, closeTo(tieZone.center.dx, 1.0));
      expect(tigerLabel.center.dx, closeTo(tigerZone.center.dx, 1.0));

      final dragonOdds = tester.getRect(find.text('1:0.97').first);
      final tieOdds = tester.getRect(find.text('1:40').first);
      expect(dragonOdds.center.dy, closeTo(tieOdds.center.dy, 1.0));
      expect(dragonOdds.top, greaterThan(dragonLabel.bottom));
      expect(
        dragonOdds.height / dragonZone.height,
        inInclusiveRange(0.10, 0.17),
      );
      expect(tester.takeException(), isNull);
    }
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('condenses 龙, 和, and 虎 horizontally with matched stroke weight and unclipped outline', (
    tester,
  ) async {
    await tester.pumpWidget(_wrapPanel(options: _buildLonghuOptions()));

    for (final entry in {'dragon': 0.78, 'tie': 0.78, 'tiger': 0.72}.entries) {
      final zoneFinder = find.byKey(ValueKey('bet-zone-${entry.key}'));
      final transform = tester.widget<Transform>(
        find.descendant(of: zoneFinder, matching: find.byType(Transform)).first,
      );
      expect(transform.transform.storage[0], closeTo(entry.value, 0.001));
      expect(transform.transform.storage[5], closeTo(1.0, 0.001));
    }

    final dragonZoneFinder = find.byKey(const ValueKey('bet-zone-dragon'));
    final tigerZoneFinder = find.byKey(const ValueKey('bet-zone-tiger'));
    final dragonStroke = tester
        .widgetList<Text>(
          find.descendant(of: dragonZoneFinder, matching: find.byType(Text)),
        )
        .first
        .style!
        .foreground!
        .strokeWidth;
    final tigerStroke = tester
        .widgetList<Text>(
          find.descendant(of: tigerZoneFinder, matching: find.byType(Text)),
        )
        .first
        .style!
        .foreground!
        .strokeWidth;
    expect(tigerStroke, lessThan(dragonStroke));

    final labelStacks = tester.widgetList<Stack>(
      find.descendant(of: dragonZoneFinder, matching: find.byType(Stack)),
    );
    expect(
      labelStacks.where((s) => s.clipBehavior == Clip.none).length,
      greaterThanOrEqualTo(2),
    );
  });

  testWidgets(
    'compact LONGHU boards stay overflow-free staged and unstaged',
    (tester) async {
      const widths = [320.0, 360.0, 390.0, 393.0];
      for (final width in widths) {
        final height = width == 320
            ? 568.0
            : width == 360
            ? 640.0
            : 844.0;
        final layout = detailPortraitLayout(
          width: width,
          availableHeight: height,
        );
        for (final staged in [false, true]) {
          await tester.binding.setSurfaceSize(Size(width, height));
          await tester.pumpWidget(
            _wrapPanel(
              options: _buildLonghuOptions(),
              width: width,
              height: layout.bettingHeight,
              pendingBets: staged ? const {1: 50} : const {},
            ),
          );
          await tester.pump();

          expect(tester.takeException(), isNull, reason: '$width staged=$staged');
          expect(find.text('龙'), findsWidgets);
          expect(find.text('1:0.97'), findsWidgets);
          if (staged) {
            expect(find.byKey(const ValueKey('zone-confirm-1')), findsOneWidget);
            expect(find.byKey(const ValueKey('zone-cancel-1')), findsOneWidget);
            expect(find.byKey(const ValueKey('zone-chip-1')), findsOneWidget);
          }
          final dragon = tester.getRect(
            find.byKey(const ValueKey('bet-zone-dragon')),
          );
          expect(dragon.width, greaterThan(40));
          expect(dragon.height, greaterThan(40));
        }
      }
      await tester.binding.setSurfaceSize(null);
    },
  );
}
