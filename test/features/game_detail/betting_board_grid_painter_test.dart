import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/baccarat_detail_models.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_betting_panel.dart';

const _paintSize = Size(360, 240);

const _baccaratOptions = [
  BaccaratResultOption(
    id: 1,
    key: 'player',
    name: '闲',
    ratio: 1,
    position: 1,
  ),
];

const _longhuOptions = [
  BaccaratResultOption(
    id: 1,
    key: 'dragon',
    name: '龙',
    ratio: 0.97,
    position: 1,
  ),
  BaccaratResultOption(id: 2, key: 'tie', name: '和', ratio: 40, position: 2),
  BaccaratResultOption(
    id: 3,
    key: 'tiger',
    name: '虎',
    ratio: 0.97,
    position: 3,
  ),
];

void main() {
  testWidgets('Baccarat board painter keeps the frozen groove output', (
    tester,
  ) async {
    final painter = await _boardPainter(tester, longhu: false);
    await _expectPainterGolden(
      painter,
      'goldens/baccarat_board_grid_painter.png',
    );
  });

  testWidgets('LONGHU board painter keeps the frozen groove output', (
    tester,
  ) async {
    final painter = await _boardPainter(tester, longhu: true);
    await _expectPainterGolden(
      painter,
      'goldens/longhu_board_grid_painter.png',
    );
  });

  testWidgets('unchanged longhu input does not request a repaint', (
    tester,
  ) async {
    final first = await _boardPainter(tester, longhu: false);
    final second = await _boardPainter(tester, longhu: false);
    expect(second.shouldRepaint(first), isFalse);

    final firstLonghu = await _boardPainter(tester, longhu: true);
    final secondLonghu = await _boardPainter(tester, longhu: true);
    expect(secondLonghu.shouldRepaint(firstLonghu), isFalse);
  });

  testWidgets('changed longhu input requests a repaint', (tester) async {
    final baccarat = await _boardPainter(tester, longhu: false);
    final longhu = await _boardPainter(tester, longhu: true);
    expect(longhu.shouldRepaint(baccarat), isTrue);
    expect(baccarat.shouldRepaint(longhu), isTrue);
  });
}

Future<CustomPainter> _boardPainter(
  WidgetTester tester, {
  required bool longhu,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 390,
          height: 420,
          child: BaccaratBettingPanel(
            longhu: longhu,
            options: longhu ? _longhuOptions : _baccaratOptions,
            confirmedBets: const {},
            confirmedTotalAmount: 0,
            pendingBets: const {},
            poolTotals: const {},
            chipDenominations: const [50, 100, 500],
            selectedChip: 50,
            balance: 2000,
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

  final paint = tester.widget<CustomPaint>(
    find.descendant(
      of: find.byKey(const ValueKey('baccarat-betting-zones')),
      matching: find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter != null,
      ),
    ),
  );
  return paint.painter!;
}

Future<void> _expectPainterGolden(CustomPainter painter, String golden) async {
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), _paintSize);
  final image = await recorder.endRecording().toImage(
    _paintSize.width.round(),
    _paintSize.height.round(),
  );
  addTearDown(image.dispose);
  await expectLater(image, matchesGoldenFile(golden));
}
