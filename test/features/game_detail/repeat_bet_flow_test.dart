import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:newsworld/core/network/api_client.dart';
import 'package:newsworld/core/storage/secure_storage.dart';
import 'package:newsworld/features/game_detail/baccarat_detail_repository.dart';
import 'package:newsworld/features/game_detail/detail_status_notice.dart';
import 'package:newsworld/features/game_detail/game_table_detail_page.dart';
import 'package:newsworld/features/game_detail/repeat_bet.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_roadmap_panel.dart';
import 'package:newsworld/features/lobby/realtime/lobby_socket_service.dart';
import 'package:newsworld/features/preload/lobby_preload.dart';

void main() {
  test('ledger stake text keeps decimal amounts', () {
    expect(parseRepeatStakeText('闲: 50.00, 庄: 100.50'), {
      '闲': 50.00,
      '庄': 100.50,
    });
  });

  test(
    'recent stakes query the desk id and drop rows that cannot be repeated',
    () async {
      final client = _LedgerClient();
      final repository = BaccaratDetailRepository(
        ApiClient(client: client, baseUrl: 'https://api.example.test/api'),
      );

      final rows = await repository.recentDeskStakes(
        token: 'member-jwt',
        deskId: 4,
      );

      expect(client.query, {'tableNo': '4', 'page': '1', 'limit': '20'});
      expect(client.query.containsKey('startDate'), isFalse);
      expect(rows.single.deskName, 'A1/24933/1');
      expect(rows.single.betName, '闲: 50, 庄: 100');
    },
  );

  testWidgets(
    'socket result reaches settlement chips while dealt cards are visible',
    (tester) async {
      final harness = await _openDesk(tester, confirmed: true);
      final chip = find.byKey(const ValueKey('settlement-chip-image-1'));
      final staticChip = find.byKey(const ValueKey('zone-chip-1'));
      expect(staticChip, findsOneWidget);

      harness.socket.trigger('desk:4:dealCard', {
        'cards': {
          'player': {'p1': 'S2', 'p2': 'H3'},
          'banker': {'b1': 'D4', 'b2': 'C5'},
        },
      });
      await tester.pump();
      expect(find.byKey(const ValueKey('card-p1')), findsOneWidget);

      harness.socket.trigger('desk:4:updateResult', {
        'round_id': 2,
        'result': 'player',
      });
      await tester.pump();
      expect(chip, findsOneWidget);
      expect(find.byKey(const ValueKey('card-p1')), findsOneWidget);
      final start = tester.getTopLeft(chip);

      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 1000));
      expect(tester.getTopLeft(chip).dy, greaterThan(start.dy + 20));
      expect(find.byKey(const ValueKey('card-p1')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'settlement chips still move when Round finished clears bets mid-result',
    (tester) async {
      final harness = await _openDesk(tester, confirmed: true);
      final chip = find.byKey(const ValueKey('settlement-chip-image-1'));

      harness.socket.trigger('desk:4:dealCard', {
        'cards': {
          'player': {'p1': 'S2', 'p2': 'H3'},
          'banker': {'b1': 'D4', 'b2': 'C5'},
        },
      });
      await tester.pump();

      harness.client.status = 'finished';
      harness.socket.trigger('desk:4:updateStatus', {'status': 'finished'});
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.byKey(const ValueKey('zone-chip-1')), findsOneWidget);

      harness.socket.trigger('desk:4:updateResult', {
        'round_id': 2,
        'result': 'player',
      });
      await tester.pump();
      expect(chip, findsOneWidget);
      final start = tester.getTopLeft(chip);

      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 1000));
      expect(tester.getTopLeft(chip).dy, greaterThan(start.dy + 20));
      expect(find.byKey(const ValueKey('card-p1')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '续投 stages only this desk, then the existing confirm posts once',
    (tester) async {
      final harness = await _openDesk(tester);
      final client = harness.client;
      final socket = harness.socket;

      await _openBetting(tester, client, socket, deskId: 4);
      await _tapRepeat(tester);
      expect(find.text(noPreviousBetNotice), findsOneWidget);
      expect(
        tester.widget<Text>(find.text(noPreviousBetNotice)).style?.color,
        detailRepeatNoticeColor,
      );
      expect(find.byKey(const ValueKey('zone-chip-1')), findsNothing);
      expect(client.betCount, 0);
      expect(client.ledgerQueries.single['tableNo'], '4');
      await tester.pump(const Duration(seconds: 2));
      expect(find.text(noPreviousBetNotice), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1100));
      expect(find.text(noPreviousBetNotice), findsNothing);

      await _stageAndConfirm(tester, resultId: 1, zoneLabel: '闲');
      expect(find.text('下注成功'), findsOneWidget);
      expect(find.text('总分:1950', findRichText: true), findsOneWidget);
      expect(find.text('投注:50', findRichText: true), findsOneWidget);
      expect(find.byKey(const ValueKey('zone-confirm-1')), findsNothing);
      expect(client.betCount, 1);
      expect(_betBody(client.betRequests.single), {
        'last_round': 2,
        'bets': [
          {'result_id': 1, 'amount': 50, 'image': '/images/coins/50chip.png'},
        ],
      });
      expect(client.betRequests.single.headers['x-csrf-token'], 'csrf-token');

      final ledgerBeforeClose = client.ledgerCount;
      socket.trigger('desk:4:updateTimer', 0);
      await tester.pump();
      await _tapRepeat(tester);
      expect(find.text(alreadyBetRepeatNotice), findsOneWidget);
      expect(client.ledgerCount, ledgerBeforeClose);
      expect(client.betCount, 1);
      expect(find.byKey(const ValueKey('zone-confirm-1')), findsNothing);

      client
        ..roundId = 3
        ..roundNo = 2
        ..status = 'betting'
        ..seconds = 20
        ..profileBalance = 1950
        ..failNextLedger = true;
      socket.trigger('desk:4:updateStatus', 'dealing');
      await tester.pump();
      socket.trigger('desk:4:updateStatus', 'betting');
      socket.trigger('desk:4:updateTimer', 20);
      await _settlePumps(tester);
      await tester.pump(const Duration(seconds: 2));

      expect(find.text('投注:0', findRichText: true), findsOneWidget);
      expect(find.text('总分:1950', findRichText: true), findsOneWidget);
      await _tapRepeat(tester);
      expect(_zoneAmount(tester, 1), '50');
      expect(find.byKey(const ValueKey('zone-confirm-1')), findsOneWidget);
      expect(find.text('总分:1950', findRichText: true), findsOneWidget);
      expect(find.text('投注:0', findRichText: true), findsOneWidget);
      expect(client.betCount, 1);
      expect(client.cancelCount, 0);

      await tester.tap(find.byKey(const ValueKey('zone-cancel-1')));
      await tester.pump();
      expect(find.byKey(const ValueKey('zone-chip-1')), findsNothing);
      expect(client.betCount, 1);
      expect(client.cancelCount, 0);

      client
        ..includePrevious = true
        ..previousBet = '闲: 50';
      final gate = Completer<void>();
      client.holdLedger = gate;
      final ledgerAtRapid = client.ledgerCount;
      await tester.tap(find.text('续投'));
      await tester.pump();
      expect(find.text('续投'), findsNothing);
      gate.complete();
      await _settlePumps(tester);
      expect(client.ledgerCount, ledgerAtRapid + 1);
      expect(client.ledgerQueries.last['tableNo'], '4');
      expect(_zoneAmount(tester, 1), '50');
      expect(client.betCount, 1);

      await tester.tap(find.text('续投'));
      await _settlePumps(tester);
      expect(_zoneAmount(tester, 1), '50');

      client
        ..status5 = 'betting'
        ..seconds5 = 20;
      await _switchTo(tester, 'A2');
      expect(find.text('A2'), findsOneWidget);
      expect(find.byKey(const ValueKey('zone-chip-1')), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await _tapRepeat(tester);
      expect(find.text(noPreviousBetNotice), findsOneWidget);
      expect(
        tester.widget<Text>(find.text(noPreviousBetNotice)).style?.color,
        detailRepeatNoticeColor,
      );
      expect(client.ledgerQueries.last['tableNo'], '5');
      expect(find.byKey(const ValueKey('zone-chip-1')), findsNothing);
      expect(client.betCount, 1);

      client
        ..status = 'betting'
        ..seconds = 20;
      await _switchTo(tester, 'A1');
      expect(find.text('A1'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await _tapRepeat(tester);
      expect(_zoneAmount(tester, 1), '50');
      expect(find.text('投注:0', findRichText: true), findsOneWidget);
      expect(find.text('总分:1950', findRichText: true), findsOneWidget);
      expect(client.ledgerQueries.last['tableNo'], '4');
      expect(client.betCount, 1);

      socket.trigger('member_balance:change', {'userId': 15, 'balance': 10});
      await tester.pump();
      expect(find.text('总分:10', findRichText: true), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('zone-confirm-1')));
      await _settlePumps(tester);
      expect(find.text('余额不足，下注失败'), findsOneWidget);
      expect(client.betCount, 1);
      expect(_zoneAmount(tester, 1), '50');
      expect(find.text('投注:0', findRichText: true), findsOneWidget);

      socket.trigger('member_balance:change', {'userId': 15, 'balance': 1950});
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('zone-confirm-1')));
      await _settlePumps(tester);
      expect(find.text('下注成功'), findsOneWidget);
      expect(client.betCount, 2);
      expect(_betBody(client.betRequests.last), {
        'last_round': 3,
        'bets': [
          {'result_id': 1, 'amount': 50, 'image': '/images/coins/50chip.png'},
        ],
      });
      expect(find.text('投注:50', findRichText: true), findsOneWidget);
      expect(find.text('总分:1900', findRichText: true), findsOneWidget);
      expect(find.byKey(const ValueKey('zone-confirm-1')), findsNothing);

      final ledgerAfterConfirm = client.ledgerCount;
      await _tapRepeat(tester);
      expect(find.text(alreadyBetRepeatNotice), findsOneWidget);
      expect(
        tester.widget<Text>(find.text(alreadyBetRepeatNotice)).style?.color,
        detailRepeatNoticeColor,
      );
      expect(client.ledgerCount, ledgerAfterConfirm);
      expect(client.betCount, 2);
      expect(_zoneAmount(tester, 1), '50');
      expect(find.byKey(const ValueKey('zone-confirm-1')), findsNothing);
      expect(find.text('投注:50', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('续投 restores every position without stacking extra taps', (
    tester,
  ) async {
    final harness = await _openDesk(tester);
    final client = harness.client;
    await _openBetting(tester, harness.client, harness.socket, deskId: 4);

    await _stageAndConfirm(tester, resultId: 1, zoneLabel: '闲');
    await tester.scrollUntilVisible(
      find.bySemanticsLabel('筹码 100'),
      80,
      scrollable: find.descendant(
        of: find.byKey(const ValueKey('baccarat-chip-selector')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(find.bySemanticsLabel('筹码 100'));
    await tester.pump();
    await _stageAndConfirm(tester, resultId: 2, zoneLabel: '庄');
    expect(client.betCount, 2);
    expect(find.text('投注:150', findRichText: true), findsOneWidget);

    client
      ..roundId = 3
      ..roundNo = 2
      ..status = 'betting'
      ..seconds = 20
      ..profileBalance = client.remainingBalance
      ..includePrevious = true
      ..previousBet = '闲: 50.00, 庄: 100.00';
    harness.socket.trigger('desk:4:updateStatus', 'dealing');
    await tester.pump();
    harness.socket.trigger('desk:4:updateStatus', 'betting');
    harness.socket.trigger('desk:4:updateTimer', 20);
    await _settlePumps(tester);
    await tester.pump(const Duration(seconds: 2));

    await _tapRepeat(tester);
    expect(_zoneAmount(tester, 1), '50');
    expect(_zoneAmount(tester, 2), '100');
    expect(find.text('投注:0', findRichText: true), findsOneWidget);
    expect(
      find.text('总分:${client.profileBalance}', findRichText: true),
      findsOneWidget,
    );

    await tester.tap(find.text('续投'));
    await _settlePumps(tester);
    expect(_zoneAmount(tester, 1), '50');
    expect(_zoneAmount(tester, 2), '100');

    await tester.tap(find.byKey(const ValueKey('zone-cancel-1')));
    await tester.pump();
    expect(find.byKey(const ValueKey('zone-chip-1')), findsNothing);
    expect(_zoneAmount(tester, 2), '100');
    expect(client.betCount, 2);
    expect(client.cancelCount, 0);

    await tester.tap(find.byKey(const ValueKey('zone-cancel-2')));
    await tester.pump();
    expect(find.byKey(const ValueKey('zone-chip-2')), findsNothing);

    await _tapRepeat(tester);
    await tester.tap(find.byKey(const ValueKey('zone-confirm-2')));
    await _settlePumps(tester);
    expect(client.betCount, 3);
    expect(_betBody(client.betRequests.last)['bets'], [
      {'result_id': 2, 'amount': 100, 'image': '/images/coins/100chip.png'},
    ]);
    expect(_zoneAmount(tester, 1), '50');
    expect(find.byKey(const ValueKey('zone-confirm-2')), findsNothing);

    final ledgerAfterConfirm = client.ledgerCount;
    await _tapRepeat(tester);
    expect(find.text(alreadyBetRepeatNotice), findsOneWidget);
    expect(client.ledgerCount, ledgerAfterConfirm);
    expect(_zoneAmount(tester, 1), '50');
    expect(client.betCount, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a lookup that finishes after betting closes still previews', (
    tester,
  ) async {
    final harness = await _openDesk(tester);
    final client = harness.client;
    await _openBetting(tester, harness.client, harness.socket, deskId: 4);
    await _stageAndConfirm(tester, resultId: 1, zoneLabel: '闲');

    client
      ..roundId = 3
      ..roundNo = 2
      ..status = 'betting'
      ..seconds = 20
      ..profileBalance = client.remainingBalance
      ..includePrevious = true
      ..previousBet = '闲: 50';
    harness.socket.trigger('desk:4:updateStatus', 'dealing');
    await tester.pump();
    harness.socket.trigger('desk:4:updateStatus', 'betting');
    harness.socket.trigger('desk:4:updateTimer', 20);
    await _settlePumps(tester);
    await tester.pump(const Duration(seconds: 2));

    final gate = Completer<void>();
    client.holdLedger = gate;
    final bets = client.betCount;
    await tester.tap(find.text('续投'));
    await tester.pump();
    harness.socket.trigger('desk:4:updateTimer', 0);
    await tester.pump();
    gate.complete();
    await _settlePumps(tester);

    expect(_zoneAmount(tester, 1), '50');
    expect(find.text('投注:0', findRichText: true), findsOneWidget);
    expect(find.text('总分:1950', findRichText: true), findsOneWidget);
    expect(client.betCount, bets);
    await tester.tap(find.byKey(const ValueKey('zone-confirm-1')));
    await _settlePumps(tester);
    expect(find.text('停止下注'), findsOneWidget);
    expect(client.betCount, bets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('续投 previews in dealing, finished, and a closed countdown', (
    tester,
  ) async {
    final harness = await _openDesk(tester);
    final client = harness.client;
    final socket = harness.socket;
    await _openBetting(tester, client, socket, deskId: 4);

    Future<void> expectNoPrevious(String status, {int? seconds}) async {
      if (seconds != null) {
        socket.trigger('desk:4:updateTimer', seconds);
      } else {
        socket.trigger('desk:4:updateStatus', status);
      }
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      final ledger = client.ledgerCount;
      final bets = client.betCount;
      await _tapRepeat(tester);
      expect(find.text(noPreviousBetNotice), findsOneWidget);
      expect(find.byKey(const ValueKey('zone-chip-1')), findsNothing);
      expect(client.ledgerCount, ledger + 1);
      expect(client.betCount, bets);
    }

    await expectNoPrevious('betting', seconds: 0);
    await expectNoPrevious('dealing');
    await expectNoPrevious('finished');
    for (var index = 0; index < 8; index++) {
      await tester.pump(const Duration(milliseconds: 400));
    }

    client
      ..status = 'betting'
      ..seconds = 20;
    socket.trigger('desk:4:updateStatus', 'betting');
    socket.trigger('desk:4:updateTimer', 20);
    await _settlePumps(tester);
    await tester.pump(const Duration(seconds: 2));
    await _stageAndConfirm(tester, resultId: 1, zoneLabel: '闲');
    client
      ..roundId = 3
      ..roundNo = 2
      ..status = 'betting'
      ..seconds = 20
      ..profileBalance = client.remainingBalance
      ..includePrevious = true
      ..previousBet = '闲: 50, 庄: 100';
    socket.trigger('desk:4:updateStatus', 'dealing');
    await tester.pump();
    socket.trigger('desk:4:updateStatus', 'betting');
    socket.trigger('desk:4:updateTimer', 20);
    await _settlePumps(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('投注:0', findRichText: true), findsOneWidget);

    Future<void> preview(String status, String closedNotice) async {
      socket.trigger('desk:4:updateStatus', status);
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      final bets = client.betCount;
      final balance = find.text('总分:1950', findRichText: true);
      await _tapRepeat(tester);
      expect(_zoneAmount(tester, 1), '50');
      expect(_zoneAmount(tester, 2), '100');
      expect(find.text('投注:0', findRichText: true), findsOneWidget);
      expect(balance, findsOneWidget);
      expect(client.betCount, bets);
      await tester.tap(find.text('续投'));
      await _settlePumps(tester);
      expect(_zoneAmount(tester, 1), '50');
      expect(_zoneAmount(tester, 2), '100');
      await tester.tap(find.byKey(const ValueKey('zone-confirm-1')));
      await _settlePumps(tester);
      expect(find.text(closedNotice), findsOneWidget);
      expect(client.betCount, bets);
      await tester.tap(find.byKey(const ValueKey('zone-cancel-1')));
      await tester.tap(find.byKey(const ValueKey('zone-cancel-2')));
      await tester.pump();
    }

    await preview('dealing', '停止下注');
    await preview('finished', '等待发牌');
    for (var index = 0; index < 8; index++) {
      await tester.pump(const Duration(milliseconds: 400));
    }

    socket.trigger('desk:4:updateStatus', 'betting');
    socket.trigger('desk:4:updateTimer', 20);
    await _settlePumps(tester);
    await tester.pump(const Duration(seconds: 2));
    await _tapRepeat(tester);
    expect(_zoneAmount(tester, 1), '50');
    final bets = client.betCount;
    await tester.tap(find.byKey(const ValueKey('zone-confirm-1')));
    await _settlePumps(tester);
    expect(find.text('下注成功'), findsOneWidget);
    expect(client.betCount, bets + 1);
    expect(_betBody(client.betRequests.last)['last_round'], 3);

    socket.trigger('desk:4:updateStatus', 'dealing');
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    final ledgerAfterBet = client.ledgerCount;
    await _tapRepeat(tester);
    expect(find.text(alreadyBetRepeatNotice), findsOneWidget);
    expect(client.ledgerCount, ledgerAfterBet);
    expect(client.betCount, bets + 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'empty previous bets show the notice for every session, round, and stage',
    (tester) async {
      const cases = <({int session, int round, String status, int seconds})>[
        (session: 1, round: 0, status: 'active', seconds: 0),
        (session: 1, round: 0, status: 'betting', seconds: 20),
        (session: 1, round: 0, status: 'dealing', seconds: 0),
        (session: 1, round: 0, status: 'finished', seconds: 0),
        (session: 2, round: 0, status: 'dealing', seconds: 0),
        (session: 2, round: 8, status: 'betting', seconds: 12),
        (session: 5, round: 1, status: 'active', seconds: 0),
        (session: 8, round: 15, status: 'finished', seconds: 0),
      ];

      for (final item in cases) {
        final harness = await _openDesk(
          tester,
          sessionNo: item.session,
          roundNo: item.round,
          status: item.status,
          seconds: item.seconds,
        );
        await _settlePumps(tester);
        expect(
          find.text('${item.session}靴-${item.round}局'),
          findsOneWidget,
        );
        final ledger = harness.client.ledgerCount;
        await _tapRepeat(tester);
        expect(find.text(noPreviousBetNotice), findsOneWidget);
        expect(find.byKey(const ValueKey('zone-chip-1')), findsNothing);
        expect(find.text('投注:0', findRichText: true), findsOneWidget);
        expect(find.text('总分:2000', findRichText: true), findsOneWidget);
        expect(harness.client.ledgerCount, ledger + 1);
        expect(harness.client.betCount, 0);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'session 1 round 0 restores an earlier stake and does not submit while waiting',
    (tester) async {
      final harness = await _openDesk(
        tester,
        sessionNo: 1,
        roundNo: 0,
        status: 'active',
        includePrevious: true,
        previousDeskName: 'A1/9/40',
        previousBet: '闲: 50, 庄: 100',
      );
      await _settlePumps(tester);
      expect(find.text('1靴-0局'), findsOneWidget);

      await _tapRepeat(tester);
      expect(find.text(noPreviousBetNotice), findsNothing);
      expect(_zoneAmount(tester, 1), '50');
      expect(_zoneAmount(tester, 2), '100');
      expect(find.text('投注:0', findRichText: true), findsOneWidget);
      expect(find.text('总分:2000', findRichText: true), findsOneWidget);
      expect(harness.client.betCount, 0);

      await tester.tap(find.text('续投'));
      await _settlePumps(tester);
      expect(_zoneAmount(tester, 1), '50');
      expect(_zoneAmount(tester, 2), '100');

      await tester.tap(find.byKey(const ValueKey('zone-confirm-1')));
      await _settlePumps(tester);
      expect(find.text('等待发牌'), findsOneWidget);
      expect(harness.client.betCount, 0);
      expect(find.text('投注:0', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a confirmed bet blocks 续投 at session 1 round 0 while waiting', (
    tester,
  ) async {
    final harness = await _openDesk(
      tester,
      sessionNo: 1,
      roundNo: 0,
      status: 'active',
      confirmed: true,
    );
    await _settlePumps(tester);
    await tester.pump(const Duration(seconds: 2));

    final ledger = harness.client.ledgerCount;
    await _tapRepeat(tester);
    expect(find.text(alreadyBetRepeatNotice), findsOneWidget);
    expect(find.text(noPreviousBetNotice), findsNothing);
    expect(find.text('投注:50', findRichText: true), findsOneWidget);
    expect(harness.client.ledgerCount, ledger);
    expect(harness.client.betCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'session 1 round 0 wait uses the roadmap notice when the open round is missing',
    (tester) async {
      final harness = await _openDesk(
        tester,
        sessionNo: 1,
        status: 'active',
        includeCurrent: false,
        omitLastRound: true,
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('1靴-0局'), findsOneWidget);
      expect(find.text('等待'), findsWidgets);

      final ledger = harness.client.ledgerCount;
      await _tapRepeat(tester);
      _expectRoadNotice(tester, noPreviousBetNotice);
      expect(
        tester.widget<Text>(find.text(noPreviousBetNotice)).style?.color,
        detailRepeatNoticeColor,
      );
      expect(find.byKey(const ValueKey('zone-chip-1')), findsNothing);
      expect(find.text('投注:0', findRichText: true), findsOneWidget);
      expect(find.text('总分:2000', findRichText: true), findsOneWidget);
      expect(harness.client.ledgerCount, ledger + 1);
      expect(harness.client.betCount, 0);

      await tester.pump(const Duration(seconds: 2));
      _expectRoadNotice(tester, noPreviousBetNotice);
      await tester.pump(const Duration(milliseconds: 1100));
      expect(find.text(noPreviousBetNotice), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a missing open round still shows the empty notice for another session',
    (tester) async {
      final harness = await _openDesk(
        tester,
        sessionNo: 4,
        status: 'active',
        includeCurrent: false,
        omitLastRound: true,
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('4靴-0局'), findsOneWidget);
      expect(find.text('等待'), findsWidgets);

      await _tapRepeat(tester);
      _expectRoadNotice(tester, noPreviousBetNotice);
      expect(harness.client.ledgerCount, 1);
      expect(harness.client.betCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a missing open round restores an earlier stake instead of the empty notice',
    (tester) async {
      final harness = await _openDesk(
        tester,
        sessionNo: 1,
        status: 'active',
        includeCurrent: false,
        includePrevious: true,
        previousDeskName: 'A1/9/40',
        previousBet: '闲: 50',
        omitLastRound: true,
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('1靴-0局'), findsOneWidget);

      await _tapRepeat(tester);
      expect(find.text(noPreviousBetNotice), findsNothing);
      expect(_zoneAmount(tester, 1), '50');
      expect(find.text('投注:0', findRichText: true), findsOneWidget);
      expect(harness.client.betCount, 0);
      expect(harness.client.ledgerCount, 1);

      await tester.tap(find.byKey(const ValueKey('zone-confirm-1')));
      await _settlePumps(tester);
      expect(find.text('等待发牌'), findsOneWidget);
      expect(harness.client.betCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('cancelling the confirmed bet keeps it out of the next repeat', (
    tester,
  ) async {
    final harness = await _openDesk(tester);
    final client = harness.client;
    await _openBetting(tester, harness.client, harness.socket, deskId: 4);
    await _stageAndConfirm(tester, resultId: 1, zoneLabel: '闲');

    await tester.tap(find.text('取消').first);
    await _settlePumps(tester);
    expect(find.text('成功取消下注'), findsOneWidget);
    expect(client.cancelCount, 1);
    expect(find.text('投注:0', findRichText: true), findsOneWidget);

    client
      ..roundId = 3
      ..roundNo = 2
      ..status = 'betting'
      ..seconds = 20
      ..profileBalance = client.remainingBalance
      ..includePrevious = false;
    harness.socket.trigger('desk:4:updateStatus', 'dealing');
    await tester.pump();
    harness.socket.trigger('desk:4:updateStatus', 'betting');
    harness.socket.trigger('desk:4:updateTimer', 20);
    await _settlePumps(tester);
    await tester.pump(const Duration(seconds: 2));

    await _tapRepeat(tester);
    expect(find.text(noPreviousBetNotice), findsOneWidget);
    expect(find.byKey(const ValueKey('zone-chip-1')), findsNothing);
    expect(client.betCount, 1);
    expect(tester.takeException(), isNull);
  });
}

Future<({_RepeatClient client, _FlowSocket socket})> _openDesk(
  WidgetTester tester, {
  int sessionNo = 24933,
  int roundNo = 1,
  int roundId = 2,
  String status = 'active',
  int seconds = 0,
  bool includeCurrent = true,
  bool includePrevious = false,
  String? previousDeskName,
  String previousBet = '闲: 50',
  bool confirmed = false,
  bool omitLastRound = false,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final socket = _FlowSocket();
  final service = LobbySocketService(
    apiBaseUrl: 'https://api.example.test/api',
    socketFactory: (_, _) => socket,
  );
  final client = _RepeatClient()
    ..sessionNo = sessionNo
    ..roundNo = roundNo
    ..roundId = roundId
    ..status = status
    ..seconds = seconds
    ..includeCurrent = includeCurrent
    ..includePrevious = includePrevious
    ..previousDeskName = previousDeskName
    ..previousBet = previousBet
    ..omitLastRound = omitLastRound;
  if (confirmed) {
    client.confirmedByRound[roundId] = {
      'player': {'result_id': 1, 'amount': 50, 'image': ''},
    };
  }
  addTearDown(service.dispose);
  service.connect(token: 'member-jwt', deskIds: const [4, 5]);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(
          ApiClient(client: client, baseUrl: 'https://api.example.test/api'),
        ),
        secureStorageProvider.overrideWithValue(_FlowStorage()),
        lobbySocketServiceProvider.overrideWithValue(service),
        lobbyPreloadProvider.overrideWith(_FlowPreload.new),
      ],
      child: const MaterialApp(home: GameTableDetailPage(deskId: 4)),
    ),
  );
  await _settlePumps(tester);
  expect(find.text('A1'), findsOneWidget);
  return (client: client, socket: socket);
}

Future<void> _openBetting(
  WidgetTester tester,
  _RepeatClient client,
  _FlowSocket socket, {
  required int deskId,
}) async {
  // Betting-start reloads the desk from HTTP. Keep the mock clock aligned
  // with the socket event so the reload does not restore the closed state.
  if (deskId == 4) {
    client
      ..status = 'betting'
      ..seconds = 20;
  } else {
    client
      ..status5 = 'betting'
      ..seconds5 = 20;
  }
  socket.trigger('desk:$deskId:updateStatus', 'betting');
  socket.trigger('desk:$deskId:updateTimer', 20);
  await tester.pump();
  await tester.pump(const Duration(seconds: 2));
}

Future<void> _stageAndConfirm(
  WidgetTester tester, {
  required int resultId,
  required String zoneLabel,
}) async {
  await tester.tap(
    find
        .ancestor(of: find.text(zoneLabel), matching: find.byType(InkWell))
        .first,
  );
  await tester.pump();
  expect(find.byKey(ValueKey('zone-confirm-$resultId')), findsOneWidget);
  await tester.tap(find.byKey(ValueKey('zone-confirm-$resultId')));
  await _settlePumps(tester);
}

Future<void> _tapRepeat(WidgetTester tester) async {
  await tester.tap(find.text('续投'));
  await _settlePumps(tester);
}

Future<void> _switchTo(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('切换台桌'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
  await tester.tap(find.text(label));
  await _settlePumps(tester);
}

Future<void> _settlePumps(WidgetTester tester) async {
  for (var index = 0; index < 16; index++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

String _zoneAmount(WidgetTester tester, int resultId) {
  final widget = tester.widget<Text>(
    find.byKey(ValueKey('zone-amount-$resultId')),
  );
  return widget.data ?? '';
}

void _expectRoadNotice(WidgetTester tester, String notice) {
  expect(
    find.descendant(
      of: find.byType(BaccaratRoadmapPanel),
      matching: find.text(notice),
    ),
    findsOneWidget,
  );
}

Map<String, dynamic> _betBody(http.Request request) {
  return Map<String, dynamic>.from(jsonDecode(request.body) as Map);
}

class _LedgerClient extends http.BaseClient {
  Map<String, String> query = const {};

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    query = request.url.queryParameters;
    return _json({
      'success': true,
      'data': {
        'memberReports': [
          {'row_kind': 'wallet', 'desk_name': 'A1/24933/9', 'bet_name': '闲: 1'},
          {
            'row_kind': 'bet',
            'desk_name': 'A1/24933/8',
            'bet_name': '闲: 20',
            'cancel_flg': true,
          },
          {'row_kind': 'bet', 'desk_name': 'A1/24933/7', 'bet_name': '   '},
          {
            'row_kind': 'bet',
            'desk_name': 'A1/24933/1',
            'bet_name': '闲: 50, 庄: 100',
          },
        ],
      },
    });
  }
}

class _RepeatClient extends http.BaseClient {
  final List<http.BaseRequest> requests = [];
  int roundId = 2;
  int roundNo = 1;
  int sessionNo = 24933;
  String? previousDeskName;
  bool omitLastRound = false;
  int round5Id = 20;
  int round5No = 1;
  String status = 'active';
  int seconds = 0;
  String status5 = 'active';
  int seconds5 = 0;
  num profileBalance = 2000;
  num remainingBalance = 2000;
  String previousBet = '闲: 50';
  bool includePrevious = false;
  bool includeCurrent = true;
  bool failNextLedger = false;
  Completer<void>? holdLedger;
  final Map<int, Map<String, Map<String, dynamic>>> confirmedByRound = {};

  int get betCount => requests
      .where((request) => request.url.path == '/api/user/bet_results')
      .length;

  int get cancelCount => requests
      .where((request) => request.url.path == '/api/user/cancle_bet_results')
      .length;

  int get ledgerCount => requests
      .where((request) => request.url.path == '/api/user/member_ledger')
      .length;

  List<http.Request> get betRequests => requests
      .where((request) => request.url.path == '/api/user/bet_results')
      .cast<http.Request>()
      .toList();

  List<Map<String, String>> get ledgerQueries => requests
      .where((request) => request.url.path == '/api/user/member_ledger')
      .map((request) => request.url.queryParameters)
      .toList();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    if (request.url.path == '/api/user/member_ledger') {
      final gate = holdLedger;
      holdLedger = null;
      if (gate != null) await gate.future;
      if (failNextLedger) {
        failNextLedger = false;
        return _json({'success': false, 'message': '失败|||down'}, status: 500);
      }
      return _json({
        'success': true,
        'data': {
          'memberReports': _ledgerRows(request.url.queryParameters['tableNo']),
        },
      });
    }
    if (request.url.path == '/api/user/bet_results') {
      return _json(_acceptBet(request as http.Request));
    }
    if (request.url.path == '/api/user/cancle_bet_results') {
      final body = jsonDecode((request as http.Request).body) as Map;
      confirmedByRound.remove(body['last_round']);
      remainingBalance = profileBalance;
      return _json({'success': true});
    }
    final confirm = RegExp(r'^/api/user/confirm_bets/(\d+)$')
        .firstMatch(request.url.path);
    if (confirm != null) {
      final round = int.parse(confirm.group(1)!);
      if (status == 'finished') {
        return _json({
          'success': true,
          'message': '牌局已结束|||Round finished',
          'data': {'confirmedBets': const {}, 'totalBetAmount': 0},
        });
      }
      final stored = confirmedByRound[round];
      final total = stored == null
          ? 0
          : stored.values.fold<num>(
              0,
              (sum, bet) => sum + (bet['amount'] as num),
            );
      return _json({
        'success': true,
        'message': '已确认注单获取成功|||Confirmed bets fetched successfully',
        'data': {'confirmedBets': stored ?? const {}, 'totalBetAmount': total},
      });
    }
    final pool = RegExp(r'^/api/user/round_pool_totals/(\d+)$')
        .firstMatch(request.url.path);
    if (pool != null) {
      return _json({
        'success': true,
        'data': {
          'round_id': int.parse(pool.group(1)!),
          'pool_type': 'baccarat',
          'totals': const {},
          'display_totals': const {},
        },
      });
    }
    final body = switch ('${request.method} ${request.url.path}') {
      'GET /api/user/desks' => {
        'success': true,
        'data': {
          'desks': [
            _deskJson(id: 4, name: 'A1', roundId: roundId, roundNo: roundNo),
            _deskJson(id: 5, name: 'A2', roundId: round5Id, roundNo: round5No),
          ],
        },
      },
      'GET /api/user/results_by_desk/4' ||
      'GET /api/user/results_by_desk/5' => {
        'success': true,
        'data': {
          'results': [
            {'id': 1, 'key': 'player', 'name': '闲', 'ratio': 1, 'position': 1},
            {
              'id': 2,
              'key': 'banker',
              'name': '庄',
              'ratio': 0.95,
              'position': 2,
            },
            {'id': 3, 'key': 'tie', 'name': '和', 'ratio': 8, 'position': 3},
          ],
        },
      },
      'GET /api/user/last_round_status/4' => {
        'success': true,
        'data': {
          'lastRound': {'status': status},
          'remaining_seconds': seconds,
        },
      },
      'GET /api/user/last_round_status/5' => {
        'success': true,
        'data': {
          'lastRound': {'status': status5},
          'remaining_seconds': seconds5,
        },
      },
      'GET /api/user/profile' => {
        'success': true,
        'data': {
          'user': {'balance': profileBalance},
        },
      },
      'PATCH /api/user/room' => {'success': true},
      _ => throw StateError(
        'Unexpected API request: ${request.method} ${request.url}',
      ),
    };
    return _json(body);
  }

  List<Map<String, Object>> _ledgerRows(String? tableNo) {
    if (tableNo == '5') return const [];
    return [
      if (includeCurrent)
        {
          'row_kind': 'bet',
          'desk_name': 'A1/$sessionNo/$roundNo',
          'bet_name': '闲: 999',
        },
      if (includePrevious)
        {
          'row_kind': 'bet',
          'desk_name': previousDeskName ?? 'A1/$sessionNo/${roundNo - 1}',
          'bet_name': previousBet,
        },
      {'row_kind': 'bet', 'desk_name': 'A2/1/4', 'bet_name': '庄: 500'},
    ];
  }

  Map<String, Object> _acceptBet(http.Request request) {
    final body = jsonDecode(request.body) as Map;
    final round = body['last_round'] as int;
    final stored = confirmedByRound.putIfAbsent(round, () => {});
    for (final raw in body['bets'] as List) {
      final bet = Map<String, dynamic>.from(raw as Map);
      final resultId = bet['result_id'] as int;
      final key = switch (resultId) {
        1 => 'player',
        2 => 'banker',
        _ => 'result$resultId',
      };
      final previous = stored[key]?['amount'] as num? ?? 0;
      final amount = bet['amount'] as num;
      remainingBalance -= amount;
      stored[key] = {
        'result_id': resultId,
        'amount': previous + amount,
        'image': bet['image'],
      };
    }
    final total = stored.values.fold<num>(
      0,
      (sum, bet) => sum + (bet['amount'] as num),
    );
    return {
      'success': true,
      'data': {
        'totalBetAmount': total,
        'remainingBalance': remainingBalance,
        'confirmedBets': stored,
      },
    };
  }

  Map<String, Object> _deskJson({
    required int id,
    required String name,
    required int roundId,
    required int roundNo,
  }) {
    return {
      'id': id,
      'game_id': 2,
      'name': name,
      'min_bet': 10,
      'max_bet': 50000,
      'session': {'id': 1, 'session_no': sessionNo},
      if (!omitLastRound) 'last_round': {'id': roundId, 'round_no': roundNo},
      'game': {'name': '百家乐', 'type': 'BACCARAT'},
      'results': [
        {'round_id': 1, 'key': 'banker'},
      ],
    };
  }
}

http.StreamedResponse _json(Object body, {int status = 200}) {
  return http.StreamedResponse(
    Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
    status,
    headers: const {'content-type': 'application/json'},
  );
}

class _FlowStorage extends SecureStorage {
  _FlowStorage() : super(const FlutterSecureStorage());

  @override
  Future<String?> getAuthToken() async => 'member-jwt';

  @override
  Future<String?> getCsrfToken() async => 'csrf-token';

  @override
  Future<String?> getUserId() async => '15';

  @override
  Future<bool> getTrialUser() async => false;

  @override
  Future<void> setBalance(String? balance) async {}

  @override
  Future<void> clearSession() async {}
}

class _FlowPreload extends LobbyPreloadNotifier {
  @override
  LobbySnapshot build() => const LobbySnapshot(
    games: [
      {'id': 2, 'type': 'BACCARAT'},
    ],
    desks: [
      {
        'id': 4,
        'game_id': 2,
        'name': 'A1',
        'game': {'type': 'BACCARAT', 'name': '百家乐'},
        'results': [
          {'round_id': 1, 'key': 'banker'},
        ],
      },
      {
        'id': 5,
        'game_id': 2,
        'name': 'A2',
        'game': {'type': 'BACCARAT', 'name': '百家乐'},
        'results': [
          {'round_id': 1, 'key': 'player'},
        ],
      },
    ],
    cameras: [],
    parameterSettings: [],
    failures: [],
  );
}

class _FlowSocket implements LobbySocketConnection {
  final List<void Function(String, dynamic)> _any = [];

  @override
  bool get connected => true;

  @override
  void connect() {}

  @override
  void disconnect() {}

  @override
  void dispose() {}

  @override
  void emit(String event, [dynamic data]) {}

  @override
  void on(String event, void Function(dynamic) handler) {}

  @override
  void off(String event, void Function(dynamic) handler) {}

  @override
  void onAny(void Function(String event, dynamic payload) handler) {
    _any.add(handler);
  }

  @override
  void offAny(void Function(String event, dynamic payload) handler) {
    _any.remove(handler);
  }

  void trigger(String event, dynamic payload) {
    for (final listener in List.of(_any)) {
      listener(event, payload);
    }
  }

  @override
  void onManagerEvent(String event, void Function(dynamic) handler) {}

  @override
  void offManagerEvent(String event, void Function(dynamic) handler) {}
}
