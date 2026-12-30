import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/camera_playback.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_video_panel.dart';
import 'package:newsworld/features/game_detail/widgets/camera_surface.dart';

void main() {
  testWidgets(
    'video fallback shows the branded background without blocking controls',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var backCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 390,
                height: 240,
                child: BaccaratVideoPanel(
                  deskName: '百家乐1台',
                  status: 'active',
                  remainingSeconds: 0,
                  cameraLabel: '切换画面',
                  cameraCount: 2,
                  playback: CameraPlayback.hls(
                    Uri.parse('https://example.com/camera.m3u8'),
                  ),
                  onBack: () => backCount++,
                  onSwitchTable: () {},
                  onSwitchCamera: () {},
                  soundEnabled: true,
                  onSoundChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final background = tester.widget<Image>(
        find.byKey(const ValueKey('video-background-image')),
      );
      final logo = tester.widget<Image>(
        find.byKey(const ValueKey('video-background-logo')),
      );
      expect(
        (background.image as AssetImage).assetName,
        'assets/images/login_bg.png',
      );
      expect((logo.image as AssetImage).assetName, 'assets/images/logo.png');
      expect(find.text(playbackConnectingText), findsNothing);

      final railKeys = [
        const ValueKey('video-rail-back'),
        const ValueKey('video-rail-camera-swap'),
        const ValueKey('video-status'),
        const ValueKey('video-rail-speaker'),
        const ValueKey('video-rail-table-switch'),
      ];
      final centers = railKeys
          .map((key) => tester.getCenter(find.byKey(key)))
          .toList();
      // Stack is ordered top→bottom and pinned near the video bottom edge.
      for (var index = 1; index < centers.length; index++) {
        expect(centers[index].dy, greaterThan(centers[index - 1].dy));
      }
      final panelRect = tester.getRect(find.byType(BaccaratVideoPanel));
      final tableSwitchBottom = tester
          .getRect(find.byKey(const ValueKey('video-rail-table-switch')))
          .bottom;
      expect(
        panelRect.bottom - tableSwitchBottom,
        lessThanOrEqualTo(12),
        reason: '切换台桌 must sit at the bottom of the video section',
      );

      await tester.tap(find.byTooltip('返回'));
      expect(backCount, 1);
      expect(tester.takeException(), isNull);
    },
  );

  for (final landscape in [false, true]) {
    final orientation = landscape ? 'landscape' : 'portrait';
    testWidgets('HLS $orientation picture uses fill-band cover', (
      tester,
    ) async {
      await _expectFillBandCoverFit(
        tester,
        landscape: landscape,
        playback: CameraPlayback.hls(
          Uri.parse('https://example.com/camera.m3u8'),
        ),
      );
    });

    testWidgets('WHEP $orientation picture uses fill-band cover', (
      tester,
    ) async {
      await _expectFillBandCoverFit(
        tester,
        landscape: landscape,
        playback: const CameraPlayback.whep('eg-site-01/camera-112'),
      );
    });
  }

  test(
    'WHEP player receives contain object-fit for the complete frame',
    () async {
      final html = await rootBundle.loadString('assets/whep_player.html');
      expect(html, contains('object-fit: contain'));
      expect(
        html,
        contains(
          'video.style.objectFit = mode === "cover" ? "cover" : "contain"',
        ),
      );
    },
  );
}

Future<void> _expectFillBandCoverFit(
  WidgetTester tester, {
  required bool landscape,
  required CameraPlayback playback,
}) async {
  final size = landscape ? const Size(844, 390) : const Size(390, 844);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: size.width,
          height: landscape ? size.height : 240,
          child: BaccaratVideoPanel(
            deskName: '百家乐1台',
            status: 'active',
            remainingSeconds: 0,
            cameraLabel: '切换画面',
            cameraCount: 2,
            playback: playback,
            landscape: landscape,
            onBack: () {},
            onSwitchTable: () {},
            onSwitchCamera: () {},
            soundEnabled: false,
            onSoundChanged: (_) {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();

  final panelRect = tester.getRect(find.byType(BaccaratVideoPanel));
  expect(panelRect.width, closeTo(size.width, 1));
  final surface = tester.widget<CameraSurface>(find.byType(CameraSurface));
  expect(surface.fit, BoxFit.cover);
  expect(surface.playback.kind, playback.kind);
  final fittedBoxes = find.byType(FittedBox);
  for (final element in fittedBoxes.evaluate()) {
    final box = element.widget as FittedBox;
    expect(box.fit, BoxFit.cover);
  }
  tester.takeException();
}
