import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/card_images.dart';
import 'package:newsworld/features/game_detail/widgets/live_card_overlay.dart';
import 'package:newsworld/features/lobby/realtime/live_table_events.dart';

void main() {
  testWidgets('baccarat cards fit within a short, wide dealing area', (
    tester,
  ) async {
    const areaSize = Size(720, 180);
    await tester.pumpWidget(
      _board(
        DeskCardSnapshot.fromDeal(4, {
          'cards': {
            'player': {'p1': 'S7', 'p2': 'S2', 'p3': 'SA'},
            'banker': {'b1': 'HQ', 'b2': 'H9', 'b3': 'D3'},
          },
        }),
        longhu: false,
        size: areaSize,
      ),
    );
    await tester.pump(cardRevealDelay);
    await tester.pump(const Duration(milliseconds: 300));

    final area = tester.getRect(find.byKey(const ValueKey('test-card-board')));
    for (final slot in const ['p1', 'p2', 'p3', 'b1', 'b2', 'b3']) {
      final rect = tester.getRect(find.byKey(ValueKey('card-$slot')));
      expect(rect.left, greaterThanOrEqualTo(area.left));
      expect(rect.right, lessThanOrEqualTo(area.right));
      expect(rect.top, greaterThanOrEqualTo(area.top));
      expect(rect.bottom, lessThanOrEqualTo(area.bottom));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('baccarat keeps dealt slots only and turns the third card', (
    tester,
  ) async {
    await tester.pumpWidget(_board(null, longhu: false));
    expect(find.byKey(const ValueKey('card-p1')), findsNothing);

    await tester.pumpWidget(
      _board(
        DeskCardSnapshot.fromDeal(4, {
          'cards': {
            'player': {'p1': 'S1', 'p2': null, 'p3': 'SA'},
            'banker': {'b1': 'ZZ', 'b2': null, 'b3': 'D3'},
          },
        }),
        longhu: false,
      ),
    );
    expect(_asset(tester, 'p1'), cardBackAsset);
    expect(find.byKey(const ValueKey('card-p2')), findsNothing);
    expect(find.byKey(const ValueKey('card-b2')), findsNothing);
    expect(find.byKey(const ValueKey('card-p3-rotated')), findsOneWidget);
    await tester.pump(cardRevealDelay);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_asset(tester, 'p1'), 'assets/images/cards/S1.jpg');
    expect(_asset(tester, 'p3'), 'assets/images/cards/S1.jpg');
    expect(_asset(tester, 'b1'), cardBackAsset);
    expect(_asset(tester, 'b3'), 'assets/images/cards/D3.jpg');
    expect(find.byKey(const ValueKey('card-dragon')), findsNothing);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('card-p1'))).dx,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('card-b1'))).dx),
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('card-p3'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('card-p1'))).dy),
    );

    await tester.pumpWidget(
      _board(
        DeskCardSnapshot.fromDeal(6, {'dragon': 'HK', 'tiger': null}),
        longhu: true,
      ),
    );
    expect(find.byKey(const ValueKey('card-p1')), findsNothing);
    expect(find.byKey(const ValueKey('card-tiger')), findsNothing);
    await tester.pump(cardRevealDelay);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_asset(tester, 'dragon'), 'assets/images/cards/HK.jpg');

    await tester.pumpWidget(
      _board(
        DeskCardSnapshot.fromDeal(4, {
          'cards': {
            'player': {'p1': 'S1'},
            'banker': {},
          },
        }),
        longhu: true,
      ),
    );
    expect(find.byKey(const ValueKey('card-p1')), findsNothing);
    expect(find.byKey(const ValueKey('card-dragon')), findsNothing);
  });

  testWidgets('four face-up baccarat cards stay on their own side', (
    tester,
  ) async {
    await tester.pumpWidget(
      _board(
        DeskCardSnapshot.fromDeal(4, {
          'cards': {
            'player': {'p1': 'S7', 'p2': 'S2', 'p3': null},
            'banker': {'b1': 'HQ', 'b2': 'H9', 'b3': null},
          },
        }),
        longhu: false,
      ),
    );
    await tester.pump(cardRevealDelay);
    await tester.pump(const Duration(milliseconds: 300));

    expect(_asset(tester, 'p1'), 'assets/images/cards/S7.jpg');
    expect(_asset(tester, 'p2'), 'assets/images/cards/S2.jpg');
    expect(_asset(tester, 'b1'), 'assets/images/cards/HQ.jpg');
    expect(_asset(tester, 'b2'), 'assets/images/cards/H9.jpg');
    expect(find.byKey(const ValueKey('card-p3')), findsNothing);
    expect(find.byKey(const ValueKey('card-b3')), findsNothing);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('card-p2'))).dx,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('card-b1'))).dx),
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('card-p1'))).dx,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('card-p2'))).dx),
    );
  });

  testWidgets('baccarat bottom pair size is permanent with or without 3rd', (
    tester,
  ) async {
    const areaSize = Size(390, 195);
    final sectionCardHeight = areaSize.height * 0.5 - 2.5;

    Future<({double height, double bottomGap})> pumpHand({
      required bool withThird,
    }) async {
      await tester.pumpWidget(
        _board(
          DeskCardSnapshot.fromDeal(4, {
            'cards': {
              'player': {
                'p1': 'C7',
                'p2': 'D3',
                if (withThird) 'p3': 'D5',
              },
              'banker': {'b1': 'DA', 'b2': 'SA', 'b3': null},
            },
          }),
          longhu: false,
          size: areaSize,
        ),
      );
      await tester.pump(cardRevealDelay);
      await tester.pump(const Duration(milliseconds: 300));
      final area = tester.getRect(find.byKey(const ValueKey('test-card-board')));
      final p1 = tester.getRect(find.byKey(const ValueKey('card-p1')));
      return (height: p1.height, bottomGap: area.bottom - p1.bottom);
    }

    final withoutThird = await pumpHand(withThird: false);
    expect(withoutThird.bottomGap, closeTo(2.5, 3));
    expect(withoutThird.height, closeTo(sectionCardHeight, 3));

    final withThird = await pumpHand(withThird: true);
    expect(withThird.bottomGap, closeTo(2.5, 3));
    expect(withThird.height, closeTo(sectionCardHeight, 3));
    expect(withThird.height, closeTo(withoutThird.height, 1));

    final area = tester.getRect(find.byKey(const ValueKey('test-card-board')));
    final p1 = tester.getRect(find.byKey(const ValueKey('card-p1')));
    final p3Rotated =
        tester.getRect(find.byKey(const ValueKey('card-p3-rotated')));
    final tag = tester.getRect(find.text('闲'));
    expect(p3Rotated.top - area.top, closeTo(0, 2));
    expect(p1.top - tag.bottom, closeTo(5, 3));
    expect(tag.top - p3Rotated.bottom, greaterThanOrEqualTo(4));
  });

  testWidgets('baccarat two-card hands keep a clear center gap', (tester) async {
    const areaSize = Size(390, 180);
    await tester.pumpWidget(
      _board(
        DeskCardSnapshot.fromDeal(4, {
          'cards': {
            'player': {'p1': 'S4', 'p2': 'C8', 'p3': null},
            'banker': {'b1': 'C9', 'b2': 'H9', 'b3': null},
          },
        }),
        longhu: false,
        size: areaSize,
      ),
    );
    await tester.pump(cardRevealDelay);
    await tester.pump(const Duration(milliseconds: 300));

    final p2 = tester.getRect(find.byKey(const ValueKey('card-p2')));
    final b1 = tester.getRect(find.byKey(const ValueKey('card-b1')));
    expect(b1.left - p2.right, greaterThan(8));
  });
}

Widget _board(
  DeskCardSnapshot? snapshot, {
  required bool longhu,
  Size size = const Size(360, 180),
}) {
  return MaterialApp(
    home: Center(
      child: SizedBox(
        key: const ValueKey('test-card-board'),
        width: size.width,
        height: size.height,
        child: LiveCardOverlay(snapshot: snapshot, longhu: longhu),
      ),
    ),
  );
}

String _asset(WidgetTester tester, String slot) {
  final image = tester.widget<Image>(
    find.byKey(ValueKey<String>('card-$slot')),
  );
  return (image.image as AssetImage).assetName;
}
