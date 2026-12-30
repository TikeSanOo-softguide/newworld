import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/desk_result_indicators.dart';
import 'package:newsworld/features/game_detail/widgets/cross_desk_result_overlay.dart';

void main() {
  group('cross-desk announcement', () {
    late CrossDeskAnnouncements gate;
    CrossDeskNotice? visible;

    setUp(() {
      visible = null;
      gate = CrossDeskAnnouncements(onChanged: () => visible = gate.current);
    });

    tearDown(() => gate.dispose());

    CrossDeskNotice? accept({
      required int deskId,
      required int roundId,
      required Set<int> viewed,
      int? memberId = 15,
      Map<int, num> nets = const {15: 47.5},
      String label = '百家乐2台',
    }) {
      return gate.accept(
        deskId: deskId,
        roundId: roundId,
        viewedDeskIds: viewed,
        memberId: memberId,
        netAmounts: nets,
        label: label,
      );
    }

    test(
      'positive, negative, and zero nets are announced for another desk',
      () {
        expect(
          accept(deskId: 2, roundId: 1, viewed: {3}, nets: const {15: 47.5}),
          isNotNull,
        );
        expect(visible?.content.verdict, '赢额');
        expect(visible?.content.amount, '47.5');
        expect(visible?.content.amountTone, 'win');

        expect(
          accept(
            deskId: 3,
            roundId: 2,
            viewed: {4},
            nets: const {15: -15},
            label: '百家乐3台',
          ),
          isNotNull,
        );
        expect(visible?.content.verdict, '输额');
        expect(visible?.content.amount, '-15');
        expect(visible?.content.amountTone, 'loss');

        expect(
          accept(
            deskId: 4,
            roundId: 3,
            viewed: {2},
            nets: const {15: 0},
            label: '百家乐4台',
          ),
          isNotNull,
        );
        expect(visible?.content.verdict, isNull);
        expect(visible?.content.amount, '0');
        expect(visible?.content.amountTone, 'zero');
      },
    );

    test('the open desk, a missing net, and a duplicate round are ignored', () {
      expect(accept(deskId: 3, roundId: 8, viewed: {3}), isNull);
      expect(visible, isNull);

      expect(
        accept(deskId: 2, roundId: 8, viewed: {3}, nets: const {}),
        isNull,
      );
      expect(
        accept(deskId: 2, roundId: 8, viewed: {3}, memberId: null),
        isNull,
      );

      final first = accept(deskId: 2, roundId: 9, viewed: {3});
      expect(first, isNotNull);
      expect(accept(deskId: 2, roundId: 9, viewed: {3}), isNull);
      expect(visible?.generation, first!.generation);
    });

    test('multi-bet viewed desks are excluded and can announce later', () {
      expect(accept(deskId: 2, roundId: 4, viewed: {2, 3}), isNull);
      expect(
        accept(deskId: 4, roundId: 4, viewed: {2, 3}, label: '百家乐4台'),
        isNotNull,
      );
      expect(visible?.content.deskLabel, '百家乐4台');
      expect(visible?.content.verdict, '赢额');
      expect(accept(deskId: 2, roundId: 4, viewed: {3}), isNotNull);
      expect(visible?.deskId, 2);
    });

    testWidgets(
      'a newer notice replaces the old one and the old timer cannot clear it',
      (tester) async {
        accept(deskId: 2, roundId: 1, viewed: {9}, label: '百家乐2台');
        await tester.pump(const Duration(seconds: 1));
        accept(
          deskId: 4,
          roundId: 2,
          viewed: {9},
          nets: const {15: -15},
          label: '百家乐4台',
        );
        expect(visible?.content.verdict, '输额');
        expect(visible?.content.amount, '-15');

        await tester.pump(const Duration(seconds: 4));
        expect(visible?.content.amount, '-15');

        await tester.pump(const Duration(seconds: 1));
        expect(visible, isNull);
      },
    );

    testWidgets(
      'leaving the timer running keeps the notice until five seconds',
      (tester) async {
        accept(deskId: 2, roundId: 1, viewed: {3});
        final shown = visible;
        await tester.pump(const Duration(seconds: 4));
        expect(visible, same(shown));
        await tester.pump(const Duration(seconds: 1));
        expect(visible, isNull);
      },
    );

    test('label uses the desk name with desk_no fallback', () {
      expect(
        formatCrossDeskDeskLabel({
          'desk_no': 2,
          'name': '2号',
          'game': {'name': '百家乐'},
        }),
        '2号',
      );
      expect(
        formatCrossDeskDeskLabel({
          'name': 'A3',
          'game': {'name': '百家乐'},
        }),
        'A3',
      );
      expect(
        formatCrossDeskDeskLabel({
          'desk_no': '百家乐2',
          'game': {'name': '百家乐'},
        }),
        '百家乐2',
      );
      final win = crossDeskBarContent('百家乐2台', 47.5);
      expect(win.verdict, '赢额');
      expect(win.amount, '47.5');
      expect(win.amountTone, 'win');
      final loss = crossDeskBarContent('百家乐3台', -50);
      expect(loss.verdict, '输额');
      expect(loss.amount, '-50');
      expect(loss.amountTone, 'loss');
      final zero = crossDeskBarContent('百家乐4台', 0);
      expect(zero.verdict, isNull);
      expect(zero.amount, '0');
      expect(zero.amountTone, 'zero');
    });
  });

  group('confirmed stake book', () {
    test('desks keep independent amounts and zero removes the mark', () {
      final book = DeskConfirmedStakeBook();
      final desk2 = book.open(2);
      final desk3 = book.open(3);
      expect(book.apply(2, 100, desk2), isTrue);
      expect(book.apply(3, 50, desk3), isTrue);
      expect(book.amounts[2], 100);
      expect(book.amounts[3], 50);

      final cancel = book.open(2);
      expect(book.apply(2, 0, cancel), isTrue);
      expect(book.amounts.containsKey(2), isFalse);
      expect(book.amounts[3], 50);
    });

    test('an older response cannot overwrite a newer desk state', () {
      final book = DeskConfirmedStakeBook();
      final first = book.open(2);
      final second = book.open(2);
      expect(book.apply(2, 100, second), isTrue);
      expect(book.apply(2, 0, first), isFalse);
      expect(book.amounts[2], 100);
    });

    test('a failed request lets the previous read land', () {
      final book = DeskConfirmedStakeBook();
      final load = book.open(2);
      final bet = book.open(2);
      book.abandon(2, bet);
      expect(book.apply(2, 80, load), isTrue);
      expect(book.amounts[2], 80);
    });

    test('betting start and finish-session clear only that desk', () {
      final book = DeskConfirmedStakeBook();
      book.apply(2, 100, book.open(2));
      book.apply(3, 40, book.open(3));
      expect(book.clear(2), isTrue);
      expect(book.amounts.containsKey(2), isFalse);
      expect(book.amounts[3], 40);

      final stale = book.open(3);
      expect(book.clear(3), isTrue);
      expect(book.apply(3, 40, stale), isFalse);
      expect(book.amounts.containsKey(3), isFalse);
      expect(book.amounts.containsKey(2), isFalse);
    });

    test(
      'a reconnect read replaces a stale mark and ignores an older ticket',
      () {
        final book = DeskConfirmedStakeBook();
        book.apply(2, 100, book.open(2));
        final staleRefresh = book.open(2);
        final fresh = book.open(2);
        expect(book.apply(2, 0, fresh), isTrue);
        expect(book.apply(2, 100, staleRefresh), isFalse);
        expect(book.amounts.containsKey(2), isFalse);
      },
    );
  });

  testWidgets('overlay draws the signed notice and does not take hits', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  key: const ValueKey('under-announcement'),
                  onTap: () => tapped = true,
                  child: const ColoredBox(color: Color(0xFF112233)),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: CrossDeskResultBar(
                  content: crossDeskBarContent('百家乐2台', 47.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    const winNotice = '百家乐2台 赢额 47.5';
    expect(find.text(winNotice), findsOneWidget);
    expect(
      tester.widget<Text>(find.text(winNotice)).style?.color,
      crossDeskWinInk,
    );
    final band = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('cross-desk-announcement')),
    );
    expect(band.decoration, crossDeskBarDecoration);
    expect(
      find.byKey(const ValueKey('cross-desk-announcement')),
      findsOneWidget,
    );
    expect(find.byType(ClipPath), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CrossDeskResultBar(content: crossDeskBarContent('百家乐3台', -50)),
        ),
      ),
    );
    const lossNotice = '百家乐3台 输额 -50';
    expect(find.text(lossNotice), findsOneWidget);
    expect(
      tester.widget<Text>(find.text(lossNotice)).style?.color,
      crossDeskLossInk,
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 280,
              child: CrossDeskResultBar(
                content: CrossDeskBarContent(
                  deskLabel: '百家乐2台',
                  verdict: '赢额',
                  amount: '47.5',
                  amountTone: 'win',
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text(winNotice), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  key: const ValueKey('under-announcement'),
                  onTap: () => tapped = true,
                  child: const ColoredBox(color: Color(0xFF112233)),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: CrossDeskResultBar(
                  content: crossDeskBarContent('百家乐2台', 47.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('under-announcement')));
    expect(tapped, isTrue);
  });
}
