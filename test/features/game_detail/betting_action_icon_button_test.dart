import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/baccarat_detail_models.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_betting_panel.dart';

const _options = [
  BaccaratResultOption(
    id: 1,
    key: 'player',
    name: '闲',
    ratio: 1,
    position: 1,
  ),
];

void main() {
  testWidgets('customer-service label invokes only its callback once', (
    tester,
  ) async {
    var historyCalls = 0;
    var customerCalls = 0;
    await _pumpPanel(
      tester,
      width: 390,
      onHistory: () => historyCalls += 1,
      onCustomerService: () => customerCalls += 1,
    );

    expect(find.text('在线客服'), findsOneWidget);
    await tester.tap(find.text('在线客服'));
    await tester.pump();

    expect(customerCalls, 1);
    expect(historyCalls, 0);
  });

  testWidgets('history label invokes only its callback once', (tester) async {
    var historyCalls = 0;
    var customerCalls = 0;
    await _pumpPanel(
      tester,
      width: 390,
      onHistory: () => historyCalls += 1,
      onCustomerService: () => customerCalls += 1,
    );

    expect(find.text('下注记录'), findsOneWidget);
    await tester.tap(find.text('下注记录'));
    await tester.pump();

    expect(historyCalls, 1);
    expect(customerCalls, 0);
  });

  testWidgets('compact buttons keep the frozen compact style and geometry', (
    tester,
  ) async {
    await _pumpPanel(tester, width: 390);
    _expectButtonStyle(tester, label: '在线客服', compact: true);
    _expectButtonStyle(tester, label: '下注记录', compact: true);
    _expectDot(tester, compact: true);
  });

  testWidgets('normal buttons keep the frozen normal style and geometry', (
    tester,
  ) async {
    await _pumpPanel(tester, width: 800);
    _expectButtonStyle(tester, label: '在线客服', compact: false);
    _expectButtonStyle(tester, label: '下注记录', compact: false);
    _expectDot(tester, compact: false);
  });

  testWidgets('notification dot is visible only on the history button', (
    tester,
  ) async {
    await _pumpPanel(tester, width: 390);

    expect(
      find.byKey(const ValueKey('history-notification-dot')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.widgetWithText(TextButton, '在线客服'),
        matching: find.byKey(const ValueKey('history-notification-dot')),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.widgetWithText(TextButton, '下注记录'),
        matching: find.byKey(const ValueKey('history-notification-dot')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('dot color changes after timed pumps', (tester) async {
    await _pumpPanel(tester, width: 390);
    final start = _dotColor(tester);
    expect(start, const Color(0xFF49B4F5));

    await tester.pump(const Duration(milliseconds: 250));
    final later = _dotColor(tester);
    expect(later, isNot(start));
  });

  testWidgets('compact-to-normal update does not restart the pulse', (
    tester,
  ) async {
    await _pumpPanel(tester, width: 390);
    await tester.pump(const Duration(milliseconds: 400));
    final before = _dotColor(tester);
    expect(before, isNot(const Color(0xFF49B4F5)));

    await _pumpPanel(tester, width: 800);
    await tester.pump();
    expect(_dotColor(tester), before);
    _expectDot(tester, compact: false);
  });

  testWidgets('disposing the animated history dot produces no ticker errors', (
    tester,
  ) async {
    await _pumpPanel(tester, width: 390);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('history-notification-dot')),
      findsNothing,
    );
  });
}

Future<void> _pumpPanel(
  WidgetTester tester, {
  required double width,
  VoidCallback? onHistory,
  VoidCallback? onCustomerService,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: width,
          height: 420,
          child: BaccaratBettingPanel(
            options: _options,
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
            onHistory: onHistory ?? () {},
            onCustomerService: onCustomerService ?? () {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void _expectButtonStyle(
  WidgetTester tester, {
  required String label,
  required bool compact,
}) {
  final buttonFinder = find.widgetWithText(TextButton, label);
  expect(buttonFinder, findsOneWidget);

  final button = tester.widget<TextButton>(buttonFinder);
  final style = button.style!;
  expect(
    style.backgroundColor?.resolve(const <WidgetState>{}),
    const Color(0xFF1669A6),
  );
  expect(style.foregroundColor?.resolve(const <WidgetState>{}), Colors.white);
  expect(
    style.padding?.resolve(const <WidgetState>{}),
    EdgeInsets.symmetric(
      horizontal: compact ? 5 : 8,
      vertical: compact ? 5 : 6,
    ),
  );
  expect(
    style.minimumSize?.resolve(const <WidgetState>{}),
    Size(0, compact ? 30 : 44),
  );
  expect(style.visualDensity, VisualDensity.compact);

  final shape =
      style.shape?.resolve(const <WidgetState>{}) as RoundedRectangleBorder;
  expect(
    shape.borderRadius,
    BorderRadius.circular(compact ? 15 : 16),
  );
  expect(shape.side.color, const Color(0xFF3FA7ED));
  expect(shape.side.width, 1);

  final text = tester.widget<Text>(
    find.descendant(of: buttonFinder, matching: find.text(label)),
  );
  expect(text.maxLines, 1);
  expect(text.overflow, TextOverflow.ellipsis);
  expect(text.textAlign, TextAlign.center);
  expect(text.style?.fontSize, compact ? 14 : 18);
  expect(text.style?.height, 1);

  final size = tester.getSize(buttonFinder);
  expect(size.width, closeTo(compact ? 79.95 : 152.0, 0.1));
  expect(size.height, 40.0);
}

void _expectDot(WidgetTester tester, {required bool compact}) {
  final dot = find.byKey(const ValueKey('history-notification-dot'));
  expect(dot, findsOneWidget);
  expect(tester.getSize(dot), Size.square(compact ? 6 : 8));
}

Color? _dotColor(WidgetTester tester) {
  final box = tester.widget<DecoratedBox>(
    find.byKey(const ValueKey('history-notification-dot')),
  );
  return (box.decoration as BoxDecoration).color;
}
