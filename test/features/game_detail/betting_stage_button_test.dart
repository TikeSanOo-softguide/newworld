import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/baccarat_detail_models.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_betting_panel.dart';
import 'package:newsworld/features/game_detail/widgets/betting_stage_button.dart';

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
  BaccaratResultOption(
    id: 4,
    key: 'dragonOdd',
    name: '龙单',
    ratio: 0.75,
    position: 4,
  ),
];

void main() {
  testWidgets('Baccarat compact stage buttons keep labels, keys, and style', (
    tester,
  ) async {
    await _pumpBaccarat(tester, width: 390, pendingBets: const {1: 50});
    _expectStagePair(tester, resultId: 1, compact: true);
  });

  testWidgets('Baccarat normal stage buttons keep labels, keys, and style', (
    tester,
  ) async {
    await _pumpBaccarat(tester, width: 800, pendingBets: const {1: 50});
    _expectStagePair(tester, resultId: 1, compact: false);
  });

  testWidgets('Baccarat confirm and cancel callbacks stay isolated and once', (
    tester,
  ) async {
    final confirmed = <int>[];
    final canceled = <int>[];
    await _pumpBaccarat(
      tester,
      width: 390,
      pendingBets: const {1: 50},
      onConfirmZone: (option) => confirmed.add(option.id),
      onCancelZone: (option) => canceled.add(option.id),
    );

    await tester.tap(find.byKey(const ValueKey('zone-confirm-1')));
    await tester.pump();
    expect(confirmed, [1]);
    expect(canceled, isEmpty);

    await tester.tap(find.byKey(const ValueKey('zone-cancel-1')));
    await tester.pump();
    expect(confirmed, [1]);
    expect(canceled, [1]);
  });

  testWidgets('Baccarat submitting disables both stage buttons and shows spinner', (
    tester,
  ) async {
    final confirmed = <int>[];
    final canceled = <int>[];
    await _pumpBaccarat(
      tester,
      width: 390,
      pendingBets: const {1: 50},
      submittingResultId: 1,
      onConfirmZone: (option) => confirmed.add(option.id),
      onCancelZone: (option) => canceled.add(option.id),
    );

    _expectSubmittingPair(tester, resultId: 1, compact: true);
    await tester.tap(find.byKey(const ValueKey('zone-confirm-1')));
    await tester.tap(find.byKey(const ValueKey('zone-cancel-1')));
    await tester.pump();
    expect(confirmed, isEmpty);
    expect(canceled, isEmpty);
  });

  testWidgets('LONGHU main and side stage buttons keep compact keys and labels', (
    tester,
  ) async {
    await _pumpLonghu(
      tester,
      width: 390,
      pendingBets: const {1: 50, 4: 50},
    );
    _expectStagePair(tester, resultId: 1, compact: true);
    _expectStagePair(tester, resultId: 4, compact: true);
  });

  testWidgets('LONGHU confirm and cancel callbacks stay isolated and once', (
    tester,
  ) async {
    final confirmed = <int>[];
    final canceled = <int>[];
    await _pumpLonghu(
      tester,
      width: 390,
      pendingBets: const {1: 50},
      onConfirmZone: (option) => confirmed.add(option.id),
      onCancelZone: (option) => canceled.add(option.id),
    );

    await tester.tap(find.byKey(const ValueKey('zone-confirm-1')));
    await tester.pump();
    expect(confirmed, [1]);
    expect(canceled, isEmpty);

    await tester.tap(find.byKey(const ValueKey('zone-cancel-1')));
    await tester.pump();
    expect(confirmed, [1]);
    expect(canceled, [1]);
  });

  testWidgets('LONGHU submitting disables both stage buttons and shows spinner', (
    tester,
  ) async {
    final confirmed = <int>[];
    final canceled = <int>[];
    await _pumpLonghu(
      tester,
      width: 800,
      pendingBets: const {1: 50},
      submittingResultId: 1,
      onConfirmZone: (option) => confirmed.add(option.id),
      onCancelZone: (option) => canceled.add(option.id),
    );

    _expectSubmittingPair(tester, resultId: 1, compact: false);
    await tester.tap(find.byKey(const ValueKey('zone-confirm-1')));
    await tester.tap(find.byKey(const ValueKey('zone-cancel-1')));
    await tester.pump();
    expect(confirmed, isEmpty);
    expect(canceled, isEmpty);
  });

  testWidgets('extracted compact confirm button keeps size, style, and key', (
    tester,
  ) async {
    var presses = 0;
    await _pumpDirectButton(
      tester,
      key: const ValueKey('zone-confirm-9'),
      label: '确定',
      compact: true,
      color: const Color(0xFF009900),
      borderColor: const Color(0xFFD0D0D0),
      onPressed: () => presses += 1,
    );

    expect(find.byKey(const ValueKey('zone-confirm-9')), findsOneWidget);
    _expectStageButton(
      tester,
      key: const ValueKey('zone-confirm-9'),
      compact: true,
      color: const Color(0xFF009900),
      borderColor: const Color(0xFFD0D0D0),
      label: '确定',
    );
    expect(tester.getSize(find.byKey(const ValueKey('zone-confirm-9'))), const Size(48, 38));

    await tester.tap(find.byKey(const ValueKey('zone-confirm-9')));
    await tester.pump();
    expect(presses, 1);
  });

  testWidgets('extracted normal cancel button keeps size, style, and key', (
    tester,
  ) async {
    var presses = 0;
    await _pumpDirectButton(
      tester,
      key: const ValueKey('zone-cancel-9'),
      label: '取消',
      compact: false,
      color: const Color(0xFFFE0000),
      onPressed: () => presses += 1,
    );

    expect(find.byKey(const ValueKey('zone-cancel-9')), findsOneWidget);
    _expectStageButton(
      tester,
      key: const ValueKey('zone-cancel-9'),
      compact: false,
      color: const Color(0xFFFE0000),
      borderColor: null,
      label: '取消',
    );
    expect(tester.getSize(find.byKey(const ValueKey('zone-cancel-9'))), const Size(68, 47));

    await tester.tap(find.byKey(const ValueKey('zone-cancel-9')));
    await tester.pump();
    expect(presses, 1);
  });

  testWidgets('extracted disabled button ignores taps', (tester) async {
    var presses = 0;
    await _pumpDirectButton(
      tester,
      key: const ValueKey('zone-confirm-9'),
      label: '确定',
      compact: true,
      color: const Color(0xFF009900),
      borderColor: const Color(0xFFD0D0D0),
      enabled: false,
      onPressed: () => presses += 1,
    );

    _expectStageChrome(
      tester,
      key: const ValueKey('zone-confirm-9'),
      compact: true,
      color: const Color(0xFF009900).withValues(alpha: 0.45),
      borderColor: const Color(0xFFD0D0D0),
    );
    await tester.tap(find.byKey(const ValueKey('zone-confirm-9')));
    await tester.pump();
    expect(presses, 0);
  });

  testWidgets('extracted loading button shows the frozen spinner', (
    tester,
  ) async {
    var presses = 0;
    await _pumpDirectButton(
      tester,
      key: const ValueKey('zone-confirm-9'),
      label: '确定',
      compact: false,
      color: const Color(0xFF009900),
      borderColor: const Color(0xFFD0D0D0),
      enabled: false,
      loading: true,
      onPressed: () => presses += 1,
    );

    final spinner = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(spinner.strokeWidth, 2);
    expect(spinner.color, Colors.white);
    expect(
      tester.getSize(find.byType(SizedBox).last),
      const Size(16, 16),
    );
    expect(find.text('确定'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('zone-confirm-9')));
    await tester.pump();
    expect(presses, 0);
  });
}

Future<void> _pumpDirectButton(
  WidgetTester tester, {
  required Key key,
  required String label,
  required bool compact,
  required Color color,
  Color? borderColor,
  bool enabled = true,
  bool loading = false,
  required VoidCallback onPressed,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: BettingStageButton(
            key: key,
            label: label,
            compact: compact,
            color: color,
            borderColor: borderColor,
            enabled: enabled,
            loading: loading,
            onPressed: onPressed,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _pumpBaccarat(
  WidgetTester tester, {
  required double width,
  Map<int, num> pendingBets = const {},
  int? submittingResultId,
  ValueChanged<BaccaratResultOption>? onConfirmZone,
  ValueChanged<BaccaratResultOption>? onCancelZone,
}) {
  return _pumpPanel(
    tester,
    width: width,
    longhu: false,
    options: _baccaratOptions,
    pendingBets: pendingBets,
    submittingResultId: submittingResultId,
    onConfirmZone: onConfirmZone,
    onCancelZone: onCancelZone,
  );
}

Future<void> _pumpLonghu(
  WidgetTester tester, {
  required double width,
  Map<int, num> pendingBets = const {},
  int? submittingResultId,
  ValueChanged<BaccaratResultOption>? onConfirmZone,
  ValueChanged<BaccaratResultOption>? onCancelZone,
}) {
  return _pumpPanel(
    tester,
    width: width,
    longhu: true,
    options: _longhuOptions,
    pendingBets: pendingBets,
    submittingResultId: submittingResultId,
    onConfirmZone: onConfirmZone,
    onCancelZone: onCancelZone,
  );
}

Future<void> _pumpPanel(
  WidgetTester tester, {
  required double width,
  required bool longhu,
  required List<BaccaratResultOption> options,
  Map<int, num> pendingBets = const {},
  int? submittingResultId,
  ValueChanged<BaccaratResultOption>? onConfirmZone,
  ValueChanged<BaccaratResultOption>? onCancelZone,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: width,
          height: 420,
          child: BaccaratBettingPanel(
            longhu: longhu,
            roundNo: 15,
            options: options,
            confirmedBets: const {},
            confirmedTotalAmount: 0,
            pendingBets: pendingBets,
            poolTotals: const {},
            chipDenominations: const [50, 100, 500],
            selectedChip: 50,
            balance: 2000,
            minBet: 10,
            maxBet: 10000,
            bettingOpen: true,
            secondsRemaining: 20,
            submitting: submittingResultId != null,
            submittingResultId: submittingResultId,
            canceling: false,
            onSelectChip: (_) {},
            onPlaceBet: (_) {},
            onConfirmZone: onConfirmZone ?? (_) {},
            onCancelZone: onCancelZone ?? (_) {},
            onCancel: () {},
            onHistory: () {},
            onCustomerService: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void _expectStagePair(
  WidgetTester tester, {
  required int resultId,
  required bool compact,
}) {
  expect(find.byKey(ValueKey('zone-confirm-$resultId')), findsOneWidget);
  expect(find.byKey(ValueKey('zone-cancel-$resultId')), findsOneWidget);
  expect(
    find.descendant(
      of: find.byKey(ValueKey('zone-confirm-$resultId')),
      matching: find.text('确定'),
    ),
    findsOneWidget,
  );
  expect(
    find.descendant(
      of: find.byKey(ValueKey('zone-cancel-$resultId')),
      matching: find.text('取消'),
    ),
    findsOneWidget,
  );

  _expectStageButton(
    tester,
    key: ValueKey('zone-confirm-$resultId'),
    compact: compact,
    color: const Color(0xFF009900),
    borderColor: const Color(0xFFD0D0D0),
    label: '确定',
  );
  _expectStageButton(
    tester,
    key: ValueKey('zone-cancel-$resultId'),
    compact: compact,
    color: const Color(0xFFFE0000),
    borderColor: null,
    label: '取消',
  );
}

void _expectSubmittingPair(
  WidgetTester tester, {
  required int resultId,
  required bool compact,
}) {
  final confirm = find.byKey(ValueKey('zone-confirm-$resultId'));
  final cancel = find.byKey(ValueKey('zone-cancel-$resultId'));
  expect(confirm, findsOneWidget);
  expect(cancel, findsOneWidget);

  final spinner = tester.widget<CircularProgressIndicator>(
    find.descendant(
      of: confirm,
      matching: find.byType(CircularProgressIndicator),
    ),
  );
  expect(spinner.strokeWidth, 2);
  expect(spinner.color, Colors.white);
  expect(
    tester.getSize(
      find.descendant(of: confirm, matching: find.byType(SizedBox)).last,
    ),
    const Size(16, 16),
  );
  expect(
    find.descendant(of: confirm, matching: find.text('确定')),
    findsNothing,
  );
  expect(
    find.descendant(of: cancel, matching: find.text('取消')),
    findsOneWidget,
  );
  expect(
    find.descendant(
      of: cancel,
      matching: find.byType(CircularProgressIndicator),
    ),
    findsNothing,
  );

  _expectStageChrome(
    tester,
    key: ValueKey('zone-confirm-$resultId'),
    compact: compact,
    color: const Color(0xFF009900).withValues(alpha: 0.45),
    borderColor: const Color(0xFFD0D0D0),
  );
  _expectStageChrome(
    tester,
    key: ValueKey('zone-cancel-$resultId'),
    compact: compact,
    color: const Color(0xFFFE0000).withValues(alpha: 0.45),
    borderColor: null,
  );
}

void _expectStageButton(
  WidgetTester tester, {
  required Key key,
  required bool compact,
  required Color color,
  required Color? borderColor,
  required String label,
}) {
  _expectStageChrome(
    tester,
    key: key,
    compact: compact,
    color: color,
    borderColor: borderColor,
  );

  final text = tester.widget<Text>(
    find.descendant(of: find.byKey(key), matching: find.text(label)),
  );
  expect(text.style?.color, Colors.white);
  expect(text.style?.fontWeight, FontWeight.w800);
  expect(text.style?.fontSize, compact ? 14 : 18);
  expect(text.style?.height, 1);
  expect(text.style?.letterSpacing, compact ? 2 : 8);
}

void _expectStageChrome(
  WidgetTester tester, {
  required Key key,
  required bool compact,
  required Color color,
  required Color? borderColor,
}) {
  final button = find.byKey(key);
  final box = tester.widget<SizedBox>(
    find.descendant(of: button, matching: find.byType(SizedBox)).first,
  );
  expect(box.width, compact ? 48 : 68);
  expect(box.height, compact ? 38 : 47);

  final material = tester.widget<Material>(
    find.descendant(of: button, matching: find.byType(Material)),
  );
  expect(material.color, color);
  final shape = material.shape! as RoundedRectangleBorder;
  expect(shape.borderRadius, BorderRadius.circular(4));
  expect(shape.side.color, borderColor ?? Colors.transparent);
  expect(shape.side.width, borderColor == null ? 0 : 1.5);
}
