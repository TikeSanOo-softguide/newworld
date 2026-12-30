import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/detail_layout_breakpoints.dart';
import 'package:newsworld/features/game_detail/round_badge.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_betting_panel.dart';

import 'detail_characterization_harness.dart';

const _pillKey = ValueKey('current-desk-result-pill');
const _slotKey = ValueKey('baccarat-result-overlay-slot');
const _chipRowKey = ValueKey('baccarat-chip-row');

void main() {
  testWidgets('result pill is absent before a result arrives', (tester) async {
    await openDetailChar(tester, deskId: 4);

    expect(find.byKey(_pillKey), findsNothing);
    expect(find.byKey(_slotKey), findsNothing);
    expect(find.text('闲赢'), findsNothing);
    expect(find.text('庄赢'), findsNothing);
  });

  testWidgets(
    'player win paints the two-line pill in the betting overlay slot',
    (tester) async {
      final harness = await openDetailChar(tester, deskId: 4);

      harness.socket.trigger('desk:4:updateResult', {
        'round_id': 2,
        'result': 'player',
        'userNetAmounts': [
          {'user_id': 42, 'net_amount': 20},
        ],
      });
      await tester.pump();

      _expectWinBadge(
        tester,
        outcome: '闲赢',
        detail: '20',
        outcomeInk: roundOutcomePlayerInk,
        detailInk: roundNetPositiveInk,
      );
      await flushWinBadgeSettlement(tester);
    },
  );

  testWidgets('missing member net keeps the no-bet note on the pill', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4);

    harness.socket.trigger('desk:4:updateResult', {
      'round_id': 2,
      'result': 'player',
    });
    await tester.pump();

    _expectWinBadge(
      tester,
      outcome: '闲赢',
      detail: currentRoundNoBetNote,
      outcomeInk: roundOutcomePlayerInk,
      detailInk: roundNoBetInk,
    );
    await flushWinBadgeSettlement(tester);
  });

  testWidgets('losing net keeps the existing red detail ink', (tester) async {
    final harness = await openDetailChar(tester, deskId: 4);

    harness.socket.trigger('desk:4:updateResult', {
      'round_id': 2,
      'result': 'player',
      'userNetAmounts': [
        {'user_id': 42, 'net_amount': -100},
      ],
    });
    await tester.pump();

    _expectWinBadge(
      tester,
      outcome: '闲赢',
      detail: '-100',
      outcomeInk: roundOutcomePlayerInk,
      detailInk: roundNetNegativeInk,
    );
    await flushWinBadgeSettlement(tester);
  });

  testWidgets('banker, tie, and LONGHU results keep their outcome labels', (
    tester,
  ) async {
    final banker = await openDetailChar(tester, deskId: 4);
    banker.socket.trigger('desk:4:updateResult', {
      'round_id': 2,
      'result': 'banker',
      'userNetAmounts': [
        {'user_id': 42, 'net_amount': 47.5},
      ],
    });
    await tester.pump();
    _expectWinBadge(
      tester,
      outcome: '庄赢',
      detail: '47.5',
      outcomeInk: roundOutcomeBankerInk,
      detailInk: roundNetPositiveInk,
    );
    await flushWinBadgeSettlement(tester);

    final tie = await openDetailChar(tester, deskId: 4);
    tie.socket.trigger('desk:4:updateResult', {
      'round_id': 2,
      'result': 'tie',
    });
    await tester.pump();
    _expectWinBadge(
      tester,
      outcome: '和',
      detail: currentRoundNoBetNote,
      outcomeInk: roundOutcomeTieInk,
      detailInk: roundNoBetInk,
    );
    await flushWinBadgeSettlement(tester);

    final longhu = await openDetailChar(tester, deskId: 6);
    longhu.socket.trigger('desk:6:updateResult', {
      'round_id': 2,
      'result': 'tiger',
      'userNetAmounts': [
        {'user_id': 42, 'net_amount': 0},
      ],
    });
    await tester.pump();
    _expectWinBadge(
      tester,
      outcome: '虎赢',
      detail: '0',
      outcomeInk: roundOutcomeTigerInk,
      detailInk: roundNetPositiveInk,
    );
    await flushWinBadgeSettlement(tester);
  });

  testWidgets('betting status clears the current-desk result pill', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4);

    harness.socket.trigger('desk:4:updateResult', {
      'round_id': 2,
      'result': 'player',
      'userNetAmounts': [
        {'user_id': 42, 'net_amount': 20},
      ],
    });
    await tester.pump();
    expect(find.byKey(_pillKey), findsOneWidget);
    expect(find.text('闲赢'), findsOneWidget);

    harness.socket.trigger('desk:4:updateStatus', 'betting');
    await tester.pump();

    expect(find.byKey(_pillKey), findsNothing);
    expect(find.byKey(_slotKey), findsNothing);
    expect(find.text('闲赢'), findsNothing);
    await flushWinBadgeSettlement(tester);
  });
}

void _expectWinBadge(
  WidgetTester tester, {
  required String outcome,
  required String detail,
  required Color outcomeInk,
  required Color detailInk,
}) {
  expect(find.byKey(_pillKey), findsOneWidget);
  expect(find.byKey(_slotKey), findsOneWidget);
  expect(
    find.ancestor(of: find.byKey(_pillKey), matching: find.byKey(_slotKey)),
    findsOneWidget,
  );
  expect(
    find.ancestor(of: find.byKey(_pillKey), matching: find.byKey(_chipRowKey)),
    findsOneWidget,
  );
  expect(
    find.ancestor(of: find.byKey(_slotKey), matching: find.byType(IgnorePointer)),
    findsWidgets,
  );

  final pillFinder = find.byKey(_pillKey);
  final pill = tester.widget<DecoratedBox>(pillFinder);
  final decoration = pill.decoration as BoxDecoration;
  expect(decoration.color, const Color(0xE6222222));
  expect(decoration.borderRadius, BorderRadius.circular(12));

  final padding = tester.widget<Padding>(
    find.descendant(of: pillFinder, matching: find.byType(Padding)).first,
  );
  expect(
    padding.padding,
    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  );

  final column = tester.widget<Column>(
    find.descendant(of: pillFinder, matching: find.byType(Column)),
  );
  expect(column.mainAxisSize, MainAxisSize.min);
  expect(column.children, hasLength(3));
  expect(column.children[1], isA<SizedBox>());
  expect((column.children[1] as SizedBox).height, 2);

  final texts = tester
      .widgetList<Text>(
        find.descendant(of: pillFinder, matching: find.byType(Text)),
      )
      .toList();
  expect(texts, hasLength(2));
  expect(texts[0].data, outcome);
  expect(texts[0].textAlign, TextAlign.center);
  expect(texts[0].maxLines, 1);
  expect(texts[0].overflow, TextOverflow.ellipsis);
  expect(texts[0].style?.color, outcomeInk);
  expect(texts[0].style?.fontSize, 20);
  expect(texts[0].style?.fontWeight, FontWeight.w800);
  expect(texts[0].style?.height, 1.1);
  expect(texts[1].data, detail);
  expect(texts[1].textAlign, TextAlign.center);
  expect(texts[1].maxLines, 1);
  expect(texts[1].overflow, TextOverflow.ellipsis);
  expect(texts[1].style?.color, detailInk);
  expect(texts[1].style?.fontSize, 16);
  expect(texts[1].style?.fontWeight, FontWeight.w700);
  expect(texts[1].style?.height, 1.1);

  final outcomeRect = tester.getRect(
    find.descendant(of: pillFinder, matching: find.text(outcome)),
  );
  final detailRect = tester.getRect(
    find.descendant(of: pillFinder, matching: find.text(detail)),
  );
  expect(outcomeRect.bottom, lessThanOrEqualTo(detailRect.top + 0.5));
  expect(
    (outcomeRect.center.dx - detailRect.center.dx).abs(),
    lessThanOrEqualTo(1),
  );

  final panelWidth = tester.getSize(find.byType(BaccaratBettingPanel)).width;
  final chipRowHeight = detailBettingChipRowHeight(
    panelWidth: panelWidth,
    panelHeight: tester.getSize(find.byType(BaccaratBettingPanel)).height,
    bounded: true,
  );
  final slot = tester.widget<ConstrainedBox>(find.byKey(_slotKey));
  expect(slot.constraints.maxWidth, closeTo(panelWidth * 0.56, 0.01));
  expect(slot.constraints.maxHeight, closeTo(chipRowHeight - 2, 0.01));

  final fitted = tester.widget<FittedBox>(
    find.descendant(of: find.byKey(_slotKey), matching: find.byType(FittedBox)),
  );
  expect(fitted.fit, BoxFit.scaleDown);

  final slotRect = tester.getRect(find.byKey(_slotKey));
  final pillRect = tester.getRect(pillFinder);
  expect(pillRect.width, lessThanOrEqualTo(slotRect.width + 0.5));
  expect(pillRect.height, lessThanOrEqualTo(slotRect.height + 0.5));
  expect(pillRect.center.dx, closeTo(slotRect.center.dx, 1));
  expect(pillRect.center.dy, closeTo(slotRect.center.dy, 1));
}

Future<void> flushWinBadgeSettlement(WidgetTester tester) async {
  for (var index = 0; index < 4; index++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
  await settleDetailPumps(tester);
}
