import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/detail_win_badge.dart';
import 'package:newsworld/features/game_detail/round_badge.dart';

void main() {
  testWidgets('player outcome with a positive net keeps the existing pill', (
    tester,
  ) async {
    final pill = memberRoundBadge(
      resultKey: 'player',
      memberId: 42,
      netAmounts: const {42: 20},
      longhu: false,
    )!;
    await _pumpBadge(tester, pill);
    _expectBadge(
      tester,
      outcome: '闲赢',
      detail: '20',
      outcomeInk: roundOutcomePlayerInk,
      detailInk: roundNetPositiveInk,
    );
  });

  testWidgets('banker outcome with a negative net keeps the loss ink', (
    tester,
  ) async {
    final pill = memberRoundBadge(
      resultKey: 'banker',
      memberId: 42,
      netAmounts: const {42: -100},
      longhu: false,
    )!;
    await _pumpBadge(tester, pill);
    _expectBadge(
      tester,
      outcome: '庄赢',
      detail: '-100',
      outcomeInk: roundOutcomeBankerInk,
      detailInk: roundNetNegativeInk,
    );
  });

  testWidgets('tie outcome with a zero net keeps the existing green ink', (
    tester,
  ) async {
    final pill = memberRoundBadge(
      resultKey: 'tie',
      memberId: 42,
      netAmounts: const {42: 0},
      longhu: false,
    )!;
    await _pumpBadge(tester, pill);
    _expectBadge(
      tester,
      outcome: '和',
      detail: '0',
      outcomeInk: roundOutcomeTieInk,
      detailInk: roundNetPositiveInk,
    );
  });

  testWidgets('missing member net shows the existing no-bet note', (
    tester,
  ) async {
    final pill = memberRoundBadge(
      resultKey: 'player',
      memberId: 42,
      netAmounts: const {},
      longhu: false,
    )!;
    await _pumpBadge(tester, pill);
    _expectBadge(
      tester,
      outcome: '闲赢',
      detail: currentRoundNoBetNote,
      outcomeInk: roundOutcomePlayerInk,
      detailInk: roundNoBetInk,
    );
  });

  testWidgets('LONGHU dragon outcome keeps the dragon ink', (tester) async {
    final pill = memberRoundBadge(
      resultKey: 'dragon',
      memberId: 42,
      netAmounts: const {42: 870},
      longhu: true,
    )!;
    await _pumpBadge(tester, pill);
    _expectBadge(
      tester,
      outcome: '龙赢',
      detail: '870',
      outcomeInk: roundOutcomeDragonInk,
      detailInk: roundNetPositiveInk,
    );
  });

  testWidgets('LONGHU tiger outcome keeps the tiger ink', (tester) async {
    final pill = memberRoundBadge(
      resultKey: 'tiger',
      memberId: 42,
      netAmounts: const {42: 12},
      longhu: true,
    )!;
    await _pumpBadge(tester, pill);
    _expectBadge(
      tester,
      outcome: '虎赢',
      detail: '12',
      outcomeInk: roundOutcomeTigerInk,
      detailInk: roundNetPositiveInk,
    );
  });

  testWidgets('long outcome and detail keep single-line ellipsis', (
    tester,
  ) async {
    const pill = RoundResultPill(
      outcome: '非常长的开奖结果标题需要单行省略',
      detail: '非常长的会员输赢金额说明也需要单行省略',
      detailIsNote: true,
      outcomeInk: roundOutcomePlayerInk,
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 80,
              child: DetailWinBadge(pill: pill),
            ),
          ),
        ),
      ),
    );

    final texts = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(DetailWinBadge),
            matching: find.byType(Text),
          ),
        )
        .toList();
    expect(texts, hasLength(2));
    expect(texts[0].maxLines, 1);
    expect(texts[0].overflow, TextOverflow.ellipsis);
    expect(texts[1].maxLines, 1);
    expect(texts[1].overflow, TextOverflow.ellipsis);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpBadge(WidgetTester tester, RoundResultPill pill) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(child: DetailWinBadge(pill: pill)),
      ),
    ),
  );
}

void _expectBadge(
  WidgetTester tester, {
  required String outcome,
  required String detail,
  required Color outcomeInk,
  required Color detailInk,
}) {
  expect(find.byKey(const ValueKey('current-desk-result-pill')), findsOneWidget);
  expect(find.byType(DetailWinBadge), findsOneWidget);

  final pillFinder = find.byKey(const ValueKey('current-desk-result-pill'));
  final box = tester.widget<DecoratedBox>(pillFinder);
  final decoration = box.decoration as BoxDecoration;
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
}
