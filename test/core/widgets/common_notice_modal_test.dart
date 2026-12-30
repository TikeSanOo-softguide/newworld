import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/core/widgets/common_notice_modal.dart';

void main() {
  testWidgets('CommonNoticeModal respects visible flag and renders lines', (
    tester,
  ) async {
    var confirmed = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommonNoticeModal(
            visible: false,
            paragraphs: const ['1.第一条', '2.第二条'],
            onConfirm: () => confirmed = true,
          ),
        ),
      ),
    );
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('确认'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommonNoticeModal(
            visible: true,
            paragraphs: const ['1.第一条', '2.第二条'],
            onConfirm: () => confirmed = true,
          ),
        ),
      ),
    );
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('1.第一条'), findsOneWidget);
    expect(find.text('2.第二条'), findsOneWidget);

    await tester.tap(find.text('确认'));
    await tester.pump();
    expect(confirmed, isTrue);
  });

  testWidgets(
    'CommonNoticeModal splits multiline message and scrolls on small screen',
    (tester) async {
      tester.view.physicalSize = const Size(360, 420);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showCommonNoticeModal(
                  context: context,
                  message:
                      '1.請認準公司網址www.8842035.com,www.8842033.com,www.8843018.com其他均與本公司無關\n'
                      '2.為了您的資金安全，請保管好自己的代理、會員及新信密碼，盡量使用字母加數字組成的復雜密碼\n'
                      '3.由於銀行卡,微信,支付寶轉賬越來越困難，請各位咨詢客服下載數字錢包，使用Usdt與公司轉賬.Usdt安全，隱密，不受任何政府管制。1Usdt=1美元。國內客戶需要找當地地下U商，買賣Usdt或與公司負責。強烈建議：不要使用裝有反詐中心的手機下載錢包。',
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      expect(find.textContaining('1.請認準公司網址'), findsOneWidget);
      expect(find.text('确认'), findsOneWidget);

      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
    },
  );
}
