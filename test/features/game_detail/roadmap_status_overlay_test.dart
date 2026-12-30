import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/detail_status_notice.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_roadmap_panel.dart';

void main() {
  testWidgets('status overlay wraps on mobile and preserves tablet width', (
    tester,
  ) async {
    const sizes = [
      Size(360, 800),
      Size(390, 844),
      Size(430, 932),
      Size(1800, 2880),
    ];
    const message = '移动设备上显示的动态消息需要完整换行并且不能被裁切';

    for (final size in sizes) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: size.width,
                child: const BaccaratRoadmapPanel(
                  results: [],
                  statusText: message,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final phrase = find.text(message);
      final bandFinder = find
          .ancestor(of: phrase, matching: find.byType(DecoratedBox))
          .first;
      final band = tester.getRect(bandFinder);
      final roadmap = tester.getRect(
        find.byKey(const ValueKey('roadmap-page')),
      );
      final compact = size.width < 600;
      final text = tester.widget<Text>(phrase);

      expect(band.width, lessThan(roadmap.width));
      expect(text.softWrap, isTrue);
      expect(tester.getRect(phrase).center.dy, closeTo(roadmap.center.dy, 1));
      final decoration =
          tester.widget<DecoratedBox>(bandFinder).decoration as BoxDecoration;
      expect(decoration.gradient, isNotNull);
      expect(decoration.borderRadius, BorderRadius.circular(6));
      if (compact) {
        expect(text.style?.fontSize, inInclusiveRange(16, 20));
        expect(tester.getSize(phrase).height, greaterThan(30));
      } else {
        expect(text.style?.fontSize, 32);
      }
      expect(tester.takeException(), isNull);

      if (size.width == 360) {
        await tester.tapAt(band.center);
        await tester.pump();
        expect(find.byKey(const ValueKey('marker-road')), findsOneWidget);
        expect(find.text(message), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }

    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('trial stamp is responsive and matches the faded reference', (
    tester,
  ) async {
    const sizes = [Size(390, 844), Size(720, 1152)];
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final fontSizes = <double>[];
    for (final size in sizes) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: size.width,
                child: const BaccaratRoadmapPanel(results: [], stamp: '试玩中'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final stamp = find.text('试玩中');
      final stampRect = tester.getRect(stamp);
      final roadmapRect = tester.getRect(
        find.byKey(const ValueKey('roadmap-page')),
      );
      final stampStyle = tester.widget<Text>(stamp).style!;
      final stampDecoration =
          tester
                  .widget<DecoratedBox>(
                    find
                        .ancestor(
                          of: stamp,
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      fontSizes.add(stampStyle.fontSize!);

      // Page 3 (default) stamps the right-hand stack only.
      expect(stampRect.center.dx, greaterThan(roadmapRect.center.dx + 8));
      expect(stampStyle.color, detailTrialStampColor);
      expect(stampStyle.color!.a, lessThan(1));
      expect(stampStyle.fontWeight, FontWeight.w600);
      expect(stampStyle.fontSize, inInclusiveRange(18, 90));
      expect(stampDecoration.border!.top.color, detailTrialStampColor);
      expect(stampDecoration.border!.top.width, inInclusiveRange(1.1, 3));
      expect(tester.takeException(), isNull);
    }

    expect(fontSizes[1], greaterThan(fontSizes[0]));
  });

  testWidgets(
    'start-betting band matches the reference and passes taps through',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(768, 1280));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 768,
                child: BaccaratRoadmapPanel(results: [], statusText: '开始押注'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final phrase = find.text('开始押注');
      final bandFinder = find
          .ancestor(of: phrase, matching: find.byType(DecoratedBox))
          .first;
      final gridFinder = find
          .ancestor(of: phrase, matching: find.byType(Stack))
          .first;
      final band = tester.getRect(bandFinder);
      final grid = tester.getRect(gridFinder);
      expect(band.center.dy, closeTo(grid.center.dy, 1));
      expect(
        tester.widget<Text>(phrase).style?.color,
        detailStatusStartPhraseColor,
      );

      expect(find.byKey(const ValueKey('marker-road')), findsNothing);
      await tester.tapAt(band.center);
      await tester.pump();
      expect(find.byKey(const ValueKey('marker-road')), findsOneWidget);
      expect(find.text('开始押注'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('dealing phrase and color remain state-driven', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 768,
            child: BaccaratRoadmapPanel(results: [], statusText: '停止下注'),
          ),
        ),
      ),
    );

    final phrase = find.text('停止下注');
    expect(phrase, findsOneWidget);
    expect(tester.widget<Text>(phrase).style?.color, detailStatusPhraseColor);
  });

  testWidgets('waiting-to-deal overlay keeps its status text color', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 768,
            child: BaccaratRoadmapPanel(results: [], statusText: '等待发牌'),
          ),
        ),
      ),
    );

    expect(
      tester.widget<Text>(find.text('等待发牌')).style?.color,
      Colors.white,
    );
  });
}
