import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/baccarat_detail_models.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_betting_panel.dart';
import 'package:newsworld/features/game_detail/widgets/betting_stage_button.dart';
import 'package:newsworld/features/game_detail/widgets/betting_zone_stage_actions.dart';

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
  testWidgets('Baccarat compact stage pair keeps order, gap, and chrome', (
    tester,
  ) async {
    await _pumpBaccarat(tester, width: 390, pendingBets: const {1: 50});
    _expectVisiblePair(tester, resultId: 1, compact: true);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Baccarat normal stage pair keeps order, gap, and chrome', (
    tester,
  ) async {
    await _pumpBaccarat(tester, width: 800, pendingBets: const {1: 50});
    _expectVisiblePair(tester, resultId: 1, compact: false);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stage actions stay hidden when pending is zero', (tester) async {
    await _pumpBaccarat(tester, width: 390);
    expect(find.byKey(const ValueKey('zone-confirm-1')), findsNothing);
    expect(find.byKey(const ValueKey('zone-cancel-1')), findsNothing);
    expect(find.byKey(const ValueKey('zone-confirm-null')), findsNothing);
    expect(find.byKey(const ValueKey('zone-cancel-null')), findsNothing);
  });

  testWidgets('stage actions appear when pending is greater than zero', (
    tester,
  ) async {
    await _pumpBaccarat(tester, width: 390, pendingBets: const {1: 50});
    expect(find.byKey(const ValueKey('zone-confirm-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('zone-cancel-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('zone-confirm-null')), findsNothing);
    expect(find.byKey(const ValueKey('zone-cancel-null')), findsNothing);
  });

  testWidgets(
    'null resultId is unreachable because staged zones require a resolved option',
    (tester) async {
      await _pumpBaccarat(
        tester,
        width: 390,
        options: const [],
        pendingBets: const {1: 50},
      );
      expect(find.byKey(const ValueKey('zone-confirm-null')), findsNothing);
      expect(find.byKey(const ValueKey('zone-cancel-null')), findsNothing);
      expect(find.byKey(const ValueKey('zone-confirm-1')), findsNothing);
    },
  );

  testWidgets('LONGHU side confirm and cancel stay isolated and once', (
    tester,
  ) async {
    final confirmed = <int>[];
    final canceled = <int>[];
    await _pumpLonghu(
      tester,
      width: 390,
      pendingBets: const {4: 50},
      onConfirmZone: (option) => confirmed.add(option.id),
      onCancelZone: (option) => canceled.add(option.id),
    );

    _expectVisiblePair(tester, resultId: 4, compact: true, scaled: true);
    await tester.tap(find.byKey(const ValueKey('zone-confirm-4')));
    await tester.pump();
    expect(confirmed, [4]);
    expect(canceled, isEmpty);

    await tester.tap(find.byKey(const ValueKey('zone-cancel-4')));
    await tester.pump();
    expect(confirmed, [4]);
    expect(canceled, [4]);
  });

  testWidgets('LONGHU side submitting disables both buttons and spins confirm', (
    tester,
  ) async {
    final confirmed = <int>[];
    final canceled = <int>[];
    await _pumpLonghu(
      tester,
      width: 390,
      pendingBets: const {4: 50},
      submittingResultId: 4,
      onConfirmZone: (option) => confirmed.add(option.id),
      onCancelZone: (option) => canceled.add(option.id),
    );

    expect(find.byKey(const ValueKey('zone-confirm-4')), findsOneWidget);
    expect(find.byKey(const ValueKey('zone-cancel-4')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('zone-confirm-4')),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('zone-cancel-4')),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('zone-cancel-4')),
        matching: find.text('取消'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('zone-confirm-4')));
    await tester.tap(find.byKey(const ValueKey('zone-cancel-4')));
    await tester.pump();
    expect(confirmed, isEmpty);
    expect(canceled, isEmpty);
  });

  testWidgets('normal-width LONGHU stage pair keeps order and gap', (
    tester,
  ) async {
    await _pumpLonghu(tester, width: 800, pendingBets: const {1: 50});
    _expectVisiblePair(tester, resultId: 1, compact: false);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow LONGHU side cell scales the staged pair without overflow', (
    tester,
  ) async {
    await _pumpLonghu(tester, width: 390, pendingBets: const {4: 50});
    final confirm = find.byKey(const ValueKey('zone-confirm-4'));
    final cancel = find.byKey(const ValueKey('zone-cancel-4'));
    expect(tester.getSize(confirm), const Size(48, 38));
    expect(tester.getRect(confirm).width, lessThan(48));
    expect(tester.getRect(confirm).height, lessThan(38));
    expect(
      tester.getRect(cancel).left - tester.getRect(confirm).right,
      closeTo(6 * (tester.getRect(confirm).width / 48), 0.4),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact LONGHU staged board stays overflow-free', (tester) async {
    await _pumpLonghu(
      tester,
      width: 320,
      height: 420,
      pendingBets: const {1: 50, 4: 50},
    );
    expect(find.byKey(const ValueKey('zone-confirm-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('zone-confirm-4')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('extracted compact actions keep gap, order, and child keys', (
    tester,
  ) async {
    await _pumpDirectActions(tester, compact: true, resultId: 7);
    _expectDirectPair(tester, resultId: 7, compact: true);
    expect(
      tester
          .widget<BettingStageButton>(
            find.byKey(const ValueKey('zone-confirm-7')),
          )
          .key,
      const ValueKey('zone-confirm-7'),
    );
    expect(
      find.descendant(
        of: find.byType(BettingZoneStageActions),
        matching: find.byKey(const ValueKey('zone-confirm-7')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('extracted normal actions keep gap, order, and child keys', (
    tester,
  ) async {
    await _pumpDirectActions(tester, compact: false, resultId: 7);
    _expectDirectPair(tester, resultId: 7, compact: false);
  });

  testWidgets('extracted actions interpolate null resultId keys', (
    tester,
  ) async {
    await _pumpDirectActions(tester, compact: true, resultId: null);
    expect(find.byKey(const ValueKey('zone-confirm-null')), findsOneWidget);
    expect(find.byKey(const ValueKey('zone-cancel-null')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('BettingZoneStageActions')),
      findsNothing,
    );
  });

  testWidgets('extracted confirm and cancel callbacks stay isolated', (
    tester,
  ) async {
    var confirms = 0;
    var cancels = 0;
    await _pumpDirectActions(
      tester,
      compact: true,
      resultId: 7,
      onConfirm: () => confirms += 1,
      onCancel: () => cancels += 1,
    );

    await tester.tap(find.byKey(const ValueKey('zone-confirm-7')));
    await tester.pump();
    expect(confirms, 1);
    expect(cancels, 0);

    await tester.tap(find.byKey(const ValueKey('zone-cancel-7')));
    await tester.pump();
    expect(confirms, 1);
    expect(cancels, 1);
  });

  testWidgets('extracted canConfirm disables confirm independently of cancel', (
    tester,
  ) async {
    var confirms = 0;
    var cancels = 0;
    await _pumpDirectActions(
      tester,
      compact: true,
      resultId: 7,
      canConfirm: false,
      submitting: false,
      onConfirm: () => confirms += 1,
      onCancel: () => cancels += 1,
    );

    await tester.tap(find.byKey(const ValueKey('zone-confirm-7')));
    await tester.tap(find.byKey(const ValueKey('zone-cancel-7')));
    await tester.pump();
    expect(confirms, 0);
    expect(cancels, 1);
    expect(
      tester
          .widget<BettingStageButton>(
            find.byKey(const ValueKey('zone-confirm-7')),
          )
          .enabled,
      isFalse,
    );
    expect(
      tester
          .widget<BettingStageButton>(
            find.byKey(const ValueKey('zone-cancel-7')),
          )
          .enabled,
      isTrue,
    );
  });

  testWidgets('extracted submitting disables both buttons and spins confirm', (
    tester,
  ) async {
    var confirms = 0;
    var cancels = 0;
    await _pumpDirectActions(
      tester,
      compact: true,
      resultId: 7,
      canConfirm: false,
      submitting: true,
      onConfirm: () => confirms += 1,
      onCancel: () => cancels += 1,
    );

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('zone-confirm-7')),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('zone-cancel-7')),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsNothing,
    );
    expect(
      tester
          .widget<BettingStageButton>(
            find.byKey(const ValueKey('zone-confirm-7')),
          )
          .loading,
      isTrue,
    );
    expect(
      tester
          .widget<BettingStageButton>(
            find.byKey(const ValueKey('zone-cancel-7')),
          )
          .loading,
      isFalse,
    );

    await tester.tap(find.byKey(const ValueKey('zone-confirm-7')));
    await tester.tap(find.byKey(const ValueKey('zone-cancel-7')));
    await tester.pump();
    expect(confirms, 0);
    expect(cancels, 0);
  });

  testWidgets('extracted actions scale down without overflow in a narrow width', (
    tester,
  ) async {
    await _pumpDirectActions(
      tester,
      compact: true,
      resultId: 7,
      width: 40,
    );
    final confirm = find.byKey(const ValueKey('zone-confirm-7'));
    expect(tester.getSize(confirm), const Size(48, 38));
    expect(tester.getRect(confirm).width, lessThan(48));
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpDirectActions(
  WidgetTester tester, {
  required bool compact,
  required int? resultId,
  bool canConfirm = true,
  bool submitting = false,
  double width = 240,
  VoidCallback? onConfirm,
  VoidCallback? onCancel,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: width,
          height: 80,
          child: BettingZoneStageActions(
            compact: compact,
            resultId: resultId,
            submitting: submitting,
            canConfirm: canConfirm,
            onConfirm: onConfirm ?? () {},
            onCancel: onCancel ?? () {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void _expectDirectPair(
  WidgetTester tester, {
  required int resultId,
  required bool compact,
}) {
  final confirm = find.byKey(ValueKey('zone-confirm-$resultId'));
  final cancel = find.byKey(ValueKey('zone-cancel-$resultId'));
  expect(confirm, findsOneWidget);
  expect(cancel, findsOneWidget);
  expect(find.byType(BettingStageButton), findsNWidgets(2));

  final confirmRect = tester.getRect(confirm);
  final cancelRect = tester.getRect(cancel);
  expect(confirmRect.left, lessThan(cancelRect.left));
  expect(
    cancelRect.left - confirmRect.right,
    closeTo(compact ? 6 : 31, 0.6),
  );
  expect(confirmRect.size, Size(compact ? 48 : 68, compact ? 38 : 47));
  expect(cancelRect.size, Size(compact ? 48 : 68, compact ? 38 : 47));

  final actions = tester.widget<BettingZoneStageActions>(
    find.byType(BettingZoneStageActions),
  );
  expect(actions.key, isNull);

  final fitted = tester.widget<FittedBox>(find.byType(FittedBox));
  expect(fitted.fit, BoxFit.scaleDown);

  final row = tester.widget<Row>(find.byType(Row));
  expect(row.mainAxisAlignment, MainAxisAlignment.center);
  final fittedRect = tester.getRect(find.byType(FittedBox));
  expect(
    (confirmRect.left + cancelRect.right) / 2,
    closeTo(fittedRect.center.dx, 1.0),
  );
}

Future<void> _pumpBaccarat(
  WidgetTester tester, {
  required double width,
  List<BaccaratResultOption> options = _baccaratOptions,
  Map<int, num> pendingBets = const {},
}) {
  return _pumpPanel(
    tester,
    width: width,
    longhu: false,
    options: options,
    pendingBets: pendingBets,
  );
}

Future<void> _pumpLonghu(
  WidgetTester tester, {
  required double width,
  double height = 420,
  Map<int, num> pendingBets = const {},
  int? submittingResultId,
  ValueChanged<BaccaratResultOption>? onConfirmZone,
  ValueChanged<BaccaratResultOption>? onCancelZone,
}) {
  return _pumpPanel(
    tester,
    width: width,
    height: height,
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
  double height = 420,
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
          height: height,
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

void _expectVisiblePair(
  WidgetTester tester, {
  required int resultId,
  required bool compact,
  bool scaled = false,
}) {
  final confirm = find.byKey(ValueKey('zone-confirm-$resultId'));
  final cancel = find.byKey(ValueKey('zone-cancel-$resultId'));
  expect(confirm, findsOneWidget);
  expect(cancel, findsOneWidget);

  final confirmRect = tester.getRect(confirm);
  final cancelRect = tester.getRect(cancel);
  expect(confirmRect.left, lessThan(cancelRect.left));

  final fitted = tester.widget<FittedBox>(
    find.ancestor(of: confirm, matching: find.byType(FittedBox)).first,
  );
  expect(fitted.fit, BoxFit.scaleDown);

  final row = tester.widget<Row>(
    find.ancestor(of: confirm, matching: find.byType(Row)).first,
  );
  expect(row.mainAxisAlignment, MainAxisAlignment.center);

  final fittedRect = tester.getRect(
    find.ancestor(of: confirm, matching: find.byType(FittedBox)).first,
  );
  final pairCenter = (confirmRect.left + cancelRect.right) / 2;
  expect(pairCenter, closeTo(fittedRect.center.dx, 1.0));

  if (scaled) {
    expect(confirmRect.width, lessThan(compact ? 48 : 68));
    expect(
      cancelRect.left - confirmRect.right,
      closeTo(
        (compact ? 6 : 31) * (confirmRect.width / (compact ? 48 : 68)),
        0.5,
      ),
    );
    return;
  }

  expect(
    cancelRect.left - confirmRect.right,
    closeTo(compact ? 6 : 31, 0.6),
  );
  expect(confirmRect.size, Size(compact ? 48 : 68, compact ? 38 : 47));
  expect(cancelRect.size, Size(compact ? 48 : 68, compact ? 38 : 47));
  expect(
    cancelRect.right - confirmRect.left,
    closeTo(compact ? 102 : 167, 0.6),
  );
}
