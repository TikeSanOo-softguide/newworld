import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'detail_characterization_harness.dart';

Future<void> _flushSettlement(WidgetTester tester) async {
  for (var index = 0; index < 4; index++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
  await settleDetailPumps(tester);
}

void _emitResult(DetailCharHarness harness) {
  harness.socket.trigger('desk:4:updateResult', {
    'round_id': 2,
    'result': 'banker',
    'userNetAmounts': {'42': 50},
  });
}

void main() {
  testWidgets('open-round settlement succeeds on the first Round finished read', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4);
    final confirmBefore = harness.client.confirmBetsCalls;
    harness.client.confirmBetsFinished = true;

    _emitResult(harness);
    await tester.pump();
    await _flushSettlement(tester);

    expect(harness.client.confirmBetsCalls, confirmBefore + 1);
  });

  testWidgets('open-round settlement retries until Round finished arrives', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4);
    final confirmBefore = harness.client.confirmBetsCalls;
    harness.client.unfinishedConfirmBetsRemaining = 1;
    harness.client.confirmBetsFinished = true;

    _emitResult(harness);
    await tester.pump();
    expect(harness.client.confirmBetsCalls, confirmBefore + 1);

    await tester.pump(const Duration(milliseconds: 400));
    await settleDetailPumps(tester);

    expect(harness.client.confirmBetsCalls, confirmBefore + 2);
  });

  testWidgets('open-round settlement stops after three unfinished reads', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4);
    final confirmBefore = harness.client.confirmBetsCalls;
    harness.client.confirmBetsAlwaysUnfinished = true;

    _emitResult(harness);
    await tester.pump();
    await _flushSettlement(tester);

    expect(harness.client.confirmBetsCalls, confirmBefore + 3);
  });

  testWidgets('post-settlement profile refresh applies the newer balance', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4);
    final profileBefore = harness.client.profileCalls;
    harness.client
      ..confirmBetsFinished = true
      ..profileBalance = 2150;

    _emitResult(harness);
    await tester.pump();
    await _flushSettlement(tester);

    expect(harness.client.profileCalls, profileBefore + 1);
    expect(find.text('总分:2150', findRichText: true), findsOneWidget);
    expect(find.byKey(const ValueKey('baccarat-balance-row')), findsOneWidget);
  });

  testWidgets('profile refresh succeeds on retry after a failed read', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4);
    final profileBefore = harness.client.profileCalls;
    harness.client
      ..confirmBetsFinished = true
      ..profileFailRemaining = 1
      ..profileBalance = 2300;

    _emitResult(harness);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await settleDetailPumps(tester);

    expect(harness.client.profileCalls, profileBefore + 2);
    expect(find.text('总分:2300', findRichText: true), findsOneWidget);
  });

  testWidgets('profile refresh stops after three failed reads', (tester) async {
    final harness = await openDetailChar(tester, deskId: 4);
    final profileBefore = harness.client.profileCalls;
    harness.client
      ..confirmBetsFinished = true
      ..profileFailRemaining = 3;

    _emitResult(harness);
    await tester.pump();
    await _flushSettlement(tester);

    expect(harness.client.profileCalls, profileBefore + 3);
    expect(find.text('总分:2000', findRichText: true), findsOneWidget);
  });
}
