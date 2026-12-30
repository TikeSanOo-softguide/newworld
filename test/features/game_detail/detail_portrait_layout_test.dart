import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/baccarat_detail_models.dart';
import 'package:newsworld/features/game_detail/detail_layout_breakpoints.dart';
import 'package:newsworld/features/game_detail/detail_portrait_layout.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_betting_panel.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_roadmap_panel.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_video_panel.dart';
import 'package:newsworld/features/game_detail/widgets/camera_surface.dart';
import 'package:newsworld/features/lobby/models/lobby_round_result.dart';

const _portraitSizes = <Size>[
  Size(320, 568),
  Size(360, 640),
  Size(390, 844),
  Size(430, 932),
  Size(720, 1104.8),
  Size(600, 960),
  Size(768, 1024),
  Size(834, 1194),
  Size(1024, 1366),
  Size(768, 1229),
];

void main() {
  test('device category covers portrait, landscape, and compact viewports', () {
    expect(
      detailDeviceCategory(width: 390, height: 844),
      DetailDeviceCategory.compactMobile,
    );
    expect(
      detailDeviceCategory(width: 600, height: 960),
      DetailDeviceCategory.smallPortraitTablet,
    );
    expect(
      detailDeviceCategory(width: 834, height: 1194),
      DetailDeviceCategory.standardPortraitTablet,
    );
    expect(
      detailDeviceCategory(width: 1024, height: 1366),
      DetailDeviceCategory.largePortraitTablet,
    );
    expect(
      detailDeviceCategory(width: 844, height: 390),
      DetailDeviceCategory.largeMobile,
    );
    expect(
      detailDeviceCategory(width: 1280, height: 800),
      DetailDeviceCategory.landscapeTablet,
    );
  });

  group('detailPortraitLayout', () {
    test('P3 720 viewport uses bottom-up tablet section allocation', () {
      const width = 720.0;
      const usableHeight = 1104.8;
      final layout = detailPortraitLayout(
        width: width,
        availableHeight: usableHeight,
      );

      final boardHeight = detailBettingBoardHeight(
        panelWidth: width,
        availableHeight: detailTabletBettingBoardMaxHeight(width),
      );
      final boardWidth = detailBettingBoardContentWidth(width);
      expect(boardWidth / boardHeight, inInclusiveRange(2.60, 2.90));
      expect(
        boardHeight,
        lessThanOrEqualTo(detailTabletBettingBoardMaxHeight(width) + 0.5),
      );
      expect(layout.bettingHeight, greaterThan(0));
      expect(layout.roadmapHeight, greaterThan(150));
      expect(layout.videoHeight, greaterThan(180));
    });

    test('768x1229 follows the screenshot section proportions', () {
      const width = 768.0;
      const usableHeight = 1153.0;
      final layout = detailPortraitLayout(
        width: width,
        availableHeight: usableHeight,
      );

      expect(layout.needsScroll, isFalse);
      expect(layout.videoHeight, closeTo(usableHeight * 0.3875, 1));
      expect(layout.bettingHeight, closeTo(usableHeight * 0.4033, 1));
      expect(layout.roadmapHeight, closeTo(usableHeight * 0.2091, 1));
      expect(layout.totalHeight, closeTo(usableHeight, 0.5));
    });

    test('short wide constraints request scrolling without invalid clamps', () {
      final layout = detailPortraitLayout(width: 844, availableHeight: 318);

      expect(layout.needsScroll, isTrue);
      expect(layout.videoHeight, greaterThan(0));
      expect(layout.bettingHeight, greaterThan(0));
      expect(layout.roadmapHeight, greaterThan(0));
      expect(layout.totalHeight, greaterThan(318));
    });

    for (final size in _portraitSizes) {
      test('allocates balanced sections for ${size.width}x${size.height}', () {
        // Approximate SafeArea content height (status + home indicator).
        final safeHeight = size.height - 72;
        final layout = detailPortraitLayout(
          width: size.width,
          availableHeight: safeHeight,
        );

        expect(layout.videoHeight, greaterThan(80));
        expect(layout.bettingHeight, greaterThan(140));
        expect(layout.roadmapHeight, greaterThan(80));
        if (!layout.needsScroll) {
          expect(
            layout.totalHeight,
            closeTo(safeHeight, 1.0),
            reason: 'sections should consume the usable height',
          );
        }

        final videoShare = layout.videoHeight / safeHeight;
        expect(
          videoShare,
          inInclusiveRange(
            0.20,
            size.width < detailCompactWidthBreakpoint ? 0.46 : 0.50,
          ),
        );

        final targetVideo = safeHeight * detailPortraitVideoShare;
        if (!layout.needsScroll &&
            (layout.bettingHeight - safeHeight * detailPortraitBettingShare)
                    .abs() <
                1.0 &&
            (layout.roadmapHeight - safeHeight * detailPortraitRoadmapShare)
                    .abs() <
                1.0) {
          expect(
            layout.videoHeight,
            closeTo(targetVideo, 1.5),
            reason: '$size video should follow the usable-height share',
          );
        }
        expect(
          layout.roadmapHeight,
          size.width < detailCompactWidthBreakpoint
              ? greaterThanOrEqualTo(
                  detailPortraitRoadmapHeight(size.width) - 0.5,
                )
              : greaterThanOrEqualTo(150.0 - 0.5),
          reason: '$size roadmap must fit the reference-ratio grids',
        );

        final boardWidth = detailBettingBoardContentWidth(size.width);
        final boardHeight = detailBettingBoardHeight(
          panelWidth: size.width,
          availableHeight:
              layout.bettingHeight -
              detailBettingChromeHeight(
                panelWidth: size.width,
                panelHeight: layout.bettingHeight,
                bounded: true,
              ),
        );
        final aspect = boardWidth / boardHeight;
        if (size.width < detailCompactWidthBreakpoint) {
          expect(
            aspect,
            inInclusiveRange(
              detailBettingBoardMinAspect - 0.08,
              detailBettingBoardMaxAspect + 0.25,
            ),
            reason: '$size board aspect $aspect',
          );
        } else {
          expect(aspect, inInclusiveRange(2.55, 3.50));
        }
        expect(
          boardHeight,
          lessThanOrEqualTo(
            size.width < detailCompactWidthBreakpoint
                ? detailBettingBoardMaxHeight + 0.1
                : detailTabletBettingBoardMaxHeight(size.width) + 0.1,
          ),
        );
      });
    }

    test('video height does not double-count the overlay header', () {
      const width = 390.0;
      final video = detailPortraitVideoHeightForWidth(width);
      expect(video, closeTo(width / detailVideoLayoutAspect, 0.01));
      expect(
        video,
        isNot(
          closeTo(
            detailVideoAnnouncementHeaderHeight(width) +
                width / detailVideoLayoutAspect,
            1,
          ),
        ),
      );
    });

    test('reference phone keeps usable-viewport shares and does not dump leftover into video', () {
      const width = 392.73;
      const safeHeight = 820.36;
      final layout = detailPortraitLayout(
        width: width,
        availableHeight: safeHeight,
      );
      expect(layout.needsScroll, isFalse);
      expect(
        layout.videoHeight / safeHeight,
        closeTo(detailPortraitVideoShare, 0.02),
      );
      expect(
        layout.bettingHeight / safeHeight,
        closeTo(detailPortraitBettingShare, 0.03),
      );
      expect(
        layout.roadmapHeight / safeHeight,
        closeTo(detailPortraitRoadmapShare, 0.03),
      );
      expect(
        layout.videoHeight,
        lessThan(safeHeight * 0.42),
        reason: 'video must not absorb leftover past the reference share',
      );
      expect(
        layout.roadmapHeight,
        greaterThanOrEqualTo(detailPortraitRoadmapHeight(width) - 0.5),
        reason: 'roadmap band should occupy the expected share',
      );
      expect(
        layout.videoHeight + layout.bettingHeight + layout.roadmapHeight,
        closeTo(safeHeight, 1.0),
      );
    });

    test('source aspect helper falls back to 16:9 until measured', () {
      expect(detailVideoSourceAspect(), closeTo(16 / 9, 0.001));
      expect(
        detailVideoSourceAspect(width: 1920, height: 1080),
        closeTo(16 / 9, 0.001),
      );
      expect(
        detailVideoSourceAspect(width: 1280, height: 960),
        closeTo(4 / 3, 0.001),
      );
    });

    test('legacy source-aspect helper also skips header double-count', () {
      expect(
        detailVideoPanelHeightForAspectRatio(390, 16 / 9),
        closeTo(390 / (16 / 9), 0.01),
      );
    });
  });

  group('detailBettingBalanceHeight / chipRowHeight', () {
    test('uses width-based clamps on compact phones', () {
      const width = 390.0;
      final balance = detailBettingBalanceHeight(
        panelWidth: width,
        panelHeight: 280,
        bounded: true,
      );
      final chips = detailBettingChipRowHeight(
        panelWidth: width,
        panelHeight: 280,
        bounded: true,
      );
      expect(balance, closeTo((width * 0.132).clamp(46.0, 54.0), 0.01));
      expect(chips, closeTo((width * 0.155).clamp(56.0, 68.0), 0.01));
      expect(chips, greaterThan(balance));
      // Independent of leftover panel height (unlike the old 0.14 fraction).
      expect(
        detailBettingBalanceHeight(
          panelWidth: width,
          panelHeight: 900,
          bounded: true,
        ),
        closeTo(balance, 0.01),
      );
    });

    test('keeps tablet info row within a narrow band', () {
      const width = 768.0;
      final balance = detailBettingBalanceHeight(
        panelWidth: width,
        panelHeight: 400,
        bounded: true,
      );
      expect(balance, inInclusiveRange(56.0, 88.0));
    });
  });

  group('detailBettingBoardHeight', () {
    test('does not stretch past the ideal aspect to fill leftover space', () {
      const width = 768.0;
      final contentWidth = detailBettingBoardContentWidth(width);
      final range = detailBettingBoardHeightRange(contentWidth);
      final height = detailBettingBoardHeight(
        panelWidth: width,
        availableHeight: 900,
      );
      expect(height, closeTo(range.ideal, 0.01));
      expect(contentWidth / height, inInclusiveRange(2.65, 2.75));
    });

    test('compresses toward the flattest allowed aspect when short', () {
      const width = 390.0;
      final contentWidth = detailBettingBoardContentWidth(width);
      final minHeight = contentWidth / detailBettingBoardMaxAspect;
      final height = detailBettingBoardHeight(
        panelWidth: width,
        availableHeight: minHeight + 4,
      );
      expect(height, closeTo(minHeight + 4, 0.01));
    });
  });

  group('portrait widgets', () {
    for (final size in _portraitSizes) {
      testWidgets(
        'board aspect and zones hold at ${size.width}x${size.height}',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final layout = detailPortraitLayout(
            width: size.width,
            availableHeight: size.height - 72,
          );

          final sections = Column(
            children: [
              SizedBox(
                key: const ValueKey('detail-portrait-video'),
                height: layout.videoHeight,
                width: size.width,
                child: BaccaratVideoPanel(
                  deskName: '百家乐1台',
                  status: 'betting',
                  remainingSeconds: 20,
                  cameraLabel: '切换画面',
                  cameraCount: 2,
                  onBack: () {},
                  onSwitchTable: () {},
                  onSwitchCamera: () {},
                  soundEnabled: true,
                  onSoundChanged: (_) {},
                ),
              ),
              SizedBox(
                key: const ValueKey('detail-portrait-betting'),
                height: layout.bettingHeight,
                child: BaccaratBettingPanel(
                  options: _baccaratOptions,
                  confirmedBets: const {},
                  confirmedTotalAmount: 0,
                  pendingBets: const {},
                  poolTotals: const {},
                  chipDenominations: const [50, 100, 500, 1000],
                  selectedChip: 50,
                  balance: 2000,
                  minBet: 10,
                  maxBet: 5000,
                  bettingOpen: true,
                  secondsRemaining: 20,
                  submitting: false,
                  canceling: false,
                  onSelectChip: (_) {},
                  onPlaceBet: (_) {},
                  onConfirmZone: (_) {},
                  onCancelZone: (_) {},
                  onCancel: () {},
                  onHistory: () {},
                  onCustomerService: () {},
                ),
              ),
              SizedBox(
                height: layout.roadmapHeight,
                child: BaccaratRoadmapPanel(
                  results: _sampleResults,
                  initialPage: 1,
                ),
              ),
            ],
          );
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SafeArea(
                  child: layout.needsScroll
                      ? SingleChildScrollView(child: sections)
                      : sections,
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));

          final videoSize = tester.getSize(
            find.byKey(const ValueKey('detail-portrait-video')),
          );
          expect(videoSize.width, closeTo(size.width, 1));
          expect(videoSize.height, closeTo(layout.videoHeight, 1));

          final boardRect = tester.getRect(
            find.byKey(const ValueKey('baccarat-betting-board')),
          );
          final boardAspect = boardRect.width / boardRect.height;
          if (size.width < detailCompactWidthBreakpoint) {
            expect(boardAspect, greaterThanOrEqualTo(1.80));
            expect(boardAspect, lessThanOrEqualTo(1.97 + 0.25));
          } else {
            expect(boardAspect, inInclusiveRange(2.60, 3.50));
          }
          expect(
            boardRect.height,
            lessThanOrEqualTo(
              detailTabletBettingBoardMaxHeight(size.width) + 1,
            ),
          );

          final videoRect = tester.getRect(
            find.byKey(const ValueKey('detail-portrait-video')),
          );
          final balanceRect = tester.getRect(
            find.byKey(const ValueKey('baccarat-balance-row')),
          );
          final chipRowRect = tester.getRect(
            find.byKey(const ValueKey('baccarat-chip-row')),
          );
          expect(
            balanceRect.height,
            closeTo(
              detailBettingBalanceHeight(
                panelWidth: size.width,
                panelHeight: layout.bettingHeight,
                bounded: true,
              ),
              0.5,
            ),
          );
          expect(
            chipRowRect.height,
            closeTo(
              detailBettingChipRowHeight(
                panelWidth: size.width,
                panelHeight: layout.bettingHeight,
                bounded: true,
              ),
              0.5,
            ),
          );
          if (size.width >= detailCompactWidthBreakpoint) {
            expect(
              tester.getSize(find.byKey(const ValueKey('chip-image-50'))).width,
              greaterThan(chipRowRect.height * 0.65),
            );
            final playerPair = tester.getRect(
              find.byKey(const ValueKey('bet-zone-playerPair')),
            );
            final player = tester.getRect(
              find.byKey(const ValueKey('bet-zone-player')),
            );
            expect(playerPair.height * 2, closeTo(player.height, 1));
          }
          expect(
            videoRect.bottom,
            lessThanOrEqualTo(balanceRect.top + 0.5),
            reason: 'video must not overlap the balance strip',
          );

          // Left / center / right remain 29:42:29 of the board interior.
          final playerPair = tester.getRect(find.text('闲对').first);
          final lucky7 = tester.getRect(find.text('幸运7').first);
          final bankerPair = tester.getRect(find.text('庄对').first);
          expect(playerPair.center.dx, lessThan(lucky7.center.dx));
          expect(lucky7.center.dx, lessThan(bankerPair.center.dx));

          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('LONGHU board keeps three equal zones under aspect cap', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(768, 1024);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final layout = detailPortraitLayout(
        width: 768,
        availableHeight: 1024 - 72,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: layout.bettingHeight,
              width: 768,
              child: BaccaratBettingPanel(
                longhu: true,
                options: const [
                  BaccaratResultOption(
                    id: 1,
                    key: 'dragon',
                    name: '龙',
                    ratio: 1,
                    position: 1,
                  ),
                  BaccaratResultOption(
                    id: 2,
                    key: 'tie',
                    name: '和',
                    ratio: 8,
                    position: 2,
                  ),
                  BaccaratResultOption(
                    id: 3,
                    key: 'tiger',
                    name: '虎',
                    ratio: 1,
                    position: 3,
                  ),
                ],
                confirmedBets: const {},
                confirmedTotalAmount: 0,
                pendingBets: const {},
                poolTotals: const {},
                chipDenominations: const [50, 100, 500, 1000],
                selectedChip: 50,
                balance: 2000,
                minBet: 10,
                maxBet: 5000,
                bettingOpen: true,
                secondsRemaining: 20,
                submitting: false,
                canceling: false,
                onSelectChip: (_) {},
                onPlaceBet: (_) {},
                onConfirmZone: (_) {},
                onCancelZone: (_) {},
                onCancel: () {},
                onHistory: () {},
                onCustomerService: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final dragon = tester.getRect(find.text('龙').first);
      final tie = tester.getRect(find.text('和').first);
      final tiger = tester.getRect(find.text('虎').first);
      expect(dragon.center.dx, lessThan(tie.center.dx));
      expect(tie.center.dx, lessThan(tiger.center.dx));
      expect(
        (tie.center.dx - dragon.center.dx) - (tiger.center.dx - tie.center.dx),
        closeTo(0, 12),
      );

      final boardRect = tester.getRect(
        find.byKey(const ValueKey('baccarat-betting-board')),
      );
      expect(boardRect.width / boardRect.height, inInclusiveRange(2.60, 3.50));
      expect(tester.takeException(), isNull);
    });

    testWidgets('landscape video panel still expands without portrait chrome', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BaccaratVideoPanel(
              deskName: '百家乐1台',
              status: 'betting',
              remainingSeconds: 12,
              cameraLabel: '切换画面',
              cameraCount: 2,
              landscape: true,
              onBack: () {},
              onSwitchTable: () {},
              onSwitchCamera: () {},
              soundEnabled: true,
              onSoundChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey('video-announcement-header')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('video-rail-back')), findsNothing);
      expect(find.byKey(const ValueKey('detail-portrait-video')), findsNothing);
      final surface = tester.widget<CameraSurface>(find.byType(CameraSurface));
      expect(surface.fit, BoxFit.cover);
      expect(tester.takeException(), isNull);
    });
  });
}

const _baccaratOptions = <BaccaratResultOption>[
  BaccaratResultOption(id: 1, key: 'player', name: '闲', ratio: 1, position: 1),
  BaccaratResultOption(
    id: 2,
    key: 'banker',
    name: '庄',
    ratio: 0.95,
    position: 2,
  ),
  BaccaratResultOption(id: 3, key: 'tie', name: '和', ratio: 8, position: 3),
  BaccaratResultOption(
    id: 4,
    key: 'playerPair',
    name: '闲对',
    ratio: 11,
    position: 4,
  ),
  BaccaratResultOption(
    id: 5,
    key: 'bankerPair',
    name: '庄对',
    ratio: 11,
    position: 5,
  ),
  BaccaratResultOption(id: 9, key: 'big', name: '大', ratio: 0.5, position: 6),
  BaccaratResultOption(
    id: 10,
    key: 'small',
    name: '小',
    ratio: 1.5,
    position: 7,
  ),
  BaccaratResultOption(
    id: 11,
    key: 'lucky7Two',
    name: '幸运7',
    ratio: 6,
    position: 8,
  ),
  BaccaratResultOption(
    id: 12,
    key: 'lucky7Three',
    name: '幸运7',
    ratio: 15,
    position: 9,
  ),
  BaccaratResultOption(
    id: 13,
    key: 'lucky6Two',
    name: '幸运6',
    ratio: 12,
    position: 10,
  ),
  BaccaratResultOption(
    id: 14,
    key: 'lucky6Three',
    name: '幸运6',
    ratio: 20,
    position: 11,
  ),
];

final _sampleResults = List<LobbyRoundResult>.generate(
  12,
  (index) => LobbyRoundResult(
    deskId: 4,
    roundId: index + 1,
    key: index.isEven ? 'banker' : 'player',
  ),
);
