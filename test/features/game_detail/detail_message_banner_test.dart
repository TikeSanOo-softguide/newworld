import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/detail_message_banner.dart';

const _bannerColor = Color(0xFF582E2A);

void main() {
  testWidgets('displays the exact supplied message', (tester) async {
    await _pumpBanner(tester, message: '服务器维护中');

    expect(find.text('服务器维护中'), findsOneWidget);
  });

  testWidgets('displays the exact retry label 重试', (tester) async {
    await _pumpBanner(tester, message: '服务器维护中');

    expect(find.widgetWithText(TextButton, '重试'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
  });

  testWidgets('invokes the supplied callback exactly once per tap', (
    tester,
  ) async {
    var taps = 0;
    await _pumpBanner(
      tester,
      message: '服务器维护中',
      onRetry: () => taps++,
    );

    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(taps, 1);

    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(taps, 2);
  });

  testWidgets('uses the existing background color', (tester) async {
    await _pumpBanner(tester, message: '服务器维护中');

    final material = tester.widget<Material>(_bannerMaterial());
    expect(material.color, _bannerColor);
    expect(material.borderRadius, isNull);
    expect(material.shape, isNull);
  });

  testWidgets('uses the existing padding', (tester) async {
    await _pumpBanner(tester, message: '服务器维护中');

    final padding = tester.widget<Padding>(
      find.descendant(of: _bannerMaterial(), matching: find.byType(Padding)).first,
    );
    expect(
      padding.padding,
      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    );
  });

  testWidgets('preserves message text color and font size', (tester) async {
    await _pumpBanner(tester, message: '服务器维护中');

    final text = tester.widget<Text>(find.text('服务器维护中'));
    expect(text.style?.color, Colors.white);
    expect(text.style?.fontSize, 12);
    expect(text.style?.fontWeight, isNull);
    expect(text.textAlign, isNull);
  });

  testWidgets('preserves the existing Row and Expanded relationship', (
    tester,
  ) async {
    await _pumpBanner(tester, message: '服务器维护中');

    final row = tester.widget<Row>(
      find.descendant(of: _bannerMaterial(), matching: find.byType(Row)),
    );
    expect(row.children, hasLength(2));
    expect(row.children.first, isA<Expanded>());
    expect(row.children.last, isA<TextButton>());
    expect(
      find.descendant(
        of: find.byWidget(row.children.first),
        matching: find.text('服务器维护中'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('does not add a production key on the banner internal widgets', (
    tester,
  ) async {
    await _pumpBanner(tester, message: '服务器维护中');

    final banner = tester.widget<DetailMessageBanner>(
      find.byType(DetailMessageBanner),
    );
    expect(banner.key, isNull);

    final material = tester.widget<Material>(_bannerMaterial());
    expect(material.key, isNull);

    final padding = tester.widget<Padding>(
      find.descendant(of: _bannerMaterial(), matching: find.byType(Padding)).first,
    );
    expect(padding.key, isNull);

    final row = tester.widget<Row>(
      find.descendant(of: _bannerMaterial(), matching: find.byType(Row)),
    );
    expect(row.key, isNull);

    final expanded = tester.widget<Expanded>(
      find.descendant(of: _bannerMaterial(), matching: find.byType(Expanded)),
    );
    expect(expanded.key, isNull);

    final message = tester.widget<Text>(find.text('服务器维护中'));
    expect(message.key, isNull);

    final retry = tester.widget<TextButton>(
      find.widgetWithText(TextButton, '重试'),
    );
    expect(retry.key, isNull);
  });

  testWidgets('keeps a long message wrapping with the existing overflow behavior', (
    tester,
  ) async {
    const longMessage =
        '这是一条非常长的桌台错误信息，用来确认横幅仍然使用当前默认换行，而不是新增省略或最大行数限制。';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 180,
            child: DetailMessageBanner(
              message: longMessage,
              onRetry: () {},
            ),
          ),
        ),
      ),
    );

    final text = tester.widget<Text>(find.text(longMessage));
    expect(text.maxLines, isNull);
    expect(text.overflow, isNull);
    expect(text.softWrap, isNull);
    expect(find.text(longMessage), findsOneWidget);
    expect(tester.takeException(), isNull);

    final textRect = tester.getRect(find.text(longMessage));
    expect(textRect.height, greaterThan(12));
  });

  testWidgets('remains interactive without an ignoring IgnorePointer', (
    tester,
  ) async {
    var taps = 0;
    await _pumpBanner(
      tester,
      message: '服务器维护中',
      onRetry: () => taps++,
    );

    final retry = find.widgetWithText(TextButton, '重试');
    final ignoringAncestors = tester
        .widgetList<IgnorePointer>(
          find.ancestor(of: retry, matching: find.byType(IgnorePointer)),
        )
        .where((widget) => widget.ignoring);
    expect(ignoringAncestors, isEmpty);

    await tester.tap(retry);
    await tester.pump();
    expect(taps, 1);
  });
}

Future<void> _pumpBanner(
  WidgetTester tester, {
  required String message,
  VoidCallback? onRetry,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: DetailMessageBanner(
          message: message,
          onRetry: onRetry ?? () {},
        ),
      ),
    ),
  );
}

Finder _bannerMaterial() {
  return find.byWidgetPredicate(
    (widget) => widget is Material && widget.color == _bannerColor,
  );
}
