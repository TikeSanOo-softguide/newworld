import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import 'betting_report_provider.dart';
import 'models/betting_report_models.dart';

abstract final class _ReportColors {
  static const background = Color(0xFFFFFFFF);
  static const header = Color(0xFFC6CCCA);
  static const tableHeader = Color(0xFFF5F7F6);
  static const line = Color(0xFFD8DCDA);
  static const text = Color(0xFF171717);
  static const muted = Color(0xFF858988);
  static const green = Color(0xFF286E1B);
  static const red = Color(0xFFF20C12);
  static const orange = Color(0xFFC7582A);
}

class BettingReportPage extends ConsumerStatefulWidget {
  const BettingReportPage({super.key});

  @override
  ConsumerState<BettingReportPage> createState() => _BettingReportPageState();
}

class _BettingReportPageState extends ConsumerState<BettingReportPage> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() {
      if (mounted) ref.read(bettingReportProvider.notifier).loadInitial();
    });
  }

  Future<void> _pickDate({required bool start}) async {
    final state = ref.read(bettingReportProvider);
    final initial = start ? state.startDate : state.endDate;
    final firstDate = DateTime.utc(2020, 1, 1);
    final shanghaiNow = DateTime.now().toUtc().add(const Duration(hours: 8));
    final lastDate = DateTime.utc(
      shanghaiNow.year,
      shanghaiNow.month,
      shanghaiNow.day,
      12,
    ).add(const Duration(days: 366));
    final result = await showDialog<DateTime>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _ReportCalendarDialog(
        initialDate: initial,
        firstDate: firstDate,
        lastDate: lastDate,
      ),
    );
    if (result == null || !mounted) return;
    final notifier = ref.read(bettingReportProvider.notifier);
    if (start) {
      notifier.setStartDate(result);
    } else {
      notifier.setEndDate(result);
    }
  }

  Future<void> _settle() async {
    final state = ref.read(bettingReportProvider);
    if (!state.commissionEnabled ||
        state.unsettledCommission <= 0 ||
        state.settling) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const _SettlementConfirmDialog(),
    );
    if (confirmed != true || !mounted) return;

    final outcome = await ref.read(bettingReportProvider.notifier).settle();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _SettlementResultDialog(
        message: outcome.message,
        success: outcome.success,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(bettingReportProvider);
    final canSettle = state.commissionEnabled && state.unsettledCommission > 0;

    return Scaffold(
      backgroundColor: _ReportColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ReportHeader(
              state: state,
              onSettle: canSettle ? _settle : null,
              onStart: () => _pickDate(start: true),
              onEnd: () => _pickDate(start: false),
              onQuery: () =>
                  ref.read(bettingReportProvider.notifier).query(page: 1),
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: state.loading
                      ? const Center(
                          child: CircularProgressIndicator(
                            color: _ReportColors.green,
                          ),
                        )
                      : state.error != null
                      ? _ReportError(message: state.error!)
                      : _ReportTable(rows: state.rows),
                ),
              ),
            ),
            _ReportFooter(
              state: state,
              onPrevious: state.loading
                  ? null
                  : () =>
                        ref.read(bettingReportProvider.notifier).previousPage(),
              onNext: state.loading
                  ? null
                  : () => ref.read(bettingReportProvider.notifier).nextPage(),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportHeader extends StatelessWidget {
  const _ReportHeader({
    required this.state,
    required this.onSettle,
    required this.onStart,
    required this.onEnd,
    required this.onQuery,
  });

  final BettingReportState state;
  final VoidCallback? onSettle;
  final VoidCallback onStart;
  final VoidCallback onEnd;
  final VoidCallback onQuery;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 390;
    final scale = (width / 450).clamp(1.0, 1.3).toDouble();

    return Container(
      color: _ReportColors.header,
      padding: EdgeInsets.fromLTRB(8 * scale, 2 * scale, 8 * scale, 3 * scale),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: state.commissionEnabled && state.unsettledCommission > 0
                ? 38 * scale
                : 30 * scale,
            child: Row(
              children: [
                SizedBox(
                  width: (compact ? 86 : 94) * scale,
                  child: Text(
                    '下注记录',
                    maxLines: 1,
                    style: TextStyle(
                      color: _ReportColors.text,
                      fontSize: (compact ? 20 : 22) * scale,
                      height: 1,
                    ),
                  ),
                ),
                SizedBox(width: 4 * scale),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (state.commissionEnabled &&
                          state.unsettledCommission > 0)
                        Text(
                          '您有佣金${_formatAmount(state.unsettledCommission)}元未结算，点击结算',
                          maxLines: compact ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _ReportColors.orange,
                            fontSize: (compact ? 10 : 12) * scale,
                            height: 1.15,
                          ),
                        ),
                      Text(
                        '总输赢:${_formatCurrency(state.summary.totalWinLoss)},佣金:${_formatCurrency(state.summary.totalCommission)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _ReportColors.orange,
                          fontSize: (compact ? 11 : 13) * scale,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onSettle != null) ...[
                  SizedBox(width: 4 * scale),
                  SizedBox(
                    width: (compact ? 58 : 66) * scale,
                    child: _ReportActionButton(
                      key: const ValueKey('betting-report-settle'),
                      label: '结算',
                      onPressed: state.settling ? null : onSettle,
                      height: 32 * scale,
                      fontSize: 15 * scale,
                      child: state.settling
                          ? const SizedBox(
                              height: 15,
                              width: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : null,
                    ),
                  ),
                ],
              ],
            ),
          ),
          _DateFilter(
            state: state,
            onStart: onStart,
            onEnd: onEnd,
            onQuery: onQuery,
          ),
        ],
      ),
    );
  }
}

class _DateFilter extends StatelessWidget {
  const _DateFilter({
    required this.state,
    required this.onStart,
    required this.onEnd,
    required this.onQuery,
  });

  final BettingReportState state;
  final VoidCallback onStart;
  final VoidCallback onEnd;
  final VoidCallback onQuery;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 380;
    final scale = (width / 450).clamp(1.0, 1.25).toDouble();
    final start = _DateSelector(
      key: const ValueKey('betting-report-start-date'),
      date: state.startDate,
      onPressed: onStart,
    );
    final end = _DateSelector(
      key: const ValueKey('betting-report-end-date'),
      date: state.endDate,
      onPressed: onEnd,
    );
    final query = SizedBox(
      width: 58 * scale,
      child: _ReportActionButton(
        label: '查询',
        onPressed: state.loading ? null : onQuery,
        height: 30 * scale,
        fontSize: 15 * scale,
      ),
    );
    final page = Text(
      '第${state.pagination.page}页',
      maxLines: 1,
      style: TextStyle(
        color: _ReportColors.text,
        fontSize: 13 * scale,
        height: 1,
      ),
    );

    if (compact) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                '账单日期:',
                style: TextStyle(
                  color: _ReportColors.text,
                  fontSize: 12 * scale,
                ),
              ),
              SizedBox(width: 4 * scale),
              Expanded(child: start),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 3 * scale),
                child: Text('到', style: TextStyle(fontSize: 12 * scale)),
              ),
              Expanded(child: end),
            ],
          ),
          SizedBox(height: 3 * scale),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              query,
              SizedBox(width: 12 * scale),
              page,
            ],
          ),
        ],
      );
    }

    return SizedBox(
      height: 32 * scale,
      child: Row(
        children: [
          Text(
            '账单日期:',
            style: TextStyle(color: _ReportColors.text, fontSize: 12 * scale),
          ),
          SizedBox(width: 4 * scale),
          Expanded(child: start),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 4 * scale),
            child: Text('到', style: TextStyle(fontSize: 12 * scale)),
          ),
          Expanded(child: end),
          SizedBox(width: 5 * scale),
          query,
          SizedBox(width: 7 * scale),
          page,
        ],
      ),
    );
  }
}

class _DateSelector extends StatelessWidget {
  const _DateSelector({super.key, required this.date, required this.onPressed});

  final DateTime date;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scale = (MediaQuery.sizeOf(context).width / 450)
        .clamp(1.0, 1.25)
        .toDouble();
    return InkWell(
      onTap: onPressed,
      child: SizedBox(
        height: 30 * scale,
        child: Row(
          children: [
            Expanded(
              child: Text(
                _formatDate(date),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _ReportColors.text,
                  fontSize: 12 * scale,
                  height: 1,
                ),
              ),
            ),
            SizedBox(width: 2 * scale),
            Icon(
              Icons.calendar_month,
              size: 19 * scale,
              color: Color(0xFF356A9C),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportActionButton extends StatelessWidget {
  const _ReportActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.height,
    required this.fontSize,
    this.child,
  });

  final String label;
  final VoidCallback? onPressed;
  final double height;
  final double fontSize;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Material(
        color: onPressed == null
            ? const Color(0xFF789373)
            : _ReportColors.green,
        elevation: 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5),
          side: const BorderSide(color: Color(0xFFF2F2F2)),
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(5),
          child: Center(
            child:
                child ??
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: fontSize,
                    height: 1,
                  ),
                ),
          ),
        ),
      ),
    );
  }
}

class _ReportTable extends StatelessWidget {
  const _ReportTable({required this.rows});

  final List<BettingReportRow> rows;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.max(constraints.maxWidth, 650.0);
        final columns = <double>[
          width * .154,
          width * .277,
          width * .092,
          width * .115,
          width * .362,
        ];
        return SingleChildScrollView(
          key: const ValueKey('betting-report-horizontal-table'),
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ReportTableHeader(columns: columns),
                Expanded(
                  child: rows.isEmpty
                      ? const _ReportEmpty()
                      : ListView.separated(
                          padding: EdgeInsets.zero,
                          itemCount: rows.length,
                          separatorBuilder: (context, index) => const Divider(
                            height: 1,
                            color: _ReportColors.line,
                          ),
                          itemBuilder: (context, index) => _ReportTableRow(
                            row: rows[index],
                            columns: columns,
                          ),
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ReportTableHeader extends StatelessWidget {
  const _ReportTableHeader({required this.columns});

  final List<double> columns;

  @override
  Widget build(BuildContext context) {
    final scale = (MediaQuery.sizeOf(context).width / 450)
        .clamp(1.0, 1.25)
        .toDouble();
    final headingStyle = _tableHeadingStyle.copyWith(fontSize: 14 * scale);
    return Container(
      height: 96 * scale,
      color: _ReportColors.tableHeader,
      child: Row(
        children: [
          SizedBox(
            width: columns[0],
            child: Padding(
              padding: const EdgeInsets.only(left: 7),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('截止时间', style: headingStyle),
                  Text('台/靴/局', style: headingStyle),
                ],
              ),
            ),
          ),
          SizedBox(
            width: columns[1],
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('投注信息', style: headingStyle),
                Text(
                  '结果',
                  style: TextStyle(
                    color: _ReportColors.red,
                    fontSize: 14 * scale,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: columns[2],
            child: Center(child: Text('派彩', style: headingStyle)),
          ),
          SizedBox(
            width: columns[3],
            child: Center(child: Text('余额', style: headingStyle)),
          ),
          SizedBox(
            width: columns[4],
            child: Center(child: Text('扑克牌', style: headingStyle)),
          ),
        ],
      ),
    );
  }
}

const _tableHeadingStyle = TextStyle(
  color: _ReportColors.muted,
  fontSize: 14,
  height: 1.4,
);

class _ReportTableRow extends StatelessWidget {
  const _ReportTableRow({required this.row, required this.columns});

  final BettingReportRow row;
  final List<double> columns;

  @override
  Widget build(BuildContext context) {
    final scale = (MediaQuery.sizeOf(context).width / 450)
        .clamp(1.0, 1.25)
        .toDouble();
    final payout = row.winLossResult
        ? row.winLossAmount
        : -row.winLossAmount.toDouble();
    return Container(
      constraints: BoxConstraints(minHeight: 78 * scale),
      padding: EdgeInsets.symmetric(vertical: 9 * scale),
      color: _ReportColors.background,
      child: Row(
        children: [
          SizedBox(
            width: columns[0],
            child: Padding(
              padding: EdgeInsets.only(left: 7 * scale, right: 4 * scale),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _formatBetTime(row.bettingTime),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _ReportColors.muted,
                      fontSize: 12 * scale,
                      height: 1.2,
                    ),
                  ),
                  SizedBox(height: 3 * scale),
                  Text(
                    row.deskName.isEmpty ? '—' : row.deskName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _ReportColors.text,
                      fontSize: 12 * scale,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: columns[1],
            child: Padding(
              padding: EdgeInsets.only(right: 6 * scale),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.betName.isEmpty
                        ? (row.isWallet ? '钱包交易' : '—')
                        : row.betName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _ReportColors.text,
                      fontSize: 13 * scale,
                      height: 1.2,
                    ),
                  ),
                  if (!row.isWallet)
                    Text(
                      '投注${_formatCurrency(row.bettingAmount)}  有效${_formatCurrency(row.validAmount)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _ReportColors.muted,
                        fontSize: 10 * scale,
                        height: 1.3,
                      ),
                    ),
                  Text(
                    row.actualRoundResults.isEmpty
                        ? '—'
                        : row.actualRoundResults,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _resultColor(row.actualRoundResults),
                      fontSize: 12 * scale,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: columns[2],
            child: Center(
              child: Text(
                row.isWallet ? '—' : _formatSignedAmount(payout),
                maxLines: 2,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _ReportColors.muted,
                  fontSize: 12 * scale,
                ),
              ),
            ),
          ),
          SizedBox(
            width: columns[3],
            child: Center(
              child: Text(
                _formatCurrency(row.remainingAmount),
                maxLines: 2,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _ReportColors.muted,
                  fontSize: 12 * scale,
                ),
              ),
            ),
          ),
          SizedBox(
            width: columns[4],
            child: Center(
              child: Text(
                '—',
                style: TextStyle(
                  color: _ReportColors.muted,
                  fontSize: 12 * scale,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportEmpty extends StatelessWidget {
  const _ReportEmpty();

  @override
  Widget build(BuildContext context) {
    final scale = (MediaQuery.sizeOf(context).width / 450)
        .clamp(1.0, 1.25)
        .toDouble();
    return Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: EdgeInsets.only(left: 8 * scale, top: 30 * scale),
        child: Text(
          '暂无投注记录',
          style: TextStyle(
            color: const Color(0xFFD4D8D6),
            fontSize: 21 * scale,
            height: 1.2,
          ),
        ),
      ),
    );
  }
}

class _ReportError extends StatelessWidget {
  const _ReportError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scale = (MediaQuery.sizeOf(context).width / 450)
        .clamp(1.0, 1.25)
        .toDouble();
    return Center(
      child: Padding(
        padding: EdgeInsets.all(24 * scale),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: const Color(0xFFB3261E),
            fontSize: 15 * scale,
          ),
        ),
      ),
    );
  }
}

class _ReportFooter extends StatelessWidget {
  const _ReportFooter({
    required this.state,
    required this.onPrevious,
    required this.onNext,
  });

  final BettingReportState state;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final scale = (width / 450).clamp(1.0, 1.18).toDouble();
    final sideWidth = (width * .14).clamp(56.0, 180.0);
    final returnWidth = (width * .47).clamp(168.0, 560.0);
    final first = state.pagination.page <= 1;
    final last =
        state.pagination.totalPages <= 0 ||
        state.pagination.page >= state.pagination.totalPages;

    return Container(
      height: 68 * scale,
      padding: EdgeInsets.symmetric(horizontal: 8 * scale, vertical: 9 * scale),
      decoration: const BoxDecoration(
        color: _ReportColors.header,
        border: Border(top: BorderSide(color: _ReportColors.line)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _FooterButton(
            label: '上一页',
            width: sideWidth,
            onPressed: first ? null : onPrevious,
          ),
          _FooterButton(
            label: '返回',
            width: returnWidth,
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go(AppRoutes.lobby);
              }
            },
            green: true,
          ),
          _FooterButton(
            label: '下一页',
            width: sideWidth,
            onPressed: last ? null : onNext,
          ),
        ],
      ),
    );
  }
}

class _FooterButton extends StatelessWidget {
  const _FooterButton({
    required this.label,
    required this.width,
    required this.onPressed,
    this.green = false,
  });

  final String label;
  final double width;
  final VoidCallback? onPressed;
  final bool green;

  @override
  Widget build(BuildContext context) {
    final scale = (MediaQuery.sizeOf(context).width / 450)
        .clamp(1.0, 1.18)
        .toDouble();
    final color = green ? _ReportColors.green : _ReportColors.red;
    return SizedBox(
      width: width,
      height: 44 * scale,
      child: Material(
        color: const Color(0xFF171717),
        borderRadius: BorderRadius.circular(5),
        elevation: 2,
        child: Padding(
          padding: EdgeInsets.all(3 * scale),
          child: Material(
            color: color,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(3),
              side: const BorderSide(color: Colors.white, width: 1),
            ),
            child: InkWell(
              onTap: onPressed,
              borderRadius: BorderRadius.circular(3),
              child: Center(
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: (green ? 21 : 14) * scale,
                    letterSpacing: green ? 7 * scale : 0,
                    height: 1,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReportCalendarDialog extends StatefulWidget {
  const _ReportCalendarDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
  });

  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;

  @override
  State<_ReportCalendarDialog> createState() => _ReportCalendarDialogState();
}

class _ReportCalendarDialogState extends State<_ReportCalendarDialog> {
  late DateTime _selectedDate;
  late DateTime _visibleMonth;

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.utc(
      widget.initialDate.year,
      widget.initialDate.month,
      widget.initialDate.day,
      12,
    );
    _visibleMonth = DateTime.utc(
      widget.initialDate.year,
      widget.initialDate.month,
    );
  }

  void _changeMonth(int offset) {
    setState(() {
      _visibleMonth = DateTime.utc(
        _visibleMonth.year,
        _visibleMonth.month + offset,
      );
    });
  }

  void _selectToday() {
    final now = DateTime.now().toUtc().add(const Duration(hours: 8));
    setState(() {
      _selectedDate = DateTime.utc(now.year, now.month, now.day, 12);
      _visibleMonth = DateTime.utc(now.year, now.month);
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final dialogWidth = math.min(math.max(screenWidth * .64, 280.0), 320.0);
    final previousMonth = DateTime.utc(
      _visibleMonth.year,
      _visibleMonth.month - 1,
    );
    final nextMonth = DateTime.utc(_visibleMonth.year, _visibleMonth.month + 1);
    final firstMonth = DateTime.utc(
      widget.firstDate.year,
      widget.firstDate.month,
    );
    final lastMonth = DateTime.utc(widget.lastDate.year, widget.lastDate.month);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
      child: SizedBox(
        width: dialogWidth,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFFEDEDED),
            border: Border.all(color: const Color(0xFFB9BDBB)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 31,
                child: Row(
                  children: [
                    IconButton(
                      key: const ValueKey('betting-report-calendar-prev-month'),
                      onPressed: previousMonth.isBefore(firstMonth)
                          ? null
                          : () => _changeMonth(-1),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 38,
                        height: 31,
                      ),
                      icon: const Icon(
                        Icons.arrow_left,
                        color: _ReportColors.green,
                        size: 30,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        '${_visibleMonth.year} 年 ${_visibleMonth.month} 月',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: _ReportColors.text,
                          fontSize: 16,
                          height: 1,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('betting-report-calendar-next-month'),
                      onPressed: nextMonth.isAfter(lastMonth)
                          ? null
                          : () => _changeMonth(1),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 38,
                        height: 31,
                      ),
                      icon: const Icon(
                        Icons.arrow_right,
                        color: _ReportColors.green,
                        size: 30,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0xFFBCBFBE)),
              SizedBox(
                height: dialogWidth * .63,
                child: GridView.builder(
                  padding: const EdgeInsets.only(top: 3),
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: 42,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    crossAxisSpacing: 1,
                    mainAxisSpacing: 1,
                    mainAxisExtent: 28,
                  ),
                  itemBuilder: (context, index) {
                    final monthStart = DateTime.utc(
                      _visibleMonth.year,
                      _visibleMonth.month,
                      1,
                    );
                    final offset = monthStart.weekday % 7;
                    final day = index - offset + 1;
                    final date = DateTime.utc(
                      _visibleMonth.year,
                      _visibleMonth.month,
                      day,
                      12,
                    );
                    if (date.month != _visibleMonth.month) {
                      return const SizedBox.shrink();
                    }
                    final isDisabled =
                        date.isBefore(widget.firstDate) ||
                        date.isAfter(widget.lastDate);
                    final selected =
                        date.year == _selectedDate.year &&
                        date.month == _selectedDate.month &&
                        date.day == _selectedDate.day;
                    return InkWell(
                      key: ValueKey(
                        'betting-report-calendar-day-${_dateKey(date)}',
                      ),
                      onTap: isDisabled
                          ? null
                          : () => setState(() => _selectedDate = date),
                      customBorder: const CircleBorder(),
                      child: Center(
                        child: Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: selected
                                ? const Color(0xFFC83B35)
                                : Colors.transparent,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '$day',
                            style: TextStyle(
                              color: isDisabled
                                  ? const Color(0xFFB8B8B8)
                                  : selected
                                  ? Colors.white
                                  : _ReportColors.text,
                              fontSize: 14,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _CalendarAction(
                      label: '今天',
                      onPressed: _selectToday,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: _CalendarAction(
                      label: '确定',
                      onPressed: () => Navigator.of(context).pop(_selectedDate),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: _CalendarAction(
                      label: '取消',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CalendarAction extends StatelessWidget {
  const _CalendarAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: Material(
        color: _ReportColors.green,
        borderRadius: BorderRadius.circular(4),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(4),
          child: Center(
            child: Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 14),
            ),
          ),
        ),
      ),
    );
  }
}

class _SettlementConfirmDialog extends StatelessWidget {
  const _SettlementConfirmDialog();

  @override
  Widget build(BuildContext context) {
    return _ReferenceDialog(
      title: '提示',
      message: '是否将30分钟之前未结算的佣金结算到余额？',
      actions: [
        _DialogAction(
          label: '确认',
          onPressed: () => Navigator.of(context).pop(true),
        ),
        _DialogAction(
          label: '取消',
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    );
  }
}

class _SettlementResultDialog extends StatelessWidget {
  const _SettlementResultDialog({required this.message, required this.success});

  final String message;
  final bool success;

  @override
  Widget build(BuildContext context) {
    return _ReferenceDialog(
      title: '提示',
      message: message,
      actions: [
        _DialogAction(
          label: '确定',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      messageColor: success ? Colors.white : const Color(0xFFFFE6E6),
    );
  }
}

class _ReferenceDialog extends StatelessWidget {
  const _ReferenceDialog({
    required this.title,
    required this.message,
    required this.actions,
    this.messageColor = Colors.white,
  });

  final String title;
  final String message;
  final List<_DialogAction> actions;
  final Color messageColor;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: SizedBox(
        width: math.min(width * .68, 560.0),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
          decoration: BoxDecoration(
            color: const Color(0xFF686A69),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFB7B7B7)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Color(0xFFD88A24),
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: messageColor,
                  fontSize: 17,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  for (var index = 0; index < actions.length; index++) ...[
                    if (index > 0) const SizedBox(width: 12),
                    Expanded(child: actions[index]),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DialogAction extends StatelessWidget {
  const _DialogAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _ReportColors.green,
          border: Border.all(color: const Color(0xFFB7D1B3)),
          borderRadius: BorderRadius.circular(4),
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(4),
          child: Center(
            child: Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
          ),
        ),
      ),
    );
  }
}

String _formatDate(DateTime value) {
  return '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}

String _dateKey(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

String _formatBetTime(String value) {
  if (value.isEmpty) return '—';
  final match = RegExp(r'^\d{4}-(\d{2})-(\d{2})[ T](\d{2}:\d{2}:\d{2})')
      .firstMatch(value);
  if (match != null) {
    return '${match.group(1)}/${match.group(2)} ${match.group(3)}';
  }
  return value.replaceFirst('T', ' ').replaceAll('.000Z', '');
}

String _formatAmount(num value) {
  final doubleValue = value.toDouble();
  return doubleValue == doubleValue.truncateToDouble()
      ? doubleValue.truncate().toString()
      : doubleValue.toStringAsFixed(2);
}

String _formatCurrency(num value) {
  final doubleValue = value.toDouble();
  final sign = doubleValue < 0 ? '-' : '';
  return '¥$sign${_formatAmount(doubleValue.abs())}';
}

String _formatSignedAmount(num value) => _formatCurrency(value);

Color _resultColor(String value) {
  if (value.contains('龙') || value.contains('庄')) {
    return const Color(0xFFC83B35);
  }
  if (value.contains('虎') || value.contains('闲')) {
    return const Color(0xFF4C81A5);
  }
  if (value.contains('和')) return const Color(0xFF4D8A50);
  return _ReportColors.text;
}
