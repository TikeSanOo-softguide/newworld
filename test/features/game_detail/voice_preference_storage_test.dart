import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/core/constants/app_constants.dart';
import 'package:newsworld/features/game_detail/game_table_detail_page.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_video_panel.dart';
import 'package:newsworld/features/game_detail/widgets/camera_surface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'detail_characterization_harness.dart';

void main() {
  testWidgets('missing voice preference defaults to enabled', (tester) async {
    await openDetailChar(tester, includeCameras: true);

    _expectSound(tester, enabled: true);
    expect(find.byKey(const ValueKey('video-rail-speaker')), findsOneWidget);
  });

  testWidgets('stored false initializes the speaker as muted', (tester) async {
    await openDetailChar(
      tester,
      includeCameras: true,
      preferenceValues: const {AppConstants.keyGameVoiceEnabled: false},
    );

    _expectSound(tester, enabled: false);
  });

  testWidgets('stored true initializes the speaker as enabled', (tester) async {
    await openDetailChar(
      tester,
      includeCameras: true,
      preferenceValues: const {AppConstants.keyGameVoiceEnabled: true},
    );

    _expectSound(tester, enabled: true);
  });

  testWidgets('speaker toggle persists gameVoiceEnabled', (tester) async {
    await openDetailChar(tester, includeCameras: true);

    await tester.tap(find.byKey(const ValueKey('video-rail-speaker')));
    await tester.pump();

    _expectSound(tester, enabled: false);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getBool(AppConstants.keyGameVoiceEnabled), isFalse);

    await tester.tap(find.byKey(const ValueKey('video-rail-speaker')));
    await tester.pump();

    _expectSound(tester, enabled: true);
    expect(preferences.getBool(AppConstants.keyGameVoiceEnabled), isTrue);
  });

  testWidgets('reopening the detail page restores the persisted value', (
    tester,
  ) async {
    await openDetailChar(tester, includeCameras: true);
    await tester.tap(find.byKey(const ValueKey('video-rail-speaker')));
    await tester.pump();

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getBool(AppConstants.keyGameVoiceEnabled), isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    await openDetailChar(
      tester,
      includeCameras: true,
      preferenceValues: {
        AppConstants.keyGameVoiceEnabled:
            preferences.getBool(AppConstants.keyGameVoiceEnabled)!,
      },
    );

    _expectSound(tester, enabled: false);
  });

  testWidgets('table switch preserves the current in-memory sound state', (
    tester,
  ) async {
    await openDetailChar(tester, includeCameras: true);
    await tester.tap(find.byKey(const ValueKey('video-rail-speaker')));
    await tester.pump();
    _expectSound(tester, enabled: false);

    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(AppConstants.keyGameVoiceEnabled, true);

    await switchDetailDesk(tester, 'A2');

    expect(find.text('A2'), findsOneWidget);
    _expectSound(tester, enabled: false);
    expect(find.byKey(const ValueKey('video-rail-speaker')), findsOneWidget);
  });

  testWidgets('rapid toggles keep the latest speaker selection', (tester) async {
    await openDetailChar(tester, includeCameras: true);

    await tester.tap(find.byKey(const ValueKey('video-rail-speaker')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-rail-speaker')));
    await tester.pump();
    await settleDetailPumps(tester);

    _expectSound(tester, enabled: true);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getBool(AppConstants.keyGameVoiceEnabled), isTrue);

    await tester.tap(find.byKey(const ValueKey('video-rail-speaker')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-rail-speaker')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-rail-speaker')));
    await tester.pump();
    await settleDetailPumps(tester);

    _expectSound(tester, enabled: false);
    expect(preferences.getBool(AppConstants.keyGameVoiceEnabled), isFalse);
  });
}

void _expectSound(WidgetTester tester, {required bool enabled}) {
  final page = tester.state<GameTableDetailPageState>(
    find.byType(GameTableDetailPage),
  );
  final panel = tester.widget<BaccaratVideoPanel>(
    find.byType(BaccaratVideoPanel),
  );
  expect(page.debugSoundEnabled, enabled);
  expect(page.debugVoiceAnnouncerEnabled, enabled);
  expect(panel.soundEnabled, enabled);
  expect(find.byKey(const ValueKey('video-rail-speaker')), findsOneWidget);
  final cameras = find.byType(CameraSurface);
  if (cameras.evaluate().isNotEmpty) {
    expect(tester.widget<CameraSurface>(cameras.first).soundEnabled, enabled);
  }
}
