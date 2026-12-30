import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/widgets/amount_metric.dart';

void main() {
  Future<void> pumpMetric(
    WidgetTester tester, {
    required bool compact,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 180,
              child: AmountMetric(
                label: '总分',
                value: '1500',
                compact: compact,
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('compact amount metric keeps the existing compact run', (
    tester,
  ) async {
    await pumpMetric(tester, compact: true);

    final fitted = tester.widget<FittedBox>(find.byType(FittedBox));
    expect(fitted.alignment, Alignment.centerLeft);
    expect(fitted.fit, BoxFit.scaleDown);

    final rich = tester.widget<RichText>(find.byType(RichText));
    final span = rich.text as TextSpan;
    expect(span.text, '总分:1500');
    expect(span.style?.color, Colors.white);
    expect(span.style?.fontSize, 17);
    expect(span.style?.fontWeight, FontWeight.w500);
    expect(span.style?.height, 1);
    expect(find.text('总分:1500', findRichText: true), findsOneWidget);
  });

  testWidgets('normal amount metric keeps the existing large run', (
    tester,
  ) async {
    await pumpMetric(tester, compact: false);

    final fitted = tester.widget<FittedBox>(find.byType(FittedBox));
    expect(fitted.alignment, Alignment.centerLeft);
    expect(fitted.fit, BoxFit.scaleDown);

    final rich = tester.widget<RichText>(find.byType(RichText));
    final span = rich.text as TextSpan;
    expect(span.text, '总分:1500');
    expect(span.style?.color, Colors.white);
    expect(span.style?.fontSize, 24);
    expect(span.style?.fontWeight, FontWeight.w600);
    expect(span.style?.height, 1);
    expect(find.text('总分:1500', findRichText: true), findsOneWidget);
  });
}
