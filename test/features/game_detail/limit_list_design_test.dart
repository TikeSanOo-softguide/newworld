import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/detail_layout_breakpoints.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_video_panel.dart';

void main() {
  testWidgets(
    'limit list adapts to mobile widths and preserves tablet sizing',
    (tester) async {
      const sizes = [
        Size(360, 800),
        Size(390, 844),
        Size(430, 932),
        Size(1800, 2880),
      ];
      const lines = [
        '庄:20-10000',
        '闲:20-10000',
        '和:20-1250',
        '庄对:20-1000',
        '闲对:20-1000',
      ];

      for (final size in sizes) {
        final compact = size.width < 600;
        await tester.binding.setSurfaceSize(size);
        var limitsOpen = false;
        final videoPanel = SizedBox(
          width: size.width,
          height: size.height * 0.45,
          child: StatefulBuilder(
            builder: (context, setState) => BaccaratVideoPanel(
              deskName: '百家乐1台',
              status: 'active',
              remainingSeconds: 0,
              cameraLabel: '切换画面',
              cameraCount: 2,
              limitsOpen: limitsOpen,
              limitLines: lines,
              onToggleLimits: () => setState(() => limitsOpen = !limitsOpen),
              onBack: () {},
              onSwitchTable: () {},
              onSwitchCamera: () {},
              soundEnabled: false,
              onSoundChanged: (_) {},
            ),
          ),
        );
        final viewportContent = compact
            ? MediaQuery(
                data: const MediaQueryData(padding: EdgeInsets.only(top: 24)),
                child: videoPanel,
              )
            : videoPanel;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Align(alignment: Alignment.topLeft, child: viewportContent),
            ),
          ),
        );
        await tester.tap(find.text('限红[滑动]'));
        await tester.pump();

        final button = tester.getRect(
          find
              .ancestor(
                of: find.text('限红[滑动]'),
                matching: find.byType(Material),
              )
              .first,
        );
        final panelFinder = find
            .ancestor(
              of: find.text(lines.first),
              matching: find.byType(Container),
            )
            .first;
        final panel = tester.getRect(panelFinder);
        final expectedPanelWidth = size.width * 0.44;
        final expectedFontSize = compact
            ? (size.width * 0.042).clamp(15.0, 17.0).toDouble()
            : (size.width * 0.03125).clamp(16.0, 24.0).toDouble();

        expect(button.height, compact ? 20 : 31);
        expect(
          button.top,
          compact
              ? 24 + detailVideoAnnouncementHeaderHeight(size.width) + 1
              : 36,
        );
        expect(panel.width, closeTo(expectedPanelWidth, 1));
        expect(panel.top, closeTo(button.bottom, 1));
        expect(panel.bottom, lessThanOrEqualTo(size.height * 0.45));
        expect(panel.right, lessThanOrEqualTo(size.width * 0.44 + 1));
        expect(
          tester.widget<Text>(find.text(lines.first)).style?.fontSize,
          closeTo(expectedFontSize, 0.1),
        );
        for (final line in lines) {
          expect(find.text(line), findsOneWidget);
        }
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('限红[滑动]'));
        await tester.pump();
        expect(find.text(lines.first), findsNothing);
      }

      await tester.binding.setSurfaceSize(null);
    },
  );

  testWidgets('limit list matches the video width and toggles normally', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(768, 1280));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const lines = [
      '庄:20-10000',
      '闲:20-10000',
      '和:20-1250',
      '庄对:20-1000',
      '闲对:20-1000',
    ];
    var limitsOpen = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 768,
              height: 600,
              child: StatefulBuilder(
                builder: (context, setState) => BaccaratVideoPanel(
                  deskName: '百家乐1台',
                  status: 'active',
                  remainingSeconds: 0,
                  cameraLabel: '切换画面',
                  cameraCount: 2,
                  limitsOpen: limitsOpen,
                  limitLines: lines,
                  onToggleLimits: () =>
                      setState(() => limitsOpen = !limitsOpen),
                  onBack: () {},
                  onSwitchTable: () {},
                  onSwitchCamera: () {},
                  soundEnabled: false,
                  onSoundChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text(lines.first), findsNothing);
    await tester.tap(find.text('限红[滑动]'));
    await tester.pump();

    for (final line in lines) {
      expect(find.text(line), findsOneWidget);
    }

    final button = tester.getRect(
      find
          .ancestor(of: find.text('限红[滑动]'), matching: find.byType(Material))
          .first,
    );
    final panelFinder = find
        .ancestor(of: find.text(lines.first), matching: find.byType(Container))
        .first;
    final panel = tester.getRect(panelFinder);
    expect(panel.width, closeTo(768 * 0.44, 1));
    expect(panel.top, closeTo(button.bottom, 1));
    expect(
      tester.widget<Container>(panelFinder).color,
      const Color(0x99000000),
    );
    expect(
      tester.widget<Text>(find.text(lines.first)).style?.fontSize,
      closeTo(768 * 0.03125, 0.1),
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('限红[滑动]'));
    await tester.pump();
    expect(find.text(lines.first), findsNothing);
  });

  testWidgets('outside taps dismiss the limit list without blocking controls', (
    tester,
  ) async {
    const size = Size(390, 844);
    const lines = [
      '庄:20-10000',
      '闲:20-10000',
      '和:20-1250',
      '庄对:20-1000',
      '闲对:20-1000',
    ];
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var limitsOpen = false;
    var outsideDismissals = 0;
    var videoTaps = 0;
    var tableSwitches = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(
              size: size,
              padding: EdgeInsets.only(top: 24),
            ),
            child: StatefulBuilder(
              builder: (context, setState) => SizedBox(
                width: size.width,
                height: size.height,
                child: BaccaratVideoPanel(
                  deskName: '百家乐1台',
                  status: 'active',
                  remainingSeconds: 0,
                  cameraLabel: '切换画面',
                  cameraCount: 2,
                  limitsOpen: limitsOpen,
                  limitLines: lines,
                  onToggleLimits: () =>
                      setState(() => limitsOpen = !limitsOpen),
                  onDismissLimits: () {
                    outsideDismissals++;
                    setState(() => limitsOpen = false);
                  },
                  onVideoTap: () => videoTaps++,
                  onBack: () {},
                  onSwitchTable: () => tableSwitches++,
                  onSwitchCamera: () {},
                  soundEnabled: false,
                  onSoundChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('限红[滑动]'));
    await tester.pump();
    expect(find.text(lines.first), findsOneWidget);

    await tester.tap(find.text(lines.first));
    await tester.pump();
    expect(find.text(lines.first), findsOneWidget);

    await tester.tap(find.text('限红[滑动]'));
    await tester.pump();
    expect(find.text(lines.first), findsNothing);
    await tester.tap(find.text('限红[滑动]'));
    await tester.pump();
    expect(find.text(lines.first), findsOneWidget);

    await tester.tapAt(const Offset(250, 300));
    await tester.pump();
    expect(find.text(lines.first), findsNothing);
    expect(outsideDismissals, 1);
    expect(videoTaps, 1);

    await tester.tap(find.text('限红[滑动]'));
    await tester.pump();
    await tester.tap(find.byTooltip('切换台桌'));
    await tester.pump();
    expect(tableSwitches, 1);
    expect(find.text(lines.first), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
