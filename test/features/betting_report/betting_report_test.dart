import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:newsworld/core/network/api_client.dart';
import 'package:newsworld/core/storage/secure_storage.dart';
import 'package:newsworld/features/betting_report/betting_report_page.dart';
import 'package:newsworld/features/betting_report/models/betting_report_models.dart';

void main() {
  test('ledger parser handles real account summary and optional fields', () {
    final result = BettingLedgerResponse.fromJson({
      'success': true,
      'data': {
        'memberReports': [
          {
            'id': 21,
            'row_kind': 'bet',
            'betting_time': '2026-12-07 12:30:00',
            'desk_name': '百家乐1/6/21',
            'betting_amount': '100',
            'valid_amount': '100',
            'bet_name': '庄',
            'actual_round_results': '庄',
            'win_loss_amount': '95',
            'win_loss_result': true,
            'remaining_amount': '2995',
          },
        ],
        'totalReport': [
          {'total_win_loss_amount': '95', 'total_commission': '7.36'},
        ],
        'pagination': {'total': 1, 'page': 1, 'limit': 20, 'totalPages': 1},
        'commission_flg': true,
        'unsettled_commission': 7.36,
      },
    });

    expect(result.rows, hasLength(1));
    expect(result.rows.single.bettingAmount, 100);
    expect(result.rows.single.winLossResult, isTrue);
    expect(result.summary.totalWinLoss, 95);
    expect(result.summary.totalCommission, 7.36);
    expect(result.commissionEnabled, isTrue);
    expect(result.unsettledCommission, 7.36);
  });

  test('ledger parser treats trial empty response and null fields safely', () {
    final result = BettingLedgerResponse.fromJson({
      'success': true,
      'data': {
        'memberReports': [],
        'totalReport': [
          {'total_win_loss_amount': null, 'total_commission': null},
        ],
        'pagination': {'total': 0, 'page': 1, 'limit': 20, 'totalPages': 0},
        'commission_flg': false,
        'unsettled_commission': null,
      },
    });

    expect(result.rows, isEmpty);
    expect(result.summary.totalWinLoss, 0);
    expect(result.summary.totalCommission, 0);
    expect(result.commissionEnabled, isFalse);
    expect(result.unsettledCommission, 0);
    expect(result.pagination.totalPages, 0);
  });

  test('missing and wallet fields parse without throwing', () {
    final result = BettingLedgerResponse.fromJson({
      'data': {
        'memberReports': [
          {'row_kind': 'wallet', 'bet_name': 'member充值 100元'},
        ],
      },
    });

    expect(result.rows.single.isWallet, isTrue);
    expect(result.rows.single.bettingAmount, 0);
    expect(result.rows.single.remainingAmount, 0);
    expect(result.rows.single.bettingTime, isEmpty);
  });

  testWidgets('report renders real empty state without overflow on mobile', (
    tester,
  ) async {
    await _pumpReport(tester, size: const Size(360, 800), rows: []);

    expect(find.text('下注记录'), findsOneWidget);
    expect(find.text('总输赢:¥0,佣金:¥0'), findsOneWidget);
    expect(find.text('暂无投注记录'), findsOneWidget);
    expect(find.text('截止时间'), findsOneWidget);
    expect(find.text('扑克牌'), findsOneWidget);
    expect(find.text('结算'), findsNothing);
    expect(find.text('上一页'), findsOneWidget);
    expect(find.text('返回'), findsOneWidget);
    expect(find.text('下一页'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('report renders tablet table without overflow', (tester) async {
    await _pumpReport(
      tester,
      size: const Size(800, 1000),
      rows: [
        {
          'row_kind': 'bet',
          'betting_time': '2026-12-07 12:30:00',
          'desk_name': '百家乐1/6/21',
          'betting_amount': 100,
          'valid_amount': 100,
          'bet_name': '庄',
          'actual_round_results': '庄',
          'win_loss_amount': 95,
          'win_loss_result': true,
          'remaining_amount': 2995,
        },
      ],
    );

    expect(find.text('台/靴/局'), findsOneWidget);
    expect(find.text('投注信息'), findsOneWidget);
    expect(find.text('派彩'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile report table scrolls horizontally to card column', (
    tester,
  ) async {
    await _pumpReport(
      tester,
      size: const Size(390, 844),
      rows: [
        {
          'row_kind': 'bet',
          'betting_time': '2026-12-07 12:30:00',
          'desk_name': '百家乐1/6/21',
          'bet_name': '庄',
          'actual_round_results': '庄',
          'win_loss_amount': 95,
          'win_loss_result': true,
          'remaining_amount': 2995,
        },
      ],
    );

    await tester.drag(
      find.byKey(const ValueKey('betting-report-horizontal-table')),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();

    expect(find.text('扑克牌').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('report fits requested intermediate and wide layouts', (
    tester,
  ) async {
    for (final size in [
      const Size(390, 844),
      const Size(430, 932),
      const Size(1200, 900),
    ]) {
      await _pumpReport(
        tester,
        size: size,
        rows: [
          {
            'row_kind': 'bet',
            'betting_time': '2026-12-07 12:30:00',
            'desk_name': '百家乐1/6/21',
            'betting_amount': 100,
            'valid_amount': 100,
            'bet_name': '庄',
            'actual_round_results': '庄',
            'win_loss_amount': 95,
            'win_loss_result': true,
            'remaining_amount': 2995,
          },
        ],
      );
      expect(find.text('结算'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Viewport $size');
    }
  });

  testWidgets('date selection, query, and pagination use the selected page', (
    tester,
  ) async {
    final client = await _pumpReport(
      tester,
      size: const Size(390, 844),
      rows: [
        {
          'row_kind': 'bet',
          'betting_time': '2026-12-07 12:30:00',
          'desk_name': '百家乐1/6/21',
          'bet_name': '庄',
        },
      ],
      totalPages: 3,
    );

    await tester.tap(find.byKey(const ValueKey('betting-report-start-date')));
    await tester.pumpAndSettle();
    expect(find.byType(CalendarDatePicker), findsNothing);
    expect(find.byType(GridView), findsOneWidget);
    expect(
      find.byKey(const ValueKey('betting-report-calendar-next-month')),
      findsOneWidget,
    );
    final initialMonth = tester.widget<Text>(find.textContaining('年')).data;
    await tester.tap(
      find.byKey(const ValueKey('betting-report-calendar-next-month')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('年'), findsOneWidget);
    expect(
      tester.widget<Text>(find.textContaining('年')).data,
      isNot(initialMonth),
    );
    await tester.tap(find.text('今天'));
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查询'));
    await tester.pumpAndSettle();
    expect(
      client.ledgerRequests.map(
        (request) => request.url.queryParameters['page'],
      ),
      ['1', '1'],
    );
    expect(
      client.ledgerRequests.last.url.queryParameters['startDate'],
      matches(RegExp(r'^\d{4}-\d{2}-\d{2} 12:00:00$')),
    );

    await tester.tap(find.text('下一页'));
    await tester.pumpAndSettle();
    expect(find.text('第2页'), findsOneWidget);
    await tester.tap(find.text('上一页'));
    await tester.pumpAndSettle();
    expect(find.text('第1页'), findsOneWidget);
    expect(
      client.ledgerRequests.map(
        (request) => request.url.queryParameters['page'],
      ),
      ['1', '1', '2', '1'],
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('settlement requires confirmation and only sends one request', (
    tester,
  ) async {
    final client = await _pumpReport(
      tester,
      size: const Size(390, 844),
      rows: [
        {
          'row_kind': 'bet',
          'betting_time': '2026-12-07 12:30:00',
          'desk_name': '百家乐1/6/21',
          'bet_name': '庄',
          'win_loss_amount': 95,
          'win_loss_result': true,
        },
      ],
    );

    await tester.tap(find.byKey(const ValueKey('betting-report-settle')));
    await tester.pumpAndSettle();
    expect(find.text('提示'), findsOneWidget);
    expect(find.text('是否将30分钟之前未结算的佣金结算到余额？'), findsOneWidget);
    expect(client.settlementRequests, isEmpty);

    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    expect(client.settlementRequests, hasLength(1));
    expect(find.textContaining('佣金结算成功'), findsOneWidget);
    expect(find.byKey(const ValueKey('betting-report-settle')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Future<_RecordingClient> _pumpReport(
  WidgetTester tester, {
  required Size size,
  required List<Map<String, dynamic>> rows,
  int totalPages = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final storage = _MemorySecureStorage();
  final client = _RecordingClient(rows: rows, totalPages: totalPages);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(
          ApiClient(client: client, baseUrl: 'https://api.example.test/api'),
        ),
        secureStorageProvider.overrideWithValue(storage),
      ],
      child: MaterialApp(home: BettingReportPage(key: UniqueKey())),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(client.close);
  return client;
}

class _MemorySecureStorage extends SecureStorage {
  _MemorySecureStorage() : super(const FlutterSecureStorage());

  String? balance;

  @override
  Future<String?> getAuthToken() async => 'member-token';

  @override
  Future<String?> getCsrfToken() async => 'csrf-token';

  @override
  Future<void> setBalance(String? value) async {
    balance = value;
  }
}

class _RecordingClient extends http.BaseClient {
  _RecordingClient({required this.rows, required this.totalPages});

  final List<Map<String, dynamic>> rows;
  final int totalPages;
  final requests = <http.BaseRequest>[];
  bool settled = false;

  List<http.BaseRequest> get ledgerRequests => requests
      .where((request) => request.url.path.endsWith('/user/member_ledger'))
      .toList();

  List<http.BaseRequest> get settlementRequests => requests
      .where((request) => request.url.path.endsWith('/user/commission/settle'))
      .toList();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    Object body;
    if (request.url.path.endsWith('/user/profile')) {
      body = {
        'success': true,
        'data': {
          'user': {
            'commission_flg': rows.isNotEmpty && !settled,
            'unsettled_commission': rows.isNotEmpty && !settled ? 7.36 : 0,
          },
        },
      };
    } else if (request.url.path.endsWith('/user/commission/settle')) {
      settled = true;
      body = {
        'success': true,
        'data': {'amount': 7.36, 'balance': 3002.36},
      };
    } else {
      body = {
        'success': true,
        'data': {
          'memberReports': rows,
          'totalReport': [
            {
              'total_win_loss_amount': rows.isEmpty ? 0 : 95,
              'total_commission': rows.isEmpty ? 0 : 7.36,
            },
          ],
          'pagination': {
            'total': rows.length,
            'page':
                int.tryParse(request.url.queryParameters['page'] ?? '') ?? 1,
            'limit': 20,
            'totalPages': rows.isEmpty ? 0 : totalPages,
          },
          'commission_flg': rows.isNotEmpty && !settled,
          'unsettled_commission': rows.isNotEmpty && !settled ? 7.36 : 0,
        },
      };
    }
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}
