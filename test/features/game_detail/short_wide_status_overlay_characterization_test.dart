import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/detail_layout_breakpoints.dart';
import 'package:newsworld/features/game_detail/detail_portrait_layout.dart';
import 'package:newsworld/features/game_detail/detail_status_notice.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_roadmap_panel.dart';

import 'detail_characterization_harness.dart';

const _shortWideSizes = <Size>[
  Size(800, 360),
  Size(844, 390),
  Size(873, 393),
  Size(915, 412),
];

const _portraitControls = <Size>[
  Size(390, 844),
  Size(393, 873),
  Size(720, 1104.8),
];

const _landscapeTabletControls = <Size>[Size(1024, 600), Size(1104.8, 720)];

void main() {
  for (final size in _shortWideSizes) {
    testWidgets(
      'assembled ${size.width}x${size.height} keeps the portrait planner and unclipped 等待发牌',
      (tester) async {
        await _openLoadedDeskAt(tester, size);

        expect(
          detailDeviceCategory(width: size.width, height: size.height),
          DetailDeviceCategory.largeMobile,
        );
        expect(
          find.byKey(const ValueKey('detail-landscape-betting')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('detail-portrait-scroll-fallback')),
          findsOneWidget,
        );
        expect(
          tester.getSize(find.byKey(const ValueKey('detail-portrait-roadmap'))),
          Size(size.width, 150),
        );

        _expectVisibleWaitingPhrase(tester);
        _expectShortBoardKeepsReferenceFont(tester, boardWidth: size.width);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(
          find.byKey(const ValueKey('detail-portrait-betting')),
        );
        await tester.pump();
        expect(
          find.byKey(const ValueKey('detail-portrait-betting')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('baccarat-betting-board')), findsOneWidget);

        await tester.ensureVisible(
          find.byKey(const ValueKey('detail-portrait-roadmap')),
        );
        await tester.pump();
        expect(
          find.byKey(const ValueKey('detail-portrait-roadmap')),
          findsOneWidget,
        );
        _expectVisibleWaitingPhrase(tester);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('isolated 150 px roadmap slot shows an unclipped 等待发牌 phrase', (
    tester,
  ) async {
    await _pumpIsolatedRoadmap(
      tester,
      width: 844,
      height: 150,
      statusText: '等待发牌',
    );

    _expectVisibleWaitingPhrase(tester);
    _expectShortBoardKeepsReferenceFont(tester, boardWidth: 844);
    expect(
      tester.getSize(find.byType(BaccaratRoadmapPanel)),
      const Size(844, 150),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('isolated 150 px roadmap slot stays overflow-free without a phrase', (
    tester,
  ) async {
    await _pumpIsolatedRoadmap(tester, width: 844, height: 150);

    expect(find.text('等待发牌'), findsNothing);
    expect(find.byKey(const ValueKey('roadmap-page')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'assembled 844x390 clears 等待发牌 after the existing hold and stays overflow-free',
    (tester) async {
      await _openLoadedDeskAt(tester, const Size(844, 390));
      expect(find.text('等待发牌'), findsOneWidget);

      await tester.pump(detailStatusPhraseHold + const Duration(milliseconds: 50));

      expect(find.text('等待发牌'), findsNothing);
      expect(
        tester.getSize(find.byKey(const ValueKey('detail-portrait-roadmap'))).height,
        150,
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in _portraitControls) {
    testWidgets(
      'portrait control ${size.width}x${size.height} keeps existing layout and status metrics',
      (tester) async {
        await _openLoadedDeskAt(tester, size);

        expect(
          find.byKey(const ValueKey('detail-portrait-scroll-fallback')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('detail-landscape-betting')),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('detail-portrait-video')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('detail-portrait-betting')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('detail-portrait-roadmap')),
          findsOneWidget,
        );

        final layout = detailPortraitLayout(
          width: size.width,
          availableHeight: size.height,
        );
        expect(layout.needsScroll, isFalse);
        expect(
          tester.getSize(find.byKey(const ValueKey('detail-portrait-video'))).height,
          closeTo(layout.videoHeight, 0.6),
        );
        expect(
          tester
              .getSize(find.byKey(const ValueKey('detail-portrait-betting')))
              .height,
          closeTo(layout.bettingHeight, 0.6),
        );
        expect(
          tester
              .getSize(find.byKey(const ValueKey('detail-portrait-roadmap')))
              .height,
          closeTo(layout.roadmapHeight, 0.6),
        );

        _expectVisibleWaitingPhrase(tester);
        _expectUnfittedStatusMetrics(tester, boardWidth: size.width);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final size in _landscapeTabletControls) {
    testWidgets(
      'landscape tablet control ${size.width}x${size.height} keeps the split layout and status metrics',
      (tester) async {
        await _openLoadedDeskAt(tester, size);

        expect(
          detailDeviceCategory(width: size.width, height: size.height),
          DetailDeviceCategory.landscapeTablet,
        );
        expect(
          find.byKey(const ValueKey('detail-portrait-scroll-fallback')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('detail-landscape-betting')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('detail-landscape-roadmap')),
          findsOneWidget,
        );

        final roadmapSize = tester.getSize(
          find.byKey(const ValueKey('detail-landscape-roadmap')),
        );
        _expectVisibleWaitingPhrase(tester);
        _expectUnfittedStatusMetrics(tester, boardWidth: roadmapSize.width);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

Future<void> _openLoadedDeskAt(WidgetTester tester, Size size) async {
  await openDetailChar(tester, deskId: 4);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  expect(find.text('A1'), findsOneWidget);
}

Future<void> _pumpIsolatedRoadmap(
  WidgetTester tester, {
  required double width,
  required double height,
  String? statusText,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            height: height,
            child: BaccaratRoadmapPanel(
              results: const [],
              statusText: statusText,
              initialPage: 1,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void _expectVisibleWaitingPhrase(WidgetTester tester) {
  final phrase = find.text('等待发牌');
  expect(phrase, findsOneWidget);
  final text = tester.widget<Text>(phrase);
  expect(text.style?.color, detailRepeatNoticeColor);
  expect(text.style?.fontSize, greaterThanOrEqualTo(16));
  expect(text.overflow, isNot(TextOverflow.ellipsis));
  expect(text.overflow, isNot(TextOverflow.clip));
  expect(text.softWrap, isTrue);

  final phraseRect = tester.getRect(phrase);
  final bandRect = tester.getRect(
    find.ancestor(of: phrase, matching: find.byType(DecoratedBox)).first,
  );
  final boardRect = tester.getRect(find.byKey(const ValueKey('roadmap-page')));

  expect(phraseRect.height, greaterThan(12));
  expect(phraseRect.width, greaterThan(40));
  expect(bandRect.height, lessThanOrEqualTo(boardRect.height + 0.5));
  expect(bandRect.top, greaterThanOrEqualTo(boardRect.top - 0.5));
  expect(bandRect.bottom, lessThanOrEqualTo(boardRect.bottom + 0.5));
  expect(phraseRect.top, greaterThanOrEqualTo(boardRect.top - 0.5));
  expect(phraseRect.bottom, lessThanOrEqualTo(boardRect.bottom + 0.5));
  expect(bandRect.center.dy, closeTo(boardRect.center.dy, 1.5));
}

void _expectShortBoardKeepsReferenceFont(
  WidgetTester tester, {
  required double boardWidth,
}) {
  final reference = detailRoadStatusNoticeMetrics(boardWidth);
  final phrase = find.text('等待发牌');
  expect(
    tester.widget<Text>(phrase).style?.fontSize,
    closeTo(reference.fontSize, 0.01),
  );
  final band = tester.widget<DetailStatusNoticeBand>(
    find.byType(DetailStatusNoticeBand),
  );
  expect(
    band.metrics!.verticalPadding,
    lessThan(reference.verticalPadding),
  );
  expect(
    tester.getSize(
      find.ancestor(of: phrase, matching: find.byType(DecoratedBox)).first,
    ).height,
    lessThanOrEqualTo(
      tester.getSize(find.byKey(const ValueKey('roadmap-page'))).height + 0.5,
    ),
  );
}

void _expectUnfittedStatusMetrics(
  WidgetTester tester, {
  required double boardWidth,
}) {
  final metrics = detailRoadStatusNoticeMetrics(boardWidth);
  final phrase = find.text('等待发牌');
  expect(tester.widget<Text>(phrase).style?.fontSize, closeTo(metrics.fontSize, 0.01));
  final band = tester.widget<DetailStatusNoticeBand>(
    find.byType(DetailStatusNoticeBand),
  );
  expect(band.metrics?.verticalPadding, closeTo(metrics.verticalPadding, 0.01));
  expect(
    band.metrics?.horizontalPadding,
    closeTo(metrics.horizontalPadding, 0.01),
  );
}
