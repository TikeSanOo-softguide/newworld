import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_video_panel.dart';

void main() {
  testWidgets('camera options are vertically aligned with camera swap button', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 240,
            child: BaccaratVideoPanel(
              deskName: '百家乐1台',
              status: 'active',
              remainingSeconds: 0,
              cameraLabel: '切换画面',
              cameraCount: 2,
              cameraMenuOpen: true,
              cameraOptions: const ['全景1', '全景2', '全台', '全屏'],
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

    // Verify all 4 buttons are rendered
    expect(find.text('全景1'), findsOneWidget);
    expect(find.text('全景2'), findsOneWidget);
    expect(find.text('全台'), findsOneWidget);
    expect(find.text('全屏'), findsOneWidget);

    // Verify swap button is rendered
    final swapFinder = find.byTooltip('切换画面');
    expect(swapFinder, findsOneWidget);

    final swapBox = tester.getRect(swapFinder);
    final fullscreenBtnFinder = find
        .ancestor(of: find.text('全屏'), matching: find.byType(Material))
        .first;
    final fullscreenBox = tester.getRect(fullscreenBtnFinder);

    // Verify vertical center alignment between camera swap button and option buttons
    expect(
      (swapBox.center.dy - fullscreenBox.center.dy).abs(),
      lessThanOrEqualTo(2.0),
      reason: 'Camera options must be vertically aligned with the camera swap button',
    );

    // Verify option buttons end directly to the left of the swap button
    expect(fullscreenBox.right, lessThanOrEqualTo(swapBox.left));
    expect(
      (swapBox.left - fullscreenBox.right),
      lessThanOrEqualTo(8.0),
      reason: 'Camera options row must end right next to the swap button',
    );

    // Verify buttons are laid out in correct horizontal order from left to right
    final p1Box = tester.getRect(find.text('全景1'));
    final p2Box = tester.getRect(find.text('全景2'));
    final tableBox = tester.getRect(find.text('全台'));

    expect(p1Box.left, lessThan(p2Box.left));
    expect(p2Box.left, lessThan(tableBox.left));
    expect(tableBox.left, lessThan(fullscreenBox.left));

    // Verify translucent green background
    final material = tester.widget<Material>(fullscreenBtnFinder);
    expect(material.color, const Color(0xA68FCB6A));
    expect(material.color!.a, closeTo(0.65, 0.02));
  });

  testWidgets('5-button manual desk camera options fit without overflow', (
    tester,
  ) async {
    // Narrow viewport test (360 width)
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            height: 220,
            child: BaccaratVideoPanel(
              deskName: '百家乐1台',
              status: 'active',
              remainingSeconds: 0,
              cameraLabel: '切换画面',
              cameraCount: 2,
              cameraMenuOpen: true,
              cameraOptions: const ['全景1', '全景2', '牌面', '全台', '全屏'],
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

    // Verify all 5 buttons exist
    expect(find.text('全景1'), findsOneWidget);
    expect(find.text('全景2'), findsOneWidget);
    expect(find.text('牌面'), findsOneWidget);
    expect(find.text('全台'), findsOneWidget);
    expect(find.text('全屏'), findsOneWidget);

    final swapBox = tester.getRect(find.byTooltip('切换画面'));
    final fullscreenBox = tester.getRect(
      find.ancestor(of: find.text('全屏'), matching: find.byType(Material)).first,
    );

    // Verify vertical alignment
    expect(
      (swapBox.center.dy - fullscreenBox.center.dy).abs(),
      lessThanOrEqualTo(2.0),
    );

    // Verify no overflow exceptions occurred
    expect(tester.takeException(), isNull);
  });
}
