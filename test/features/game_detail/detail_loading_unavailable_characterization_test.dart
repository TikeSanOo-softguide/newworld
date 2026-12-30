import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/core/network/network_connectivity.dart';
import 'package:newsworld/features/game_detail/detail_status_notice.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_betting_panel.dart';

import 'detail_characterization_harness.dart';

const _loadingBackground = Color(0xFF091728);

void main() {
  testWidgets('initial loading shows the current spinner scaffold', (
    tester,
  ) async {
    final harness = await openDetailChar(
      tester,
      deskId: 4,
      holdInitialLoad: true,
    );

    _expectLoadingScaffold(tester);
    expect(find.text('A1'), findsNothing);
    expect(find.byType(BaccaratBettingPanel), findsNothing);

    harness.client.holdDesks!.complete();
    await settleDetailPumps(tester);
  });

  testWidgets('successful initial load replaces the spinner with the desk', (
    tester,
  ) async {
    final harness = await openDetailChar(
      tester,
      deskId: 4,
      holdInitialLoad: true,
    );
    _expectLoadingScaffold(tester);

    harness.client.holdDesks!.complete();
    await settleDetailPumps(tester);

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('A1'), findsOneWidget);
    expect(find.byType(BaccaratBettingPanel), findsOneWidget);
    expect(find.byKey(const ValueKey('detail-portrait-video')), findsOneWidget);
  });

  testWidgets('initial API failure shows the unavailable scaffold and retry', (
    tester,
  ) async {
    await _failInitialLoad(tester, message: '服务器维护中');

    _expectUnavailableScaffold(tester, message: '服务器维护中');
    expect(find.text('A1'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('unavailable scaffold has no production keys', (tester) async {
    await _failInitialLoad(tester, message: '服务器维护中');

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.key, isNull);
    expect(tester.widget<Text>(find.text('服务器维护中')).key, isNull);
    expect(
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, '重试')).key,
      isNull,
    );
    expect(
      tester.widget<TextButton>(find.widgetWithText(TextButton, '返回大厅')).key,
      isNull,
    );
  });

  testWidgets('unavailable retry starts a new detail request', (tester) async {
    final harness = await _failInitialLoad(tester, message: '服务器维护中');
    final callsAfterFailure = harness.client.desksCalls;
    expect(callsAfterFailure, greaterThan(0));

    harness.client.holdDesks = Completer<void>();
    await tester.tap(find.text('重试'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('服务器维护中'), findsNothing);
    expect(harness.client.desksCalls, greaterThan(callsAfterFailure));

    harness.client.holdDesks!.complete();
    await settleDetailPumps(tester);
  });

  testWidgets('successful unavailable retry loads the desk', (tester) async {
    final harness = await _failInitialLoad(tester, message: '服务器维护中');

    harness.client.desksStatusCode = null;
    harness.client.desksErrorMessage = null;
    await tester.tap(find.text('重试'));
    await settleDetailPumps(tester);

    expect(find.text('服务器维护中'), findsNothing);
    expect(find.text('返回大厅'), findsNothing);
    expect(find.text('A1'), findsOneWidget);
    expect(find.byType(BaccaratBettingPanel), findsOneWidget);
  });

  testWidgets('unavailable 返回大厅 navigates to the lobby route', (tester) async {
    final harness = await _failInitialLoad(tester, message: '服务器维护中');

    await tester.tap(find.text('返回大厅'));
    await settleDetailPumps(tester);

    expect(find.text('Lobby'), findsOneWidget);
    expect(find.text('服务器维护中'), findsNothing);
    expect(harness.router!.state.uri.path, '/lobby');
  });

  testWidgets('missing requested desk uses the current unavailable message', (
    tester,
  ) async {
    final harness = await openDetailChar(
      tester,
      deskId: 99,
      holdInitialLoad: true,
    );
    harness.client.holdDesks!.complete();
    await settleDetailPumps(tester);

    _expectUnavailableScaffold(tester, message: '找不到所选桌台');
  });

  testWidgets('offline initial loading keeps the spinner under the overlay', (
    tester,
  ) async {
    final harness = await openDetailChar(
      tester,
      deskId: 4,
      holdInitialLoad: true,
    );
    _expectLoadingScaffold(tester);

    harness.network.setAvailability(NetworkAvailability.offline);
    await tester.pump();
    await settleDetailPumps(tester);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text(detailNetworkOfflineNoticeText), findsWidgets);
    expect(find.text('返回大厅'), findsNothing);

    harness.client.holdDesks!.complete();
    await settleDetailPumps(tester);
  });

  testWidgets(
    'offline after an initial failure keeps the unavailable scaffold',
    (tester) async {
      final harness = await _failInitialLoad(tester, message: '服务器维护中');

      harness.network.setAvailability(NetworkAvailability.offline);
      await tester.pump();
      await settleDetailPumps(tester);

      expect(find.text('服务器维护中'), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
      expect(find.text('返回大厅'), findsOneWidget);
      expect(find.text(detailNetworkOfflineNoticeText), findsWidgets);

      final callsBeforeRetry = harness.client.desksCalls;
      await tester.tap(find.text('重试'), warnIfMissed: false);
      await tester.pump();
      expect(harness.client.desksCalls, callsBeforeRetry);
      expect(find.text('服务器维护中'), findsOneWidget);
    },
  );

  testWidgets('refresh loading keeps an already loaded desk visible', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4);
    expect(find.text('A1'), findsOneWidget);

    harness.client.holdDesks = Completer<void>();
    harness.socket.trigger('desk:4:updateStatus', 'betting');
    await tester.pump();

    expect(find.text('A1'), findsOneWidget);
    expect(find.byType(BaccaratBettingPanel), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('返回大厅'), findsNothing);

    harness.client.holdDesks!.complete();
    await settleDetailPumps(tester);
    expect(find.text('A1'), findsOneWidget);
  });

  testWidgets('landscape initial loading uses the same spinner scaffold', (
    tester,
  ) async {
    final harness = await openDetailChar(
      tester,
      deskId: 4,
      holdInitialLoad: true,
    );
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    await tester.pump();

    _expectLoadingScaffold(tester);
    expect(find.byKey(const ValueKey('detail-landscape-betting')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    harness.client.holdDesks!.complete();
    await settleDetailPumps(tester);
  });
}

Future<DetailCharHarness> _failInitialLoad(
  WidgetTester tester, {
  required String message,
}) async {
  final harness = await openDetailChar(
    tester,
    deskId: 4,
    holdInitialLoad: true,
  );
  harness.client.desksStatusCode = 500;
  harness.client.desksErrorMessage = message;
  harness.client.holdDesks!.complete();
  await settleDetailPumps(tester);
  return harness;
}

void _expectLoadingScaffold(WidgetTester tester) {
  expect(find.byType(CircularProgressIndicator), findsOneWidget);
  expect(find.byType(AppBar), findsNothing);
  expect(find.text('重试'), findsNothing);
  expect(find.text('返回大厅'), findsNothing);

  final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
  expect(scaffold.backgroundColor, _loadingBackground);
  expect(scaffold.appBar, isNull);
  expect(scaffold.key, isNull);

  final spinner = tester.widget<CircularProgressIndicator>(
    find.byType(CircularProgressIndicator),
  );
  expect(spinner.key, isNull);
}

void _expectUnavailableScaffold(
  WidgetTester tester, {
  required String message,
}) {
  expect(find.text(message), findsOneWidget);
  expect(find.widgetWithText(FilledButton, '重试'), findsOneWidget);
  expect(find.widgetWithText(TextButton, '返回大厅'), findsOneWidget);
  expect(find.byType(AppBar), findsNothing);
  expect(find.byType(CircularProgressIndicator), findsNothing);

  final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
  expect(scaffold.backgroundColor, _loadingBackground);
  expect(scaffold.appBar, isNull);

  final text = tester.widget<Text>(find.text(message));
  expect(text.textAlign, TextAlign.center);
}
