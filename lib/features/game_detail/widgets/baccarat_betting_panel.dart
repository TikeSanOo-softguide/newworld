import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../lobby/realtime/live_table_events.dart';
import '../baccarat_detail_models.dart';
import '../detail_layout_breakpoints.dart';
import 'live_card_overlay.dart';

const _selectedChipFootprintFactor = (1 + 2 / 15) * 1.05 + 4 / 65;

class BaccaratBettingPanel extends StatelessWidget {
  const BaccaratBettingPanel({
    super.key,
    required this.options,
    required this.confirmedBets,
    required this.confirmedTotalAmount,
    required this.pendingBets,
    required this.poolTotals,
    required this.chipDenominations,
    required this.selectedChip,
    required this.balance,
    required this.minBet,
    required this.maxBet,
    required this.bettingOpen,
    required this.secondsRemaining,
    required this.submitting,
    this.submittingResultId,
    required this.canceling,
    required this.onSelectChip,
    required this.onPlaceBet,
    required this.onConfirmZone,
    required this.onCancelZone,
    required this.onCancel,
    this.onRepeat,
    this.repeating = false,
    required this.onHistory,
    required this.onCustomerService,
    this.longhu = false,
    this.deskId = 0,
    this.cards,
    this.cardRevealAfter = cardRevealDelay,
    this.boardBanner,
  });

  final List<BaccaratResultOption> options;
  final Map<String, BaccaratConfirmedBet> confirmedBets;
  final num confirmedTotalAmount;
  final Map<int, num> pendingBets;
  final Map<String, num> poolTotals;
  final List<int> chipDenominations;
  final int? selectedChip;
  final num balance;
  final num minBet;
  final num maxBet;
  final bool bettingOpen;
  final int secondsRemaining;
  final bool submitting;
  final int? submittingResultId;
  final bool canceling;
  final ValueChanged<int> onSelectChip;
  final bool Function(BaccaratResultOption) onPlaceBet;
  final ValueChanged<BaccaratResultOption> onConfirmZone;
  final ValueChanged<BaccaratResultOption> onCancelZone;
  final VoidCallback onCancel;
  final VoidCallback? onRepeat;
  final bool repeating;
  final VoidCallback onHistory;
  final VoidCallback onCustomerService;
  final bool longhu;

  /// Changing desks builds a new tray at the first coin. Selection stays
  /// with [selectedChip] and does not follow the scroll offset.
  final int deskId;
  final DeskCardSnapshot? cards;
  final Duration cardRevealAfter;

  /// Cross-desk result line drawn across the top of the blue board.
  final Widget? boardBanner;

  @override
  Widget build(BuildContext context) {
    final totalBet = confirmedTotalAmount;
    final optionsByKey = {for (final option in options) option.key: option};
    final allowCancelConfirmed =
        bettingOpen && secondsRemaining > 5 && confirmedBets.isNotEmpty;
    return _BetChipFlightLayer(
      key: ValueKey('bet-chip-flight-layer-$deskId-$longhu'),
      builder: (context, flights) => LayoutBuilder(
        builder: (context, constraints) {
          final bounded = constraints.maxHeight.isFinite;
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 390.0;
          final compact = width < detailCompactWidthBreakpoint;
          final balanceHeight = bounded
              ? constraints.maxHeight * (compact ? 0.14 : 0.180)
              : 44.0;
          final chipRowHeight = bounded
              ? constraints.maxHeight * (compact ? 0.16 : 0.210)
              : 58.0;
          final actionButtonWidth = compact
              ? (width * 0.186).clamp(68.0, 80.0).toDouble()
              : (width * 0.19).clamp(90.0, 160.0).toDouble();
          final boardRadius = width * (compact ? 0.04 : 0.026);
          final boardInset = width * 0.012;
          const panelBlue = Color(0xFF174767);
          final boardGapTop = compact ? width * 0.04 : 0.0;
          final boardGapBottom = compact ? width * 0.02 : 0.0;
          final board = Padding(
            padding: EdgeInsets.symmetric(horizontal: boardInset),
            child: Container(
              key: const ValueKey('baccarat-betting-board'),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Color(0xFF153D5B),
                    Color(0xFF194B6C),
                    Color(0xFF153D5B),
                  ],
                ),
                borderRadius: BorderRadius.circular(boardRadius),
              ),
              foregroundDecoration: BoxDecoration(
                border: Border.all(
                  color: const Color(0xFF3FA7ED),
                  width: (width * 0.003).clamp(1.2, 2.5),
                ),
                borderRadius: BorderRadius.circular(boardRadius),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(
                  math.max(0, boardRadius - 2),
                ),
                clipBehavior: Clip.none,
                child: LayoutBuilder(
                  builder: (context, boardConstraints) => Stack(
                    fit: StackFit.expand,
                    clipBehavior: Clip.none,
                    children: [
                      longhu
                          ? _longhuBoard(optionsByKey, compact, flights)
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  flex: 29,
                                  child: _BetZone(
                                    compact: compact,
                                    option: optionsByKey['player'],
                                    label: '闲',
                                    color: const Color(0xFF3B91C7),
                                    confirmed:
                                        confirmedBets['player']?.amount ?? 0,
                                    pending:
                                        pendingBets[optionsByKey['player']
                                            ?.id] ??
                                        0,
                                    poolAmount: _poolAmount(
                                      optionsByKey['player'],
                                      poolTotals,
                                    ),
                                    enabled: bettingOpen,
                                    submitting:
                                        submittingResultId ==
                                        optionsByKey['player']?.id,
                                    chipTargetKey: flights.targetKeyFor(
                                      optionsByKey['player']?.id,
                                    ),
                                    hideChip: flights.isTargetInFlight(
                                      flights.targetKeyFor(
                                        optionsByKey['player']?.id,
                                      ),
                                    ),
                                    onTap: () {
                                      final option = optionsByKey['player'];
                                      _placeBetWithFlight(
                                        option,
                                        flights.targetKeyFor(option?.id),
                                        flights,
                                      );
                                    },
                                    onConfirm: () {
                                      final option = optionsByKey['player'];
                                      if (option != null) onConfirmZone(option);
                                    },
                                    onCancelStage: () {
                                      final option = optionsByKey['player'];
                                      if (option != null) {
                                        flights.cancelTarget(
                                          flights.targetKeyFor(option.id),
                                        );
                                        onCancelZone(option);
                                      }
                                    },
                                  ),
                                ),
                                const _ZoneDivider(),
                                Expanded(
                                  flex: 42,
                                  child: Column(
                                    children: [
                                      Expanded(
                                        flex: 1,
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Expanded(
                                              child: _BetZone(
                                                compact: compact,
                                                option:
                                                    optionsByKey['playerPair'],
                                                label: '闲对',
                                                color: const Color(0xFF3B91C7),
                                                confirmed:
                                                    confirmedBets['playerPair']
                                                        ?.amount ??
                                                    0,
                                                pending:
                                                    pendingBets[optionsByKey['playerPair']
                                                        ?.id] ??
                                                    0,
                                                poolAmount: _poolAmount(
                                                  optionsByKey['playerPair'],
                                                  poolTotals,
                                                ),
                                                enabled: bettingOpen,
                                                submitting:
                                                    submittingResultId ==
                                                    optionsByKey['playerPair']
                                                        ?.id,
                                                chipTargetKey: flights
                                                    .targetKeyFor(
                                                      optionsByKey['playerPair']
                                                          ?.id,
                                                    ),
                                                hideChip: flights
                                                    .isTargetInFlight(
                                                      flights.targetKeyFor(
                                                        optionsByKey['playerPair']
                                                            ?.id,
                                                      ),
                                                    ),
                                                onTap: () {
                                                  final option =
                                                      optionsByKey['playerPair'];
                                                  _placeBetWithFlight(
                                                    option,
                                                    flights.targetKeyFor(
                                                      option?.id,
                                                    ),
                                                    flights,
                                                  );
                                                },
                                                onConfirm: () {
                                                  final option =
                                                      optionsByKey['playerPair'];
                                                  if (option != null) {
                                                    onConfirmZone(option);
                                                  }
                                                },
                                                onCancelStage: () {
                                                  final option =
                                                      optionsByKey['playerPair'];
                                                  if (option != null) {
                                                    flights.cancelTarget(
                                                      flights.targetKeyFor(
                                                        option.id,
                                                      ),
                                                    );
                                                    onCancelZone(option);
                                                  }
                                                },
                                              ),
                                            ),
                                            const _ZoneDivider(),
                                            Expanded(
                                              child: _BetZone(
                                                compact: compact,
                                                option:
                                                    optionsByKey['bankerPair'],
                                                label: '庄对',
                                                color: const Color(0xFFF2172D),
                                                confirmed:
                                                    confirmedBets['bankerPair']
                                                        ?.amount ??
                                                    0,
                                                pending:
                                                    pendingBets[optionsByKey['bankerPair']
                                                        ?.id] ??
                                                    0,
                                                poolAmount: _poolAmount(
                                                  optionsByKey['bankerPair'],
                                                  poolTotals,
                                                ),
                                                enabled: bettingOpen,
                                                submitting:
                                                    submittingResultId ==
                                                    optionsByKey['bankerPair']
                                                        ?.id,
                                                chipTargetKey: flights
                                                    .targetKeyFor(
                                                      optionsByKey['bankerPair']
                                                          ?.id,
                                                    ),
                                                hideChip: flights
                                                    .isTargetInFlight(
                                                      flights.targetKeyFor(
                                                        optionsByKey['bankerPair']
                                                            ?.id,
                                                      ),
                                                    ),
                                                onTap: () {
                                                  final option =
                                                      optionsByKey['bankerPair'];
                                                  _placeBetWithFlight(
                                                    option,
                                                    flights.targetKeyFor(
                                                      option?.id,
                                                    ),
                                                    flights,
                                                  );
                                                },
                                                onConfirm: () {
                                                  final option =
                                                      optionsByKey['bankerPair'];
                                                  if (option != null) {
                                                    onConfirmZone(option);
                                                  }
                                                },
                                                onCancelStage: () {
                                                  final option =
                                                      optionsByKey['bankerPair'];
                                                  if (option != null) {
                                                    flights.cancelTarget(
                                                      flights.targetKeyFor(
                                                        option.id,
                                                      ),
                                                    );
                                                    onCancelZone(option);
                                                  }
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const _ZoneDivider(vertical: false),
                                      Expanded(
                                        flex: 1,
                                        child: _BetZone(
                                          compact: compact,
                                          option: optionsByKey['tie'],
                                          label: '和',
                                          color: const Color(0xFF32B760),
                                          oddsBeside: true,
                                          confirmed:
                                              confirmedBets['tie']?.amount ?? 0,
                                          pending:
                                              pendingBets[optionsByKey['tie']
                                                  ?.id] ??
                                              0,
                                          poolAmount: _poolAmount(
                                            optionsByKey['tie'],
                                            poolTotals,
                                          ),
                                          enabled: bettingOpen,
                                          submitting:
                                              submittingResultId ==
                                              optionsByKey['tie']?.id,
                                          chipTargetKey: flights.targetKeyFor(
                                            optionsByKey['tie']?.id,
                                          ),
                                          hideChip: flights.isTargetInFlight(
                                            flights.targetKeyFor(
                                              optionsByKey['tie']?.id,
                                            ),
                                          ),
                                          onTap: () {
                                            final option = optionsByKey['tie'];
                                            _placeBetWithFlight(
                                              option,
                                              flights.targetKeyFor(option?.id),
                                              flights,
                                            );
                                          },
                                          onConfirm: () {
                                            final option = optionsByKey['tie'];
                                            if (option != null) {
                                              onConfirmZone(option);
                                            }
                                          },
                                          onCancelStage: () {
                                            final option = optionsByKey['tie'];
                                            if (option != null) {
                                              flights.cancelTarget(
                                                flights.targetKeyFor(option.id),
                                              );
                                              onCancelZone(option);
                                            }
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const _ZoneDivider(),
                                Expanded(
                                  flex: 29,
                                  child: _BetZone(
                                    compact: compact,
                                    option: optionsByKey['banker'],
                                    label: '庄',
                                    color: const Color(0xFFF2172D),
                                    confirmed:
                                        confirmedBets['banker']?.amount ?? 0,
                                    pending:
                                        pendingBets[optionsByKey['banker']
                                            ?.id] ??
                                        0,
                                    poolAmount: _poolAmount(
                                      optionsByKey['banker'],
                                      poolTotals,
                                    ),
                                    enabled: bettingOpen,
                                    submitting:
                                        submittingResultId ==
                                        optionsByKey['banker']?.id,
                                    chipTargetKey: flights.targetKeyFor(
                                      optionsByKey['banker']?.id,
                                    ),
                                    hideChip: flights.isTargetInFlight(
                                      flights.targetKeyFor(
                                        optionsByKey['banker']?.id,
                                      ),
                                    ),
                                    onTap: () {
                                      final option = optionsByKey['banker'];
                                      _placeBetWithFlight(
                                        option,
                                        flights.targetKeyFor(option?.id),
                                        flights,
                                      );
                                    },
                                    onConfirm: () {
                                      final option = optionsByKey['banker'];
                                      if (option != null) onConfirmZone(option);
                                    },
                                    onCancelStage: () {
                                      final option = optionsByKey['banker'];
                                      if (option != null) {
                                        flights.cancelTarget(
                                          flights.targetKeyFor(option.id),
                                        );
                                        onCancelZone(option);
                                      }
                                    },
                                  ),
                                ),
                              ],
                            ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: boardConstraints.maxHeight * 0.9,
                        child: ClipRect(
                          key: const ValueKey('baccarat-card-dealing-area'),
                          child: LiveCardOverlay(
                            snapshot: cards,
                            longhu: longhu,
                            revealAfter: cardRevealAfter,
                          ),
                        ),
                      ),
                      if (boardBanner != null)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: boardBanner!,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
          final chips = SizedBox(
            height: chipRowHeight,
            child: ColoredBox(
              color: panelBlue,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
                child: _chipRow(
                  allowCancelConfirmed: allowCancelConfirmed,
                  compact: compact,
                  flights: flights,
                ),
              ),
            ),
          );
          return Stack(
            key: flights.stackKey,
            clipBehavior: Clip.none,
            children: [
              ColoredBox(
                color: panelBlue,
                child: Column(
                  mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
                  children: [
                    Container(
                      height: balanceHeight,
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 6 : 10,
                      ),
                      color: const Color(0xFF14263A),
                      child: Row(
                        children: [
                          Expanded(
                            child: _AmountMetric(
                              label: '总分',
                              value: _formatAmount(balance),
                              compact: compact,
                            ),
                          ),
                          Expanded(
                            child: _AmountMetric(
                              label: '投注',
                              value: _formatAmount(totalBet),
                              compact: compact,
                            ),
                          ),
                          SizedBox(
                            width: actionButtonWidth,
                            child: _ActionIconButton(
                              label: '在线客服',
                              onPressed: onCustomerService,
                              compact: compact,
                            ),
                          ),
                          SizedBox(width: compact ? 3 : 6),
                          SizedBox(
                            width: actionButtonWidth,
                            child: _ActionIconButton(
                              label: '下注记录',
                              showDot: true,
                              onPressed: onHistory,
                              compact: compact,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (bounded) SizedBox(height: boardGapTop),
                    if (bounded)
                      Expanded(child: board)
                    else
                      SizedBox(height: width * 0.46, child: board),
                    if (bounded) SizedBox(height: boardGapBottom),
                    chips,
                  ],
                ),
              ),
              flights.overlay,
            ],
          );
        },
      ),
    );
  }

  void _placeBetWithFlight(
    BaccaratResultOption? option,
    GlobalKey? targetKey,
    _BetChipFlightLayerState flights,
  ) {
    if (option == null) return;
    final denomination = selectedChip;
    final origin = flights.captureSource();
    if (onPlaceBet(option) &&
        denomination != null &&
        targetKey != null &&
        origin != null) {
      flights.animate(
        denomination: denomination,
        targetKey: targetKey,
        origin: origin,
      );
    }
  }

  Widget _chipRow({
    required bool allowCancelConfirmed,
    required bool compact,
    required _BetChipFlightLayerState flights,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final actionWidth = compact
            ? (constraints.maxWidth * 0.13).clamp(48.0, 54.0).toDouble()
            : (constraints.maxWidth * 0.134).clamp(52.0, 120.0).toDouble();
        final rowHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 58.0;
        final actionHeight = math.min(
          rowHeight * (compact ? 0.78 : 0.72),
          (constraints.maxWidth * (compact ? 0.11 : 0.09)).clamp(
            38.0,
            compact ? 46.0 : 76.0,
          ),
        );
        final chipActionGap = constraints.maxWidth * (compact ? 0.012 : 0.018);
        final actionGap = constraints.maxWidth * (compact ? 0.014 : 0.02);
        final trailingInset = constraints.maxWidth * (compact ? 0.02 : 0.04);
        final chipWidth = math.max(
          0.0,
          constraints.maxWidth -
              actionWidth * 2 -
              chipActionGap -
              actionGap -
              trailingInset,
        );
        final itemExtent = chipWidth / 4;
        final chipSide = math.min(
          rowHeight * (compact ? 0.80 : 0.88),
          math.max(0.0, itemExtent / _selectedChipFootprintFactor),
        );
        return Row(
          children: [
            SizedBox(
              width: chipWidth,
              child: chipDenominations.isEmpty
                  ? const Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : _ChipStrip(
                      key: ValueKey('chip-strip-$deskId'),
                      denominations: chipDenominations,
                      itemExtent: itemExtent,
                      chipSide: chipSide,
                      selectedChip: selectedChip,
                      selectedChipKey: flights.selectedChipKey,
                      onSelectChip: onSelectChip,
                    ),
            ),
            SizedBox(width: chipActionGap),
            SizedBox(
              width: actionWidth,
              height: actionHeight,
              child: _BetActionButton(
                label: '取消',
                color: const Color(0xFFFD0000),
                borderColor: const Color(0xFFF0F0F0),
                fontSize: compact ? 14 : 18,
                enabled: !canceling && allowCancelConfirmed,
                dimWhenDisabled: false,
                loading: canceling,
                onPressed: () {
                  flights.cancelAll();
                  onCancel();
                },
              ),
            ),
            SizedBox(width: actionGap),
            SizedBox(
              width: actionWidth,
              height: actionHeight,
              child: _BetActionButton(
                label: '续投',
                color: const Color(0xFF171A11),
                borderColor: const Color(0xFFDCB20F),
                textColor: Colors.white,
                fontSize: compact ? 14 : 18,
                enabled: onRepeat != null && !repeating,
                dimWhenDisabled: false,
                loading: repeating,
                onPressed: onRepeat ?? () {},
              ),
            ),
            SizedBox(width: trailingInset),
          ],
        );
      },
    );
  }

  Widget _longhuBoard(
    Map<String, BaccaratResultOption> optionsByKey,
    bool compact,
    _BetChipFlightLayerState flights,
  ) {
    Widget zone(String key, String fallback, Color color) {
      final option = optionsByKey[key];
      return _BetZone(
        compact: compact,
        option: option,
        label: option?.name.isNotEmpty == true ? option!.name : fallback,
        color: color,
        confirmed: confirmedBets[key]?.amount ?? 0,
        pending: pendingBets[option?.id] ?? 0,
        poolAmount: _poolAmount(option, poolTotals),
        enabled: bettingOpen,
        submitting: submittingResultId == option?.id,
        chipTargetKey: flights.targetKeyFor(option?.id),
        hideChip: flights.isTargetInFlight(flights.targetKeyFor(option?.id)),
        onTap: () {
          _placeBetWithFlight(
            option,
            flights.targetKeyFor(option?.id),
            flights,
          );
        },
        onConfirm: () {
          if (option != null) onConfirmZone(option);
        },
        onCancelStage: () {
          if (option != null) {
            flights.cancelTarget(flights.targetKeyFor(option.id));
            onCancelZone(option);
          }
        },
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: zone('dragon', '龙', const Color(0xFFF2172D))),
        const _ZoneDivider(),
        Expanded(child: zone('tie', '和', const Color(0xFF32B760))),
        const _ZoneDivider(),
        Expanded(child: zone('tiger', '虎', const Color(0xFF3B91C7))),
      ],
    );
  }
}

class _BetChipFlightLayer extends StatefulWidget {
  const _BetChipFlightLayer({super.key, required this.builder});

  final Widget Function(BuildContext context, _BetChipFlightLayerState flights)
  builder;

  @override
  State<_BetChipFlightLayer> createState() => _BetChipFlightLayerState();
}

class _BetChipFlight {
  const _BetChipFlight({
    required this.id,
    required this.denomination,
    required this.targetKey,
    required this.controller,
    required this.position,
    required this.size,
  });

  final int id;
  final int denomination;
  final GlobalKey targetKey;
  final AnimationController controller;
  final Animation<Offset> position;
  final double size;
}

class _BetChipFlightOrigin {
  const _BetChipFlightOrigin({required this.center, required this.size});

  final Offset center;
  final double size;
}

class _BetChipFlightLayerState extends State<_BetChipFlightLayer>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const _flightDuration = Duration(milliseconds: 280);

  final stackKey = GlobalKey(debugLabel: 'bet-chip-flight-stack');
  final selectedChipKey = GlobalKey(debugLabel: 'selected-bet-chip');
  final Map<int, GlobalKey> _targetKeys = {};
  final Map<int, GlobalKey> _pendingRequests = {};
  final List<_BetChipFlight> _flights = [];
  var _nextFlightId = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  GlobalKey? targetKeyFor(int? resultId) {
    if (resultId == null) return null;
    return _targetKeys.putIfAbsent(
      resultId,
      () => GlobalKey(debugLabel: 'bet-chip-target-$resultId'),
    );
  }

  bool isTargetInFlight(GlobalKey? targetKey) {
    if (targetKey == null) return false;
    return _pendingRequests.values.contains(targetKey) ||
        _flights.any((flight) => flight.targetKey == targetKey);
  }

  _BetChipFlightOrigin? captureSource() {
    final sourceBox = _renderBox(selectedChipKey);
    if (sourceBox == null) return null;
    return _BetChipFlightOrigin(
      center: sourceBox.localToGlobal(sourceBox.size.center(Offset.zero)),
      size: sourceBox.size.shortestSide,
    );
  }

  void animate({
    required int denomination,
    required GlobalKey targetKey,
    required _BetChipFlightOrigin origin,
  }) {
    final id = _nextFlightId++;
    setState(() => _pendingRequests[id] = targetKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _pendingRequests[id] != targetKey) return;
      final targetBox = _renderBox(targetKey);
      final overlayBox = _renderBox(stackKey);
      if (targetBox == null || overlayBox == null) {
        setState(() => _pendingRequests.remove(id));
        return;
      }

      final start = overlayBox.globalToLocal(origin.center);
      final end = overlayBox.globalToLocal(
        targetBox.localToGlobal(targetBox.size.center(Offset.zero)),
      );
      final controller = AnimationController(
        vsync: this,
        duration: _flightDuration,
      );
      final flight = _BetChipFlight(
        id: id,
        denomination: denomination,
        targetKey: targetKey,
        controller: controller,
        position: Tween<Offset>(begin: start, end: end).animate(controller),
        size: origin.size,
      );
      controller.addStatusListener((status) {
        if (status != AnimationStatus.completed) return;
        if (mounted) {
          setState(() => _flights.remove(flight));
        }
        controller.dispose();
      });
      setState(() {
        _pendingRequests.remove(id);
        _flights.add(flight);
      });
      controller.forward();
    });
  }

  RenderBox? _renderBox(GlobalKey key) {
    final renderObject = key.currentContext?.findRenderObject();
    return renderObject is RenderBox && renderObject.hasSize
        ? renderObject
        : null;
  }

  void cancelTarget(GlobalKey? targetKey) {
    if (targetKey == null) return;
    final pendingIds = _pendingRequests.entries
        .where((entry) => entry.value == targetKey)
        .map((entry) => entry.key)
        .toList();
    final removed = _flights
        .where((flight) => flight.targetKey == targetKey)
        .toList();
    if (pendingIds.isEmpty && removed.isEmpty) return;
    setState(() {
      for (final id in pendingIds) {
        _pendingRequests.remove(id);
      }
      _flights.removeWhere((flight) => flight.targetKey == targetKey);
    });
    for (final flight in removed) {
      flight.controller.dispose();
    }
  }

  void cancelAll() {
    if (_pendingRequests.isEmpty && _flights.isEmpty) return;
    final removed = List<_BetChipFlight>.of(_flights);
    setState(() {
      _pendingRequests.clear();
      _flights.clear();
    });
    for (final flight in removed) {
      flight.controller.dispose();
    }
  }

  @override
  void didChangeMetrics() => cancelAll();

  Widget get overlay => Positioned.fill(
    child: IgnorePointer(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final flight in _flights)
            AnimatedBuilder(
              animation: flight.controller,
              child: _chipImage(flight),
              builder: (context, child) {
                final size = flight.size;
                final position = flight.position.value;
                return Positioned(
                  left: position.dx - size / 2,
                  top: position.dy - size / 2,
                  width: size,
                  height: size,
                  child: child!,
                );
              },
            ),
        ],
      ),
    ),
  );

  Widget _chipImage(_BetChipFlight flight) {
    final image = Image.asset(
      'assets/images/coins/${flight.denomination}chip.png',
      key: ValueKey('bet-chip-flight-${flight.id}'),
      fit: BoxFit.contain,
    );
    final colorFilter = _referenceChipColorFilter(flight.denomination);
    return colorFilter == null
        ? image
        : ColorFiltered(colorFilter: colorFilter, child: image);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, this);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final flight in _flights) {
      flight.controller.dispose();
    }
    _pendingRequests.clear();
    _flights.clear();
    super.dispose();
  }
}

class _ChipStrip extends StatefulWidget {
  const _ChipStrip({
    super.key,
    required this.denominations,
    required this.itemExtent,
    required this.chipSide,
    required this.selectedChip,
    required this.selectedChipKey,
    required this.onSelectChip,
  });

  final List<int> denominations;
  final double itemExtent;
  final double chipSide;
  final int? selectedChip;
  final GlobalKey selectedChipKey;
  final ValueChanged<int> onSelectChip;

  @override
  State<_ChipStrip> createState() => _ChipStripState();
}

class _ChipStripState extends State<_ChipStrip> {
  // A new desk builds a new tray. Its first offset is the selected coin's
  // index, clamped to the list. PageStorage is left off so a route cannot
  // put an older pixel offset back after that jump.
  final _controller = ScrollController(keepScrollOffset: false);
  var _attempts = 0;
  var _orientationAttempts = 0;
  var _aligned = false;
  var _hold = false;
  double? _userLogical;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
    _scheduleAlign();
  }

  @override
  void didUpdateWidget(covariant _ChipStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemExtent == widget.itemExtent) return;
    // Layout can correct the old pixel offset before the same coin-slot
    // position is applied to the new width.
    _hold = true;
    _scheduleOrientationRestore();
  }

  /// Slots from the left edge to the selected coin. Fifty is the stand-in
  /// until a denomination has been chosen. The scroll offset is this count
  /// times the item extent, and never past the end of the list.
  double _selectedLogical() {
    final selected = widget.selectedChip;
    var index = selected == null ? -1 : widget.denominations.indexOf(selected);
    if (index < 0) index = widget.denominations.indexOf(50);
    if (index < 0) return 0;
    return index.toDouble();
  }

  void _scheduleAlign() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _aligned) return;
      if (!_ready) {
        if (_attempts++ < 8) _scheduleAlign();
        return;
      }
      final logical = _selectedLogical();
      final maxExtent = _controller.position.maxScrollExtent;
      if (logical > 0 && maxExtent <= 0.5) {
        if (_attempts++ < 8) _scheduleAlign();
        return;
      }
      _jumpToLogical(logical);
      // User scrolling is recorded only after this jump, so the list's
      // initial 0 cannot replace the selected coin's position.
      _aligned = true;
    });
  }

  void _scheduleOrientationRestore() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_ready) {
        if (_orientationAttempts++ < 8) {
          _scheduleOrientationRestore();
        } else {
          _hold = false;
        }
        return;
      }
      _jumpToLogical(_userLogical ?? _selectedLogical());
      _hold = false;
    });
  }

  bool get _ready =>
      widget.itemExtent > 0 &&
      _controller.hasClients &&
      _controller.position.hasContentDimensions &&
      _controller.position.viewportDimension > 0;

  void _jumpToLogical(double logical) {
    final max = _controller.position.maxScrollExtent;
    final target = (logical * widget.itemExtent).clamp(0.0, max).toDouble();
    if ((_controller.offset - target).abs() <= 0.5) return;
    final held = _hold;
    _hold = true;
    _controller.jumpTo(target);
    _hold = held;
  }

  void _onScroll() {
    if (!_aligned || _hold || !mounted || widget.itemExtent <= 0) return;
    if (!_controller.hasClients) return;
    _userLogical = _controller.offset / widget.itemExtent;
  }

  @override
  void dispose() {
    _controller.removeListener(_onScroll);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      key: const ValueKey('baccarat-chip-selector'),
      controller: _controller,
      scrollDirection: Axis.horizontal,
      // Clip at the tray edges so a scrolled coin stops before 取消 and 续投.
      clipBehavior: Clip.hardEdge,
      itemExtent: widget.itemExtent,
      itemCount: widget.denominations.length,
      itemBuilder: (context, index) {
        final chip = widget.denominations[index];
        return Semantics(
          button: true,
          selected: chip == widget.selectedChip,
          label: '筹码 $chip',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => widget.onSelectChip(chip),
            child: Center(
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  _ChipButton(
                    value: chip,
                    size: widget.chipSide,
                    selected: chip == widget.selectedChip,
                  ),
                  if (chip == widget.selectedChip)
                    SizedBox(
                      key: widget.selectedChipKey,
                      width: widget.chipSide * 1.05,
                      height: widget.chipSide * 1.05,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ZoneDivider extends StatelessWidget {
  const _ZoneDivider({this.vertical = true});

  final bool vertical;

  @override
  Widget build(BuildContext context) {
    return vertical
        ? const VerticalDivider(
            width: 1.2,
            thickness: 1.2,
            color: Color(0xFF0A3456),
          )
        : const Divider(height: 1.2, thickness: 1.2, color: Color(0xFF0A3456));
  }
}

class _BetZone extends StatelessWidget {
  const _BetZone({
    required this.compact,
    required this.option,
    required this.label,
    required this.color,
    this.oddsBeside = false,
    required this.confirmed,
    required this.pending,
    required this.poolAmount,
    required this.enabled,
    required this.submitting,
    required this.onTap,
    required this.chipTargetKey,
    required this.hideChip,
    required this.onConfirm,
    required this.onCancelStage,
  });

  final bool compact;
  final BaccaratResultOption? option;
  final String label;
  final Color color;
  final bool oddsBeside;
  final num confirmed;
  final num pending;
  final num? poolAmount;
  final bool enabled;
  final bool submitting;
  final VoidCallback onTap;
  final GlobalKey? chipTargetKey;
  final bool hideChip;
  final VoidCallback onConfirm;
  final VoidCallback onCancelStage;

  @override
  Widget build(BuildContext context) {
    final ink = enabled ? color : color.withValues(alpha: 0.55);
    final odds = option == null ? null : '1:${_formatOdds(option!.ratio)}';
    final stake = confirmed + pending;
    final staged = pending > 0;
    final side = !oddsBeside && label.length == 1;
    return LayoutBuilder(
      builder: (context, constraints) {
        final zoneWidth = constraints.maxWidth;
        final zoneHeight = constraints.maxHeight;
        final labelSize = math.min(
          compact ? (side ? 62.0 : 28.0) : (side ? 120.0 : 48.0),
          math.min(
            zoneHeight * (side ? 0.38 : 0.29),
            zoneWidth * (side ? 0.56 : 0.29),
          ),
        );
        final oddsSize = math.min(
          compact ? (side ? 24.0 : 21.0) : (side ? 42.0 : 34.0),
          math.min(
            zoneHeight * (side ? 0.15 : 0.19),
            zoneWidth * (side ? 0.20 : 0.19),
          ),
        );
        final besideLabelSize = math.min(
          compact ? 38.0 : 68.0,
          math.min(zoneHeight * 0.36, zoneWidth * 0.36),
        );
        final besideOddsSize = math.min(
          compact ? 30.0 : 56.0,
          math.min(zoneHeight * 0.28, zoneWidth * 0.34),
        );
        final amountSize = math.min(
          compact ? 16.0 : (side ? 25.0 : 18.0),
          math.min(zoneHeight * 0.13, zoneWidth * 0.16),
        );
        return Material(
          key: ValueKey('bet-zone-${option?.key}'),
          color: Colors.transparent,
          clipBehavior: Clip.none,
          child: InkWell(
            onTap: enabled && option != null ? onTap : null,
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    compact ? 4 : 6,
                    compact ? 2 : 4,
                    compact ? 4 : 6,
                    staged ? (compact ? 48 : 52) : (compact ? 2 : 4),
                  ),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: oddsBeside
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _plainZoneText(label, ink, besideLabelSize),
                                if (odds != null) ...[
                                  SizedBox(width: compact ? 6 : 14),
                                  _plainZoneText(odds, ink, besideOddsSize),
                                ],
                              ],
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _plainZoneText(label, ink, labelSize),
                                if (odds != null) ...[
                                  SizedBox(
                                    height: side ? (compact ? 3 : 6) : 2,
                                  ),
                                  _plainZoneText(odds, ink, oddsSize),
                                ],
                              ],
                            ),
                    ),
                  ),
                ),
                if (stake > 0)
                  Positioned(
                    top: compact ? -2 : -6,
                    right: 4,
                    child: IgnorePointer(
                      child: Text(
                        _formatAmount(stake),
                        key: ValueKey('zone-amount-${option?.id}'),
                        style: TextStyle(
                          color: const Color(0xFFE2BF29),
                          fontSize: amountSize,
                          fontWeight: FontWeight.w700,
                          height: 1,
                          shadows: const [
                            Shadow(color: Color(0xCC000000), blurRadius: 2),
                          ],
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: compact ? (side ? 20 : 16) : (side ? 28 : 22),
                  left: 0,
                  right: 0,
                  bottom: staged ? (compact ? 48 : 52) : (compact ? 2 : 4),
                  child: IgnorePointer(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final chipSide = math
                            .min(
                              compact ? 46.0 : 62.0,
                              constraints.maxHeight * 0.72,
                            )
                            .clamp(18.0, compact ? 46.0 : 62.0);
                        return Align(
                          alignment: Alignment.topCenter,
                          child: SizedBox(
                            key: chipTargetKey,
                            width: chipSide,
                            height: chipSide,
                            child: stake > 0 && !hideChip
                                ? Image.asset(
                                    'assets/images/coins/${_chipArt(stake)}chip.png',
                                    key: ValueKey('zone-chip-${option?.id}'),
                                    width: chipSide,
                                    height: chipSide,
                                  )
                                : null,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                if (staged)
                  Positioned(
                    left: 2,
                    right: 2,
                    bottom: 3,
                    child: _ZoneStageActions(
                      compact: compact,
                      resultId: option?.id,
                      submitting: submitting,
                      canConfirm: !submitting,
                      onConfirm: onConfirm,
                      onCancel: onCancelStage,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _plainZoneText(String text, Color color, double size) {
    return Text(
      text,
      style: TextStyle(
        color: color,
        fontSize: size,
        fontWeight: FontWeight.w800,
        height: 1,
      ),
    );
  }
}

class _ZoneStageActions extends StatelessWidget {
  const _ZoneStageActions({
    required this.compact,
    required this.resultId,
    required this.submitting,
    required this.canConfirm,
    required this.onConfirm,
    required this.onCancel,
  });

  final bool compact;
  final int? resultId;
  final bool submitting;
  final bool canConfirm;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _StageButton(
            key: ValueKey('zone-confirm-$resultId'),
            label: '确定',
            compact: compact,
            color: const Color(0xFF009900),
            borderColor: const Color(0xFFD0D0D0),
            enabled: canConfirm,
            loading: submitting,
            onPressed: onConfirm,
          ),
          SizedBox(width: compact ? 6 : 31),
          _StageButton(
            key: ValueKey('zone-cancel-$resultId'),
            label: '取消',
            compact: compact,
            color: const Color(0xFFFE0000),
            enabled: !submitting,
            loading: false,
            onPressed: onCancel,
          ),
        ],
      ),
    );
  }
}

class _StageButton extends StatelessWidget {
  const _StageButton({
    super.key,
    required this.label,
    required this.compact,
    required this.color,
    required this.enabled,
    required this.loading,
    required this.onPressed,
    this.borderColor,
  });

  final String label;
  final bool compact;
  final Color color;
  final Color? borderColor;
  final bool enabled;
  final bool loading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final fill = enabled ? color : color.withValues(alpha: 0.45);
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: SizedBox(
        width: compact ? 48 : 68,
        height: compact ? 38 : 47,
        child: Material(
          color: fill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4),
            side: BorderSide(
              color: borderColor ?? Colors.transparent,
              width: borderColor == null ? 0 : 1.5,
            ),
          ),
          child: InkWell(
            onTap: enabled ? onPressed : null,
            customBorder: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
            child: Center(
              child: loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      label,
                      style:
                          const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            height: 1,
                            letterSpacing: 8,
                          ).copyWith(
                            fontSize: compact ? 14 : 18,
                            letterSpacing: compact ? 2 : 8,
                          ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BetActionButton extends StatelessWidget {
  const _BetActionButton({
    required this.label,
    required this.color,
    required this.enabled,
    required this.loading,
    required this.onPressed,
    this.fontSize = 18,
    this.borderColor,
    this.textColor = Colors.white,
    this.dimWhenDisabled = true,
  });

  final String label;
  final Color color;
  final Color? borderColor;
  final Color textColor;
  final bool enabled;
  final bool dimWhenDisabled;
  final bool loading;
  final VoidCallback onPressed;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final activeColor = enabled || !dimWhenDisabled
        ? color
        : color.withValues(alpha: 0.48);
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(7),
          child: Ink(
            decoration: BoxDecoration(
              color: activeColor,
              border: Border.all(color: borderColor ?? activeColor, width: 1.4),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Center(
              child: loading
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: textColor,
                      ),
                    )
                  : Text(
                      label,
                      style: TextStyle(
                        color: textColor,
                        fontSize: fontSize,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChipButton extends StatefulWidget {
  const _ChipButton({
    required this.value,
    required this.selected,
    this.size = 40,
  });

  final int value;
  final bool selected;
  final double size;

  @override
  State<_ChipButton> createState() => _ChipButtonState();
}

class _ChipButtonState extends State<_ChipButton>
    with TickerProviderStateMixin {
  // Member ChipItem: 200ms scale to 1.05, then a thicker gold ring that spins
  // for 3.2s. The ring stays behind the full chip image.
  late final AnimationController _spin;
  late final AnimationController _select;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    );
    _select = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _select.addStatusListener((status) {
      if (status == AnimationStatus.dismissed && !widget.selected) {
        _spin.stop();
      }
    });
    if (widget.selected) {
      _select.value = 1;
      _spin.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _ChipButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected == oldWidget.selected) return;
    if (widget.selected) {
      _spin.value = 0;
      _spin.repeat();
      _select.forward();
    } else {
      _select.reverse();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    _select.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final outset = size / 15;
    final glow = size * 2 / 65;
    final extent = size * _selectedChipFootprintFactor;
    final chipImage = Image.asset(
      'assets/images/coins/${widget.value}chip.png',
      key: ValueKey('chip-image-${widget.value}'),
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
    final colorFilter = _referenceChipColorFilter(widget.value);
    return SizedBox(
      width: size,
      height: size,
      child: OverflowBox(
        alignment: Alignment.center,
        minWidth: 0,
        minHeight: 0,
        maxWidth: extent,
        maxHeight: extent,
        child: AnimatedBuilder(
          animation: Listenable.merge([_select, _spin]),
          builder: (context, _) {
            final t = _select.value;
            return Transform.scale(
              key: ValueKey('chip-scale-${widget.value}'),
              scale: 1 + 0.05 * t,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  if (widget.selected || t > 0)
                    Opacity(
                      opacity: t,
                      child: SizedBox(
                        width: size + outset * 2,
                        height: size + outset * 2,
                        child: DecoratedBox(
                          key: widget.selected
                              ? ValueKey('selected-chip-${widget.value}')
                              : null,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: const Color.fromRGBO(255, 230, 0, 0.75),
                                blurRadius: glow,
                              ),
                            ],
                          ),
                          child: Transform.rotate(
                            key: ValueKey('chip-spin-${widget.value}'),
                            angle: _spin.value * math.pi * 2,
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: SweepGradient(
                                  colors: [
                                    Color(0xFFFFE94D),
                                    Color(0xFFFF9F1A),
                                    Color(0xFFFFE94D),
                                    Color(0xFFFF9F1A),
                                    Color(0xFFFFE94D),
                                    Color(0xFFFF9F1A),
                                    Color(0xFFFFE94D),
                                    Color(0xFFFF9F1A),
                                    Color(0xFFFFE94D),
                                  ],
                                  stops: [
                                    0,
                                    0.125,
                                    0.25,
                                    0.375,
                                    0.5,
                                    0.625,
                                    0.75,
                                    0.875,
                                    1,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (colorFilter == null)
                    chipImage
                  else
                    ColorFiltered(colorFilter: colorFilter, child: chipImage),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AmountMetric extends StatelessWidget {
  const _AmountMetric({
    required this.label,
    required this.value,
    required this.compact,
  });

  final String label;
  final String value;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      alignment: Alignment.centerLeft,
      fit: BoxFit.scaleDown,
      child: RichText(
        text: TextSpan(
          text: '$label:$value',
          style: TextStyle(
            color: Colors.white,
            fontSize: compact ? 16 : 24,
            fontWeight: compact ? FontWeight.w500 : FontWeight.w600,
            height: 1,
          ),
        ),
      ),
    );
  }
}

class _HistoryNotificationDot extends StatefulWidget {
  const _HistoryNotificationDot({required this.size});

  final double size;

  @override
  State<_HistoryNotificationDot> createState() =>
      _HistoryNotificationDotState();
}

class _HistoryNotificationDotState extends State<_HistoryNotificationDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Color?> _color;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);
    _color = ColorTween(
      begin: const Color(0xFF49B4F5),
      end: const Color(0xFFF2172D),
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _color,
      builder: (context, _) => DecoratedBox(
        key: const ValueKey('history-notification-dot'),
        decoration: BoxDecoration(color: _color.value, shape: BoxShape.circle),
        child: SizedBox(width: widget.size, height: widget.size),
      ),
    );
  }
}

class _ActionIconButton extends StatelessWidget {
  const _ActionIconButton({
    required this.label,
    required this.onPressed,
    required this.compact,
    this.showDot = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool compact;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 4 : 8,
          vertical: compact ? 4 : 6,
        ),
        backgroundColor: const Color(0xFF1669A6),
        foregroundColor: Colors.white,
        minimumSize: Size(0, compact ? 26 : 42),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(compact ? 14 : 16),
          side: const BorderSide(color: Color(0xFF3FA7ED), width: 1),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.max,
        children: [
          if (showDot) ...[
            _HistoryNotificationDot(size: compact ? 6 : 8),
            SizedBox(width: compact ? 3 : 4),
          ],
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: compact ? 13 : 18, height: 1),
            ),
          ),
        ],
      ),
    );
  }
}

int _chipArt(num amount) {
  const values = [1, 5, 10, 50, 100, 500, 1000, 5000, 10000, 50000];
  var nearest = values.first;
  for (final value in values) {
    if (value > amount) break;
    nearest = value;
  }
  return nearest;
}

ColorFilter? _referenceChipColorFilter(int value) => switch (value) {
  50 => _hueRotationFilter(45),
  100 => const ColorFilter.matrix([
    0.578,
    0.578,
    0.578,
    0,
    -187,
    0.578,
    0.578,
    0.578,
    0,
    -187,
    0.578,
    0.578,
    0.578,
    0,
    -187,
    0,
    0,
    0,
    1,
    0,
  ]),
  500 => _hueRotationFilter(-105),
  1000 => _hueRotationFilter(115),
  _ => null,
};

ColorFilter _hueRotationFilter(double degrees) {
  final radians = degrees * math.pi / 180;
  final cosine = math.cos(radians);
  final sine = math.sin(radians);
  return ColorFilter.matrix([
    0.213 + cosine * 0.787 - sine * 0.213,
    0.715 - cosine * 0.715 - sine * 0.715,
    0.072 - cosine * 0.072 + sine * 0.928,
    0,
    0,
    0.213 - cosine * 0.213 + sine * 0.143,
    0.715 + cosine * 0.285 + sine * 0.140,
    0.072 - cosine * 0.072 - sine * 0.283,
    0,
    0,
    0.213 - cosine * 0.213 - sine * 0.787,
    0.715 - cosine * 0.715 + sine * 0.715,
    0.072 + cosine * 0.928 + sine * 0.072,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ]);
}

String _formatAmount(num amount) =>
    amount == amount.roundToDouble() ? amount.toInt().toString() : '$amount';

String _formatOdds(num odds) {
  final value = odds.toString();
  return value.endsWith('.0') ? value.substring(0, value.length - 2) : value;
}

num? _poolAmount(BaccaratResultOption? option, Map<String, num> totals) {
  if (option == null) return null;
  return totals[option.key] ?? totals['${option.id}'];
}
