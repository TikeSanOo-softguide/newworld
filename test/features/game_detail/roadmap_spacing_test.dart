import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_roadmap_panel.dart';
import 'package:newsworld/features/lobby/models/lobby_round_result.dart';
import 'package:newsworld/features/lobby/roadmap/roadmap_metrics.dart';
import 'package:newsworld/features/lobby/roadmap/roadmap_painter.dart';

void main() {
  testWidgets(
    'three roadmap pages fit required portrait and landscape tablet sizes',
    (tester) async {
      const sizes = [
        Size(600, 960),
        Size(768, 1024),
        Size(834, 1194),
        Size(1024, 1366),
        Size(1280, 800),
        Size(1366, 1024),
        Size(1024, 768),
      ];
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final size in sizes) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        for (var page = 0; page < 3; page++) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SizedBox(
                  width: size.width,
                  height: size.height,
                  child: BaccaratRoadmapPanel(
                    results: const [],
                    initialPage: page,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          final pageRect = tester.getRect(
            find.byKey(const ValueKey('roadmap-page')),
          );
          final footerRect = tester.getRect(
            find.byKey(const ValueKey('roadmap-statistics-footer')),
          );
          expect(pageRect.left, greaterThanOrEqualTo(0));
          expect(pageRect.right, lessThanOrEqualTo(size.width + 0.5));
          expect(footerRect.top, greaterThanOrEqualTo(pageRect.top - 0.5));
          expect(footerRect.bottom, lessThanOrEqualTo(size.height + 0.5));
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  testWidgets('roadmap design uses inset beads, top odds label, and slash', (
    tester,
  ) async {
    const sizes = [Size(390, 844), Size(844, 700)];
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final results = List.generate(
      31,
      (index) => LobbyRoundResult(
        deskId: 4,
        roundId: index + 1,
        key: index.isEven ? 'banker' : 'player',
      ),
    );

    for (final size in sizes) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BaccaratRoadmapPanel(results: results, initialPage: 1),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final beadGrid = tester.widget<RoadmapGridView>(
        find.byKey(const ValueKey('road-grid-marker')),
      );
      expect(beadGrid.markerScale, detailBeadMarkerScale);
      final beadPainter =
          tester
                  .widget<CustomPaint>(
                    find.descendant(
                      of: find.byKey(const ValueKey('road-grid-marker')),
                      matching: find.byType(CustomPaint),
                    ),
                  )
                  .painter!
              as RoadmapGridPainter;
      expect(
        beadPainter.cellWidth *
            (1 -
                beadPlateMarkerDiameterOverCell * beadPainter.markerScale +
                2 * roadmapMarkerInsetOverCell),
        closeTo(beadPainter.cellWidth * 0.22, 0.01),
      );

      expect(
        find.byKey(const ValueKey('roadmap-explanation-rail')),
        findsOneWidget,
      );
      expect(find.text('赔率说明'), findsNothing);
      expect(find.text('赔\n率\n说\n明'), findsNothing);

      final footer = tester.widget<Container>(
        find.byKey(const ValueKey('roadmap-statistics-footer')),
      );
      final footerBorder =
          (footer.decoration! as BoxDecoration).border! as Border;
      expect(footerBorder.top.width, detailRoadFooterBorderWidth);
      expect(footerBorder.top.color, detailRoadFooterBorderColor);
      expect(footerBorder.right.width, detailRoadFooterBorderWidth);
      expect(footerBorder.bottom.width, detailRoadFooterBorderWidth);
      expect(footerBorder.left.width, detailRoadFooterBorderWidth);
      final footerRect = tester.getRect(
        find.byKey(const ValueKey('roadmap-statistics-footer')),
      );
      final footerTopGapRect = tester.getRect(
        find.byKey(const ValueKey('roadmap-footer-top-gap')),
      );
      final footerBottomGapRect = tester.getRect(
        find.byKey(const ValueKey('roadmap-footer-bottom-gap')),
      );
      expect(footerTopGapRect.bottom, closeTo(footerRect.top, 0.5));
      expect(footerTopGapRect.height, greaterThanOrEqualTo(1.5));
      expect(footerBottomGapRect.top, closeTo(footerRect.bottom, 0.5));
      expect(
        footerBottomGapRect.height,
        greaterThanOrEqualTo(footerTopGapRect.height - 0.5),
      );
      expect(
        footerBottomGapRect.height - footerTopGapRect.height,
        lessThanOrEqualTo(1.2),
      );
      expect(footerBottomGapRect.height, lessThan(footerRect.height));
      final pageRect = tester.getRect(
        find.byKey(const ValueKey('roadmap-page')),
      );
      // Page 1 boards pin under the chips (top of the road slot).
      expect(footerRect.top - pageRect.bottom, greaterThan(0));
      final markerCardTop = tester
          .getRect(find.byKey(const ValueKey('marker-road')))
          .top;
      expect(markerCardTop, closeTo(pageRect.top, 1.0));
      expect(footerTopGapRect.height, greaterThanOrEqualTo(1.5));
      for (final label in const ['庄', '闲', '和', '庄对', '闲对']) {
        final stat = tester.widget<RichText>(
          find.textContaining('$label: ', findRichText: true).first,
        );
        expect(stat.text.toPlainText(), startsWith('$label: '));
        expect(stat.text.style?.fontWeight, FontWeight.w400);
        expect(stat.text.style?.fontSize, inInclusiveRange(11, 18));
      }
      for (final label in const ['庄问路', '闲问路']) {
        final slash = tester.widget<Transform>(
          find.descendant(
            of: find.byKey(ValueKey('ask-slash-$label')),
            matching: find.byType(Transform),
          ),
        );
        expect(_rotationAngle(slash.transform), closeTo(-math.pi / 4, 0.001));
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'roadmap margins and gutters adapt on mobile and preserve tablet spacing',
    (tester) async {
      const viewports = [
        (logical: Size(360, 800), pixelRatio: 2.75),
        (logical: Size(390, 844), pixelRatio: 2.75),
        (logical: Size(430, 932), pixelRatio: 2.75),
        (logical: Size(844, 390), pixelRatio: 2.75),
        (logical: Size(720, 1152), pixelRatio: 2.5),
        (logical: Size(1152, 720), pixelRatio: 2.5),
      ];
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final viewport in viewports) {
        final size = viewport.logical;
        final pixelRatio = viewport.pixelRatio;
        tester.view.devicePixelRatio = pixelRatio;
        tester.view.physicalSize = Size(
          size.width * pixelRatio,
          size.height * pixelRatio,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BaccaratRoadmapPanel(
                key: ValueKey('roadmap-${size.width}'),
                results: const [],
              ),
            ),
          ),
        );
        await tester.pump();

        final contentFinder = find.byKey(ValueKey('roadmap-${size.width}'));
        final contentRect = tester.getRect(contentFinder);
        expect(contentRect.left, closeTo(0, 0.1));
        expect(contentRect.right, closeTo(size.width, 0.1));
        final boardFinder = find
            .ancestor(
              of: find.byKey(const ValueKey('roadmap-page')),
              matching: find.byType(Container),
            )
            .last;
        expect(tester.widget<Container>(boardFinder).color, listRoadBoardColor);

        const page1Margin = detailRoadBoardMargin;
        const listMargin = detailRoadBoardMargin;
        final pageFinder = find.byKey(const ValueKey('roadmap-page'));

        var pageRect = tester.getRect(pageFinder);
        var markerRect = tester.getRect(
          find.byKey(const ValueKey('road-grid-marker')),
        );
        var bigRect = tester.getRect(
          find.byKey(const ValueKey('road-grid-big')),
        );
        final listCell =
            (pageRect.width - listMargin * 4) /
            (beadPlateColumns +
                bigRoadColumns / 2 +
                detailListBoardGapOverBeadCell);
        const sectionGapFactor = detailListSectionGapOverBeadCell;
        final listBigEyeRect = tester.getRect(
          find.byKey(const ValueKey('road-grid-bigEye')),
        );
        _expectMainMargins(
          markerRect,
          bigRect,
          pageRect,
          listCell,
          listMargin,
          detailListBoardGapOverBeadCell,
        );
        expect(markerRect.top - pageRect.top, closeTo(listMargin, 0.5));
        // Page 3 keeps the reference ratio and shrinks only to avoid clipping.
        final listProbe = const RoadmapBoardSpacing(
          marginOverBeadCell: detailListBoardMarginOverBeadCell,
          boardGapOverBeadCell: detailListBoardGapOverBeadCell,
          sectionGapOverBeadCell: detailListSectionGapOverBeadCell,
          beadCellHeightOverWidth: detailRoadCellHeightOverWidth,
          fixedMargin: detailRoadBoardMargin,
        );
        final listBead = listProbe.beadCellWidth(pageRect.width);
        final fittedListMargin = listProbe.margin(listBead);
        final listHow = detailFittedRoadHeightOverWidth(
          cell: listBead,
          rows: beadPlateRows,
          fixedHeight: fittedListMargin * 2,
          maxHeight: pageRect.height,
        );
        final listBoardHeight = RoadmapBoardSpacing(
          marginOverBeadCell: detailListBoardMarginOverBeadCell,
          boardGapOverBeadCell: detailListBoardGapOverBeadCell,
          sectionGapOverBeadCell: detailListSectionGapOverBeadCell,
          beadCellHeightOverWidth: listHow,
          fixedMargin: detailRoadBoardMargin,
        ).height(pageRect.width);
        expect(
          markerRect.bottom - pageRect.top,
          closeTo(listBoardHeight - listMargin, 1.0),
        );
        expect(
          listBigEyeRect.top - bigRect.bottom,
          closeTo(listCell * sectionGapFactor, 0.5),
        );

        await tester.tap(pageFinder);
        await tester.pump();
        pageRect = tester.getRect(pageFinder);
        markerRect = tester.getRect(
          find.byKey(const ValueKey('road-grid-marker')),
        );
        bigRect = tester.getRect(find.byKey(const ValueKey('road-grid-big')));
        final markerCardRect = tester.getRect(
          find.byKey(const ValueKey('marker-road')),
        );
        final bigCardRect = tester.getRect(
          find.byKey(const ValueKey('big-road')),
        );
        final mainGap = pageRect.width * detailMainBoardGapOverWidth;
        final availableWidth = pageRect.width - mainGap;
        final sharedUnits = detailBeadColumns + detailBigColumns;
        final sharedCell = (availableWidth - page1Margin * 4) / sharedUnits;
        final markerCardWidth =
            page1Margin * 2 + sharedCell * detailBeadColumns;
        final bigCardWidth = page1Margin * 2 + sharedCell * detailBigColumns;
        expect(markerCardRect.width, closeTo(markerCardWidth, 1.2));
        expect(bigCardRect.width, closeTo(bigCardWidth, 1.2));
        expect(bigCardRect.left - markerCardRect.right, closeTo(mainGap, 0.5));
        final railRect = tester.getRect(
          find.byKey(const ValueKey('roadmap-explanation-rail')),
        );
        expect(find.text('赔率说明'), findsNothing);
        expect(find.text('赔\n率\n说\n明'), findsNothing);
        final bigCell = sharedCell;
        expect(railRect.width, closeTo(bigCell, 0.5));
        expect(railRect.left - bigRect.right, closeTo(0, 0.5));
        expect(
          pageRect.right - bigRect.right,
          closeTo(bigCell + page1Margin, 0.5),
        );
        expect(markerRect.top - pageRect.top, closeTo(page1Margin, 0.5));
        final rail = tester.widget<ColoredBox>(
          find.byKey(const ValueKey('roadmap-explanation-rail')),
        );
        expect(rail.color, listRoadBoardColor);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('roadmap-explanation-rail')),
            matching: find.byType(Text),
          ),
          findsNothing,
        );
        expect(bigRect.width, closeTo(bigCell * detailBigResultColumns, 0.5));
        final markerCell = sharedCell;
        final markerGrid = tester.widget<RoadmapGridView>(
          find.byKey(const ValueKey('road-grid-marker')),
        );
        final bigGrid = tester.widget<RoadmapGridView>(
          find.byKey(const ValueKey('road-grid-big')),
        );
        expect(
          markerRect.width,
          closeTo(markerCardRect.width - page1Margin * 2, 0.5),
        );
        expect(
          markerRect.height,
          closeTo(markerCell * markerGrid.heightOverWidth! * 6, 0.5),
        );
        expect(
          bigRect.height,
          closeTo(bigCell * bigGrid.heightOverWidth! * 6, 0.5),
        );
        expect(markerGrid.visibleColumns, 6);
        expect(bigGrid.visibleColumns, detailBigResultColumns);
        expect(
          markerGrid.heightOverWidth,
          closeTo(detailRoadCellHeightOverWidth, 0.001),
        );
        expect(bigGrid.heightOverWidth, markerGrid.heightOverWidth);
        expect(markerGrid.ovalMarkers, isTrue);
        expect(bigGrid.ovalMarkers, isTrue);
        expect(markerGrid.markerScale, detailBeadMarkerScale);
        expect(bigGrid.markerScale, detailMainMarkerScale);
        expect(markerGrid.gridLineWidth, 0.85);
        expect(bigGrid.gridLineWidth, 0.75);
        final markerPainter =
            tester
                    .widget<CustomPaint>(
                      find.descendant(
                        of: find.byKey(const ValueKey('road-grid-marker')),
                        matching: find.byType(CustomPaint),
                      ),
                    )
                    .painter!
                as RoadmapGridPainter;
        expect(markerPainter.markerScale, detailBeadMarkerScale);
        expect(
          markerPainter.cellWidth -
              markerPainter.cellWidth *
                  beadPlateMarkerDiameterOverCell *
                  markerPainter.markerScale +
              markerPainter.cellWidth * 2 * roadmapMarkerInsetOverCell,
          closeTo(markerPainter.cellWidth * 0.22, 0.01),
        );
        final bigPainter =
            tester
                    .widget<CustomPaint>(
                      find.descendant(
                        of: find.byKey(const ValueKey('road-grid-big')),
                        matching: find.byType(CustomPaint),
                      ),
                    )
                    .painter!
                as RoadmapGridPainter;
        final bigRingCell = math.min(
          bigPainter.cellWidth,
          bigPainter.cellHeight,
        );
        expect(
          bigRingCell *
              (1 -
                  0.88 * bigPainter.markerScale +
                  2 * roadmapMarkerInsetOverCell),
          greaterThan(bigRingCell * 0.01),
        );
        expect(
          markerPainter.cellHeight,
          closeTo(markerPainter.cellWidth * markerGrid.heightOverWidth!, 0.01),
        );
        final footerRect = tester.getRect(
          find.byKey(const ValueKey('roadmap-statistics-footer')),
        );
        final footerBottomGapRect = tester.getRect(
          find.byKey(const ValueKey('roadmap-footer-bottom-gap')),
        );
        expect(footerBottomGapRect.top, closeTo(footerRect.bottom, 0.5));
        expect(footerBottomGapRect.height, greaterThan(0));
        final footerDecoration =
            tester
                    .widget<Container>(
                      find.byKey(const ValueKey('roadmap-statistics-footer')),
                    )
                    .decoration!
                as BoxDecoration;
        final footerBorder = footerDecoration.border! as Border;
        expect(footerBorder.top.width, detailRoadFooterBorderWidth);
        expect(footerBorder.top.color, detailRoadFooterBorderColor);
        expect(footerBorder.right.width, detailRoadFooterBorderWidth);
        expect(footerBorder.bottom.width, detailRoadFooterBorderWidth);
        expect(footerBorder.left.width, detailRoadFooterBorderWidth);
        expect(
          footerRect.height,
          closeTo(detailRoadFooterHeight(pageRect.width), 1.5),
        );
        expect(footerRect.top - pageRect.bottom, greaterThan(0));
        expect(
          footerRect.left,
          closeTo(tester.getRect(contentFinder).left, 0.5),
        );
        expect(
          footerRect.right,
          closeTo(tester.getRect(contentFinder).right, 0.5),
        );
        final footerPadding =
            tester
                    .widget<Container>(
                      find.byKey(const ValueKey('roadmap-statistics-footer')),
                    )
                    .padding!
                as EdgeInsets;
        final statsGroupRect = tester.getRect(
          find.byKey(const ValueKey('roadmap-statistics-group')),
        );
        final beadCell = RoadmapBoardSpacing.lobbyList.beadCellWidth(
          pageRect.width,
        );
        final footerInnerWidth =
            footerRect.width -
            footerBorder.left.width -
            footerBorder.right.width -
            footerPadding.horizontal;
        expect(
          statsGroupRect.left,
          closeTo(
            footerRect.left +
                footerBorder.left.width +
                footerPadding.left +
                beadCell,
            0.5,
          ),
        );
        expect(
          statsGroupRect.width,
          lessThanOrEqualTo((footerInnerWidth - beadCell) * 0.62 + 0.5),
        );
        final statRects = [
          for (final label in const ['庄', '闲', '和', '庄对', '闲对'])
            tester.getRect(
              find.textContaining('$label: ', findRichText: true).first,
            ),
        ];
        expect(statRects.first.left, closeTo(statsGroupRect.left, 0.5));
        for (var index = 0; index < statRects.length - 1; index++) {
          expect(
            statRects[index + 1].left - statRects[index].right,
            inInclusiveRange(0, 5),
          );
        }
        final lastStatRect = tester.getRect(
          find.textContaining('闲对: ', findRichText: true).first,
        );
        expect(
          statsGroupRect.right - lastStatRect.right,
          inInclusiveRange(0, 5),
        );
        final legendGroupRect = tester.getRect(
          find.byKey(const ValueKey('roadmap-ask-legend-group')),
        );
        expect(legendGroupRect.right, closeTo(bigRect.right, 4.0));
        expect(
          tester
              .widget<RichText>(
                find.textContaining('庄:', findRichText: true).first,
              )
              .text
              .style
              ?.fontSize,
          inInclusiveRange(11, 18),
        );
        expect(
          tester
              .widget<RichText>(
                find.textContaining('庄:', findRichText: true).first,
              )
              .text
              .style
              ?.fontWeight,
          FontWeight.w400,
        );
        for (final road in const ['marker', 'big']) {
          final cardRect = tester.getRect(find.byKey(ValueKey('$road-road')));
          final gridRect = tester.getRect(
            find.byKey(ValueKey('road-grid-$road')),
          );
          final cardWidth = cardRect.width;
          final cell =
              (cardWidth - page1Margin * 2) /
              (road == 'marker' ? detailBeadColumns : detailBigColumns);
          final cardPadding = page1Margin;
          expect(gridRect.left - cardRect.left, closeTo(cardPadding, 0.5));
          expect(
            cardRect.right - gridRect.right,
            closeTo(cardPadding + (road == 'big' ? cell : 0), 0.5),
          );
          expect(gridRect.top - cardRect.top, closeTo(cardPadding, 1.5));
          expect(cardRect.bottom - gridRect.bottom, closeTo(cardPadding, 1.5));
        }

        await tester.tap(pageFinder);
        await tester.pump();
        pageRect = tester.getRect(pageFinder);
        final bigEyeRect = tester.getRect(
          find.byKey(const ValueKey('road-grid-bigEye')),
        );
        final cockroachRect = tester.getRect(
          find.byKey(const ValueKey('road-grid-cockroach')),
        );
        final smallRect = tester.getRect(
          find.byKey(const ValueKey('road-grid-small')),
        );
        expect(find.byKey(const ValueKey('road-grid-secondBig')), findsOneWidget);
        expect(find.text('三星路'), findsWidgets);
        final secondBigRect = tester.getRect(
          find.byKey(const ValueKey('road-grid-secondBig')),
        );
        expect(
          bigEyeRect.left - pageRect.left,
          closeTo(detailRoadBoardMargin, 0.6),
        );
        expect(
          pageRect.right - secondBigRect.right,
          closeTo(detailRoadBoardMargin, 0.8),
        );
        for (final road in const ['bigEye', 'cockroach', 'small', 'secondBig']) {
          final cardRect = tester.getRect(find.byKey(ValueKey('road-$road')));
          final gridRect = tester.getRect(
            find.byKey(ValueKey('road-grid-$road')),
          );
          expect(gridRect.left - cardRect.left, closeTo(0, 0.5));
          expect(cardRect.right - gridRect.right, closeTo(0, 0.5));
          expect(gridRect.top - cardRect.top, closeTo(0, 0.5));
          expect(cardRect.bottom - gridRect.bottom, closeTo(0, 0.5));
        }
        expect(
          cockroachRect.left - bigEyeRect.right,
          closeTo(detailDerivedBoardGap, 0.6),
        );
        expect(
          smallRect.top - bigEyeRect.bottom,
          closeTo(detailDerivedBoardGap, 0.6),
        );
        expect(smallRect.left, closeTo(bigEyeRect.left, 0.6));
        expect(secondBigRect.left, closeTo(cockroachRect.left, 0.6));
        expect(smallRect.width, closeTo(bigEyeRect.width, 0.8));
        expect(cockroachRect.width, closeTo(bigEyeRect.width, 0.8));
        expect(secondBigRect.width, closeTo(bigEyeRect.width, 0.8));
        final derivedGrid = tester.widget<RoadmapGridView>(
          find.byKey(const ValueKey('road-grid-bigEye')),
        );
        expect(derivedGrid.visibleColumns, detailDerivedColumns);
        expect(derivedGrid.subcellGrid, isTrue);
        expect(derivedGrid.ovalMarkers, isTrue);
        expect(derivedGrid.reservedTrailingColumns, 0);
        expect(bigEyeRect.height, closeTo(cockroachRect.height, 1.0));
        final cockroachGrid = tester.widget<RoadmapGridView>(
          find.byKey(const ValueKey('road-grid-cockroach')),
        );
        expect(cockroachGrid.visibleColumns, detailDerivedColumns);
        expect(cockroachGrid.reservedTrailingColumns, 1);
        final smallGrid = tester.widget<RoadmapGridView>(
          find.byKey(const ValueKey('road-grid-small')),
        );
        expect(smallGrid.visibleColumns, detailDerivedColumns);
        expect(smallGrid.reservedTrailingColumns, 0);
        final secondBigGrid = tester.widget<RoadmapGridView>(
          find.byKey(const ValueKey('road-grid-secondBig')),
        );
        expect(secondBigGrid.visibleColumns, detailDerivedColumns * 2);
        expect(secondBigGrid.reservedTrailingColumns, 1);
        expect(tester.takeException(), isNull);
      }
    },
  );
}

double _rotationAngle(Matrix4 transform) =>
    math.atan2(transform.entry(1, 0), transform.entry(0, 0));

void _expectMainMargins(
  Rect marker,
  Rect big,
  Rect page,
  double cell,
  double margin,
  double boardGapFactor,
) {
  expect(marker.left - page.left, closeTo(margin, 0.5));
  expect(
    big.left - marker.right,
    closeTo(margin * 2 + cell * boardGapFactor, 0.5),
  );
}
