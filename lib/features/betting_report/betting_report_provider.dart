import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/storage/secure_storage.dart';
import 'betting_report_dates.dart';
import 'betting_report_repository.dart';
import 'models/betting_report_models.dart';

class BettingReportState {
  const BettingReportState({
    required this.startDate,
    required this.endDate,
    this.rows = const [],
    this.summary = const BettingReportSummary(),
    this.pagination = const BettingReportPagination(
      total: 0,
      page: 1,
      limit: 20,
      totalPages: 0,
    ),
    this.loading = true,
    this.settling = false,
    this.error,
    this.commissionEnabled = false,
    this.unsettledCommission = 0,
  });

  final DateTime startDate;
  final DateTime endDate;
  final List<BettingReportRow> rows;
  final BettingReportSummary summary;
  final BettingReportPagination pagination;
  final bool loading;
  final bool settling;
  final String? error;
  final bool commissionEnabled;
  final num unsettledCommission;

  BettingReportState copyWith({
    DateTime? startDate,
    DateTime? endDate,
    List<BettingReportRow>? rows,
    BettingReportSummary? summary,
    BettingReportPagination? pagination,
    bool? loading,
    bool? settling,
    Object? error = _unchanged,
    bool? commissionEnabled,
    num? unsettledCommission,
  }) {
    return BettingReportState(
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      rows: rows ?? this.rows,
      summary: summary ?? this.summary,
      pagination: pagination ?? this.pagination,
      loading: loading ?? this.loading,
      settling: settling ?? this.settling,
      error: identical(error, _unchanged) ? this.error : error as String?,
      commissionEnabled: commissionEnabled ?? this.commissionEnabled,
      unsettledCommission: unsettledCommission ?? this.unsettledCommission,
    );
  }
}

const _unchanged = Object();

class CommissionSettleOutcome {
  const CommissionSettleOutcome({required this.success, required this.message});

  final bool success;
  final String message;
}

final bettingReportRepositoryProvider = Provider<BettingReportRepository>((
  ref,
) {
  return BettingReportRepository(
    api: ref.watch(apiClientProvider),
    publicIpClient: ref.watch(httpClientProvider),
  );
});

final bettingReportProvider =
    NotifierProvider<BettingReportNotifier, BettingReportState>(
      BettingReportNotifier.new,
    );

class BettingReportNotifier extends Notifier<BettingReportState> {
  bool _loading = false;
  bool _settling = false;

  @override
  BettingReportState build() {
    final range = BettingReportDateRange.today();
    return BettingReportState(startDate: range.start, endDate: range.end);
  }

  void setStartDate(DateTime value) {
    var end = state.endDate;
    if (end.isBefore(value)) end = value;
    state = state.copyWith(startDate: value, endDate: end);
  }

  void setEndDate(DateTime value) {
    if (value.isBefore(state.startDate)) return;
    state = state.copyWith(endDate: value);
  }

  Future<void> loadInitial() async {
    await _loadProfile();
    await query();
  }

  Future<void> _loadProfile() async {
    final storage = ref.read(secureStorageProvider);
    final token = await storage.getAuthToken();
    if (token == null || token.isEmpty) return;
    try {
      final profile = await ref
          .read(bettingReportRepositoryProvider)
          .getProfile(token);
      final data = profile['data'];
      final user = data is Map ? data['user'] : null;
      if (user is Map) {
        state = state.copyWith(
          commissionEnabled: _asBool(user['commission_flg']),
          unsettledCommission: _asNum(user['unsettled_commission']) ?? 0,
        );
      }
    } catch (_) {}
  }

  Future<void> query({int page = 1}) async {
    if (_loading) return;
    _loading = true;
    state = state.copyWith(loading: true, error: null);
    try {
      final storage = ref.read(secureStorageProvider);
      final token = await storage.getAuthToken();
      if (token == null || token.isEmpty) {
        throw const FormatException('未找到有效的登录令牌');
      }
      final result = await ref
          .read(bettingReportRepositoryProvider)
          .getLedger(
            token: token,
            startDate: BettingReportDateRange.format(state.startDate),
            endDate: BettingReportDateRange.format(state.endDate),
            page: page,
            limit: state.pagination.limit,
          );
      state = state.copyWith(
        rows: result.rows,
        summary: result.summary,
        pagination: result.pagination,
        loading: false,
        error: null,
        commissionEnabled: result.commissionEnabled,
        unsettledCommission: result.unsettledCommission,
      );
    } on ApiException catch (error) {
      state = state.copyWith(
        loading: false,
        rows: const [],
        summary: const BettingReportSummary(),
        pagination: BettingReportPagination(
          total: 0,
          page: page,
          limit: state.pagination.limit,
          totalPages: 0,
        ),
        error: error.message,
      );
    } catch (error) {
      state = state.copyWith(
        loading: false,
        rows: const [],
        summary: const BettingReportSummary(),
        pagination: BettingReportPagination(
          total: 0,
          page: page,
          limit: state.pagination.limit,
          totalPages: 0,
        ),
        error: error.toString(),
      );
    } finally {
      _loading = false;
    }
  }

  Future<void> nextPage() async {
    if (state.loading || state.pagination.totalPages <= 0) return;
    final next = state.pagination.page + 1;
    if (next <= state.pagination.totalPages) await query(page: next);
  }

  Future<void> previousPage() async {
    if (state.loading) return;
    final previous = state.pagination.page - 1;
    if (previous >= 1) await query(page: previous);
  }

  Future<CommissionSettleOutcome> settle() async {
    if (_settling) {
      return const CommissionSettleOutcome(
        success: false,
        message: '结算处理中，请勿重复提交',
      );
    }
    _settling = true;
    state = state.copyWith(settling: true);
    try {
      final storage = ref.read(secureStorageProvider);
      final token = await storage.getAuthToken();
      final csrfToken = await storage.getCsrfToken();
      if (token == null ||
          token.isEmpty ||
          csrfToken == null ||
          csrfToken.isEmpty) {
        throw const FormatException('结算所需的登录信息不完整');
      }
      final result = await ref
          .read(bettingReportRepositoryProvider)
          .settleCommission(token: token, csrfToken: csrfToken);
      await storage.setBalance(result.balance.toString());
      state = state.copyWith(settling: false, unsettledCommission: 0);
      await query(page: state.pagination.page);
      return CommissionSettleOutcome(
        success: true,
        message:
            '佣金结算成功\n结算金额：${_formatAmount(result.amount)}\n当前余额：${_formatAmount(result.balance)}',
      );
    } on ApiException catch (error) {
      state = state.copyWith(settling: false);
      return CommissionSettleOutcome(success: false, message: error.message);
    } catch (error) {
      state = state.copyWith(settling: false);
      return CommissionSettleOutcome(success: false, message: error.toString());
    } finally {
      _settling = false;
    }
  }
}

bool _asBool(Object? value) => value == true || value == 1 || value == '1';

num? _asNum(Object? value) {
  if (value is num) return value;
  return num.tryParse(value?.toString() ?? '');
}

String _formatAmount(num value) {
  final doubleValue = value.toDouble();
  return doubleValue == doubleValue.truncateToDouble()
      ? doubleValue.truncate().toString()
      : doubleValue.toStringAsFixed(2);
}
