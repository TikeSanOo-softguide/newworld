class BettingReportPagination {
  const BettingReportPagination({
    required this.total,
    required this.page,
    required this.limit,
    required this.totalPages,
  });

  final int total;
  final int page;
  final int limit;
  final int totalPages;

  factory BettingReportPagination.fromJson(
    Object? value, {
    int fallbackPage = 1,
  }) {
    final map = value is Map
        ? Map<String, dynamic>.from(value)
        : const <String, dynamic>{};
    return BettingReportPagination(
      total: _asInt(map['total']) ?? 0,
      page: _asInt(map['page']) ?? fallbackPage,
      limit: _asInt(map['limit']) ?? 20,
      totalPages: _asInt(map['totalPages']) ?? 0,
    );
  }
}

class BettingReportSummary {
  const BettingReportSummary({this.totalWinLoss = 0, this.totalCommission = 0});

  final num totalWinLoss;
  final num totalCommission;

  factory BettingReportSummary.fromJson(Object? value) {
    final map = value is Map
        ? Map<String, dynamic>.from(value)
        : const <String, dynamic>{};
    return BettingReportSummary(
      totalWinLoss: _asNum(map['total_win_loss_amount']) ?? 0,
      totalCommission: _asNum(map['total_commission']) ?? 0,
    );
  }
}

class BettingReportRow {
  const BettingReportRow({
    required this.id,
    required this.rowKind,
    required this.bettingTime,
    required this.deskName,
    required this.bettingAmount,
    required this.validAmount,
    required this.betName,
    required this.actualRoundResults,
    required this.winLossAmount,
    required this.winLossResult,
    required this.remainingAmount,
  });

  final int? id;
  final String rowKind;
  final String bettingTime;
  final String deskName;
  final num bettingAmount;
  final num validAmount;
  final String betName;
  final String actualRoundResults;
  final num winLossAmount;
  final bool winLossResult;
  final num remainingAmount;

  bool get isWallet => rowKind == 'wallet';

  factory BettingReportRow.fromJson(Object? value) {
    if (value is! Map) {
      throw const FormatException('下注记录必须是对象');
    }
    final map = Map<String, dynamic>.from(value);
    final rawKind = map['row_kind']?.toString().trim();
    return BettingReportRow(
      id: _asInt(map['id']),
      rowKind: rawKind == 'wallet' ? 'wallet' : 'bet',
      bettingTime:
          map['betting_time']?.toString() ??
          map['round_updated_at']?.toString() ??
          map['payment_time']?.toString() ??
          '',
      deskName: map['desk_name']?.toString() ?? '',
      bettingAmount: _asNum(map['betting_amount']) ?? 0,
      validAmount: _asNum(map['valid_amount']) ?? 0,
      betName: map['bet_name']?.toString() ?? '',
      actualRoundResults: map['actual_round_results']?.toString() ?? '',
      winLossAmount: _asNum(map['win_loss_amount']) ?? 0,
      winLossResult: _asBool(map['win_loss_result']),
      remainingAmount: _asNum(map['remaining_amount']) ?? 0,
    );
  }
}

class BettingLedgerResponse {
  const BettingLedgerResponse({
    required this.rows,
    required this.summary,
    required this.pagination,
    required this.commissionEnabled,
    required this.unsettledCommission,
  });

  final List<BettingReportRow> rows;
  final BettingReportSummary summary;
  final BettingReportPagination pagination;
  final bool commissionEnabled;
  final num unsettledCommission;

  factory BettingLedgerResponse.fromJson(
    Map<String, dynamic> response, {
    int fallbackPage = 1,
  }) {
    final data = response['data'];
    final map = data is Map
        ? Map<String, dynamic>.from(data)
        : const <String, dynamic>{};
    final rawRows = map['memberReports'];
    final rows = <BettingReportRow>[];
    if (rawRows is List) {
      for (final raw in rawRows) {
        if (raw is Map) rows.add(BettingReportRow.fromJson(raw));
      }
    }
    final rawTotals = map['totalReport'];
    final summary = rawTotals is List && rawTotals.isNotEmpty
        ? BettingReportSummary.fromJson(rawTotals.first)
        : const BettingReportSummary();
    return BettingLedgerResponse(
      rows: List.unmodifiable(rows),
      summary: summary,
      pagination: BettingReportPagination.fromJson(
        map['pagination'],
        fallbackPage: fallbackPage,
      ),
      commissionEnabled: _asBool(map['commission_flg']),
      unsettledCommission: _asNum(map['unsettled_commission']) ?? 0,
    );
  }
}

class CommissionSettleResponse {
  const CommissionSettleResponse({
    required this.amount,
    required this.balance,
    required this.periodFrom,
    required this.periodTo,
  });

  final num amount;
  final num balance;
  final String periodFrom;
  final String periodTo;

  factory CommissionSettleResponse.fromJson(Map<String, dynamic> response) {
    final data = response['data'];
    final map = data is Map
        ? Map<String, dynamic>.from(data)
        : const <String, dynamic>{};
    return CommissionSettleResponse(
      amount: _asNum(map['amount']) ?? 0,
      balance: _asNum(map['balance']) ?? 0,
      periodFrom: map['period_from']?.toString() ?? '',
      periodTo: map['period_to']?.toString() ?? '',
    );
  }
}

int? _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}

num? _asNum(Object? value) {
  if (value is num) return value;
  return num.tryParse(value?.toString() ?? '');
}

bool _asBool(Object? value) => value == true || value == 1 || value == '1';
