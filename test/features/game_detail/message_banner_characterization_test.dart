import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/core/network/network_connectivity.dart';
import 'package:newsworld/features/game_detail/detail_status_notice.dart';

import 'detail_characterization_harness.dart';

const _bannerColor = Color(0xFF582E2A);

void main() {
  testWidgets('message banner is absent after a successful desk load', (
    tester,
  ) async {
    await openDetailChar(tester, deskId: 4);

    expect(find.text('重试'), findsNothing);
    expect(_bannerMaterial(), findsNothing);
    expect(find.textContaining('实时连接异常：'), findsNothing);
    expect(find.textContaining('当前投注状态读取失败：'), findsNothing);
  });

  testWidgets('load error banner shows the current API message and chrome', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4);
    await _failDeskReload(tester, harness, message: '服务器维护中');

    expect(find.text('服务器维护中'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    _expectBannerChrome(tester, message: '服务器维护中');
    _expectPortraitBannerSlot(tester, message: '服务器维护中');
  });

  testWidgets('load error banner retry reloads and clears after success', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4);
    await _failDeskReload(tester, harness, message: '服务器维护中');
    expect(find.text('服务器维护中'), findsOneWidget);

    harness.client.desksStatusCode = null;
    harness.client.desksErrorMessage = null;
    await tester.tap(find.text('重试'));
    await settleDetailPumps(tester);

    expect(find.text('服务器维护中'), findsNothing);
    expect(find.text('重试'), findsNothing);
    expect(find.text('A1'), findsOneWidget);
  });

  testWidgets('socket disconnect banner uses the current error prefix', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4);

    harness.socket.trigger('disconnect', 'transport close');
    await tester.pump();

    expect(find.text('实时连接异常：transport close'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    _expectBannerChrome(tester, message: '实时连接异常：transport close');
    _expectPortraitBannerSlot(tester, message: '实时连接异常：transport close');

    harness.socket.trigger('connect', null);
    await tester.pump();
    await settleDetailPumps(tester);

    expect(find.text('实时连接异常：transport close'), findsNothing);
  });

  testWidgets('bets error banner prefixes the confirmed-bet failure', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4);
    harness.client.confirmBetsFailRemaining = 8;
    harness.socket.trigger('desk:4:updateStatus', 'betting');
    await settleDetailPumps(tester);

    expect(find.text('当前投注状态读取失败：确认投注暂时不可用'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    _expectBannerChrome(
      tester,
      message: '当前投注状态读取失败：确认投注暂时不可用',
    );
    _expectPortraitBannerSlot(
      tester,
      message: '当前投注状态读取失败：确认投注暂时不可用',
    );

    harness.client.confirmBetsFailRemaining = 0;
    await tester.tap(find.text('重试'));
    await settleDetailPumps(tester);

    expect(find.textContaining('当前投注状态读取失败：'), findsNothing);
  });

  testWidgets('offline state hides an existing load error banner', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4);
    await _failDeskReload(tester, harness, message: '服务器维护中');
    expect(find.text('服务器维护中'), findsOneWidget);

    harness.network.setAvailability(NetworkAvailability.offline);
    await tester.pump();
    await settleDetailPumps(tester);

    expect(find.text('服务器维护中'), findsNothing);
    expect(find.text('重试'), findsNothing);
    expect(find.text(detailNetworkOfflineNoticeText), findsWidgets);
  });

  testWidgets('socket and bets banners can appear together', (tester) async {
    final harness = await openDetailChar(tester, deskId: 4);
    harness.client.confirmBetsFailRemaining = 8;
    harness.socket.trigger('desk:4:updateStatus', 'betting');
    await settleDetailPumps(tester);
    harness.socket.trigger('disconnect', 'transport close');
    await tester.pump();

    expect(find.text('当前投注状态读取失败：确认投注暂时不可用'), findsOneWidget);
    expect(find.text('实时连接异常：transport close'), findsOneWidget);
    expect(find.text('重试'), findsNWidgets(2));
  });

  testWidgets('retry remains tappable and is not wrapped in IgnorePointer', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4);
    await _failDeskReload(tester, harness, message: '服务器维护中');

    final retry = find.widgetWithText(TextButton, '重试');
    expect(retry, findsOneWidget);
    final ignoringAncestors = tester
        .widgetList<IgnorePointer>(
          find.ancestor(of: retry, matching: find.byType(IgnorePointer)),
        )
        .where((widget) => widget.ignoring);
    expect(ignoringAncestors, isEmpty);

    harness.client.desksStatusCode = null;
    await tester.tap(retry);
    await settleDetailPumps(tester);
    expect(find.text('服务器维护中'), findsNothing);
  });
}

Future<void> _failDeskReload(
  WidgetTester tester,
  DetailCharHarness harness, {
  required String message,
}) async {
  harness.client.desksStatusCode = 500;
  harness.client.desksErrorMessage = message;
  harness.socket.trigger('desk:4:updateStatus', 'betting');
  await settleDetailPumps(tester);
}

Finder _bannerMaterial() {
  return find.byWidgetPredicate(
    (widget) => widget is Material && widget.color == _bannerColor,
  );
}

void _expectBannerChrome(WidgetTester tester, {required String message}) {
  final materialFinder = find.ancestor(
    of: find.text(message),
    matching: _bannerMaterial(),
  );
  expect(materialFinder, findsOneWidget);

  final material = tester.widget<Material>(materialFinder);
  expect(material.color, _bannerColor);
  expect(material.borderRadius, isNull);
  expect(material.shape, isNull);

  final padding = tester.widget<Padding>(
    find.descendant(of: materialFinder, matching: find.byType(Padding)).first,
  );
  expect(
    padding.padding,
    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  );

  final row = tester.widget<Row>(
    find.descendant(of: materialFinder, matching: find.byType(Row)),
  );
  expect(row.children, hasLength(2));
  expect(row.children.first, isA<Expanded>());

  final text = tester.widget<Text>(
    find.descendant(of: materialFinder, matching: find.text(message)),
  );
  expect(text.style?.color, Colors.white);
  expect(text.style?.fontSize, 12);
  expect(text.maxLines, isNull);
  expect(text.overflow, isNull);
  expect(text.textAlign, isNull);

  expect(
    find.descendant(of: materialFinder, matching: find.byIcon(Icons.error)),
    findsNothing,
  );
  expect(
    find.descendant(
      of: materialFinder,
      matching: find.widgetWithText(TextButton, '重试'),
    ),
    findsOneWidget,
  );
}

void _expectPortraitBannerSlot(WidgetTester tester, {required String message}) {
  final bannerRect = tester.getRect(
    find.ancestor(of: find.text(message), matching: _bannerMaterial()),
  );
  final videoRect = tester.getRect(
    find.byKey(const ValueKey('detail-portrait-video')),
  );
  final bettingRect = tester.getRect(
    find.byKey(const ValueKey('detail-portrait-betting')),
  );
  expect(bannerRect.top, greaterThanOrEqualTo(videoRect.bottom - 0.5));
  expect(bannerRect.bottom, lessThanOrEqualTo(bettingRect.top + 0.5));
  expect(bannerRect.width, closeTo(videoRect.width, 1));
}
