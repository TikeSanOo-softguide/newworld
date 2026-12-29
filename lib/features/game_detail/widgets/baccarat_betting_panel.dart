import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../lobby/realtime/live_table_events.dart';
import '../betting_chip_stack.dart';
import '../baccarat_detail_models.dart';
import '../detail_layout_breakpoints.dart';
import '../longhu_board_spec.dart';
import 'live_card_overlay.dart';

/// Selected chip paints a thin gold ring + soft glow outside [chipSide].
/// Keep this tight so four item slots can show complete chips without a peek.
const _selectedChipFootprintFactor = (1 + 2 / 15) * 1.05 + 2.5 / 65;
const _selectedChipGlowOpacity = 0.48;
const _selectedChipGlowBlurOverSize = 1.25 / 65;
const _resultAnimationDelay = Duration(milliseconds: 50);
const _resultAnimationDuration = Duration(milliseconds: 3500);
const _websiteResultTravelDistance = 16 * 16.0;
const _chipStackOverlap = 0.36;
const _fallbackChipDenominations = [
  1,
  5,
  10,
  50,
  100,
  500,
  1000,
  5000,
  10000,
  50000,
  100000,
];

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
    this.roundNo,
    this.deskId = 0,
    this.cards,
    this.cardRevealAfter = cardRevealDelay,
    this.boardBanner,
    this.resultOverlay,
    this.settlementMotion = const {},
    this.settlementAmounts = const {},
    this.settlementFinished = const {},
    this.settlementAnimationId = 0,
    this.resultWinners = const {},
    this.stackChipDenominations = const [],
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
  final ValueChanged<BaccaratResultOption> onPlaceBet;
  final ValueChanged<BaccaratResultOption> onConfirmZone;
  final ValueChanged<BaccaratResultOption> onCancelZone;
  final VoidCallback onCancel;
  final VoidCallback? onRepeat;
  final bool repeating;
  final VoidCallback onHistory;
  final VoidCallback onCustomerService;
  final bool longhu;
  final int? roundNo;

  /// Changing desks builds a new tray at the first coin. Selection stays
  /// with [selectedChip] and does not follow the scroll offset.
  final int deskId;
  final DeskCardSnapshot? cards;
  final Duration cardRevealAfter;

  /// Cross-desk result line drawn across the top of the blue board.
  final Widget? boardBanner;

  /// Current-desk round result pill. Painted in a top-of-board safe slot so
  /// it never covers dealt cards or the chip/action dock.
  final Widget? resultOverlay;
  final Map<String, bool> settlementMotion;
  final Map<String, num> settlementAmounts;
  final Set<String> settlementFinished;
  final int settlementAnimationId;

  /// Result keys that should flash on the board (member-site `flash-win`).
  final Set<String> resultWinners;
  final List<int> stackChipDenominations;

  @override
  Widget build(BuildContext context) {
    final totalBet = confirmedTotalAmount;
    final optionsByKey = {for (final option in options) option.key: option};
    final allowCancelConfirmed =
        bettingOpen && secondsRemaining > 5 && confirmedBets.isNotEmpty;
    return LayoutBuilder(
      builder: (context, constraints) {
        final bounded = constraints.maxHeight.isFinite;
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 390.0;
        final compact = width < detailCompactWidthBreakpoint;
        final stackDenominations = stackChipDenominations.isEmpty
            ? (chipDenominations.isEmpty
                  ? _fallbackChipDenominations
                  : chipDenominations)
            : stackChipDenominations;
        final balanceHeight = detailBettingBalanceHeight(
          panelWidth: width,
          panelHeight: bounded ? constraints.maxHeight : 44.0,
          bounded: bounded,
        );
        final chipRowHeight = detailBettingChipRowHeight(
          panelWidth: width,
          panelHeight: bounded ? constraints.maxHeight : 58.0,
          bounded: bounded,
        );
        final actionButtonWidth = compact
            ? (width * 0.205).clamp(76.0, 92.0).toDouble()
            : (width * 0.19).clamp(96.0, 168.0).toDouble();
        const boardRadius = 16.0;
        final boardInset = detailBettingBoardInset(width);
        final boardOuterWidth = detailBettingBoardOuterWidth(width);
        final boardContentWidth = detailBettingBoardContentWidth(width);
        const panelBlue = Color(0xFF174767);
        final boardGapTop = detailBettingBoardGapTop(width);
        final boardGapBottom = detailBettingBoardGapBottom(width);
        final boardAvailableHeight = bounded
            ? math.max(
                0.0,
                constraints.maxHeight -
                    balanceHeight -
                    boardGapTop -
                    boardGapBottom -
                    chipRowHeight,
              )
            : double.infinity;
        final boardHeight = detailBettingBoardHeight(
          panelWidth: width,
          availableHeight: boardAvailableHeight,
        );
        // Keep settlement travel inside the aspect-capped board so chips still
        // pass dealt cards instead of flying into the unused slack below.
        final resultTravelDistance = bounded
            ? math.min(
                _websiteResultTravelDistance,
                math.max(boardHeight * 0.72, constraints.maxHeight * 0.28),
              )
            : _websiteResultTravelDistance;
        final boardSlack = bounded
            ? math.max(
                0.0,
                constraints.maxHeight -
                    balanceHeight -
                    boardGapTop -
                    boardHeight -
                    boardGapBottom -
                    chipRowHeight,
              )
            : 0.0;
        final boardSlackAbove = bounded
            ? detailBettingBoardSlackAbove(
                panelWidth: width,
                gapTop: boardGapTop,
                slack: boardSlack,
              )
            : 0.0;
        final boardSideInset =
            boardInset +
            math.max(0.0, (boardOuterWidth - boardContentWidth) / 2);
        final board = Padding(
          padding: EdgeInsets.symmetric(horizontal: boardSideInset),
          child: Container(
            key: const ValueKey('baccarat-betting-board'),
            width: boardContentWidth,
            decoration: BoxDecoration(
              color: const Color(0xFF16425E),
              borderRadius: BorderRadius.circular(boardRadius),
            ),
            foregroundDecoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF2C88C4), width: 2.0),
              borderRadius: BorderRadius.circular(boardRadius),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(boardRadius),
              clipBehavior: Clip.antiAlias,
              child: LayoutBuilder(
                builder: (context, boardConstraints) {
                  // Full board height so cards can dock to the 50% zone divider.
                  // No ClipRect — 3rd card must paint over the upper zone line
                  // into 闲对/庄对 without being cropped.
                  final cardOverlay = Positioned(
                    key: const ValueKey('baccarat-card-overlay'),
                    left: 0,
                    right: 0,
                    top: 0,
                    bottom: 0,
                    child: KeyedSubtree(
                      key: const ValueKey('baccarat-card-dealing-area'),
                      child: LiveCardOverlay(
                        snapshot: cards,
                        longhu: longhu,
                        revealAfter: cardRevealAfter,
                      ),
                    ),
                  );
                  return Stack(
                    key: const ValueKey('baccarat-board-stack'),
                    fit: StackFit.expand,
                    clipBehavior: Clip.none,
                    children: [
                      // Zones first so board lines stay under dealt cards. Coin
                      // stacks still show through the transparent card layer.
                      KeyedSubtree(
                        key: const ValueKey('baccarat-betting-zones'),
                        child: _BoardResultWinners(
                          winners: resultWinners,
                          child: CustomPaint(
                            painter: _BettingBoardGridPainter(longhu: longhu),
                            child: longhu
                                ? _longhuBoard(
                                    options,
                                    compact,
                                    stackDenominations,
                                    resultTravelDistance,
                                  )
                                : Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        flex: 29,
                                        child: Column(
                                          children: [
                                            Expanded(
                                              flex: 1,
                                              child: _BetZone(
                                                compact: compact,
                                                option:
                                                    optionsByKey['playerPair'],
                                                label:
                                                    optionsByKey['playerPair']
                                                        ?.name ??
                                                    '',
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
                                                chipDenominations:
                                                    stackDenominations,
                                                settlementAmount:
                                                    settlementAmounts['playerPair'],
                                                settlementMotion:
                                                    settlementMotion['playerPair'],
                                                settlementFinished:
                                                    settlementFinished.contains(
                                                      'playerPair',
                                                    ),
                                                settlementAnimationId:
                                                    settlementAnimationId,
                                                settlementTravelDistance:
                                                    resultTravelDistance,
                                                enabled: bettingOpen,
                                                submitting:
                                                    submittingResultId ==
                                                    optionsByKey['playerPair']
                                                        ?.id,
                                                onTap: () {
                                                  final option =
                                                      optionsByKey['playerPair'];
                                                  if (option != null) {
                                                    onPlaceBet(option);
                                                  }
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
                                                    onCancelZone(option);
                                                  }
                                                },
                                              ),
                                            ),
                                            Expanded(
                                              flex: 2,
                                              child: _BetZone(
                                                compact: compact,
                                                option: optionsByKey['player'],
                                                label:
                                                    optionsByKey['player']
                                                        ?.name ??
                                                    '',
                                                color: const Color(0xFF3B91C7),
                                                confirmed:
                                                    confirmedBets['player']
                                                        ?.amount ??
                                                    0,
                                                pending:
                                                    pendingBets[optionsByKey['player']
                                                        ?.id] ??
                                                    0,
                                                poolAmount: _poolAmount(
                                                  optionsByKey['player'],
                                                  poolTotals,
                                                ),
                                                chipDenominations:
                                                    stackDenominations,
                                                settlementAmount:
                                                    settlementAmounts['player'],
                                                settlementMotion:
                                                    settlementMotion['player'],
                                                settlementFinished:
                                                    settlementFinished.contains(
                                                      'player',
                                                    ),
                                                settlementAnimationId:
                                                    settlementAnimationId,
                                                settlementTravelDistance:
                                                    resultTravelDistance,
                                                enabled: bettingOpen,
                                                submitting:
                                                    submittingResultId ==
                                                    optionsByKey['player']?.id,
                                                onTap: () {
                                                  final option =
                                                      optionsByKey['player'];
                                                  if (option != null) {
                                                    onPlaceBet(option);
                                                  }
                                                },
                                                onConfirm: () {
                                                  final option =
                                                      optionsByKey['player'];
                                                  if (option != null) {
                                                    onConfirmZone(option);
                                                  }
                                                },
                                                onCancelStage: () {
                                                  final option =
                                                      optionsByKey['player'];
                                                  if (option != null) {
                                                    onCancelZone(option);
                                                  }
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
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
                                                    child: LayoutBuilder(
                                                      builder: (context, groupBounds) {
                                                        final bettingZoneTop =
                                                            groupBounds
                                                                .maxHeight *
                                                            0.32;
                                                        final contentColor =
                                                            bettingOpen
                                                            ? const Color(
                                                                0xFF57AFC8,
                                                              )
                                                            : const Color(
                                                                0xFF57AFC8,
                                                              ).withValues(
                                                                alpha: 0.55,
                                                              );
                                                        final title =
                                                            optionsByKey['lucky7Two']
                                                                ?.name ??
                                                            optionsByKey['lucky7Three']
                                                                ?.name ??
                                                            '';
                                                        final firstOption =
                                                            optionsByKey['lucky7Two'];
                                                        final secondOption =
                                                            optionsByKey['lucky7Three'];
                                                        final flashLucky7 =
                                                            resultZoneWins(
                                                              'lucky7Two',
                                                              resultWinners,
                                                            );
                                                        final titleSize = math.min(
                                                          compact ? 24.0 : 36.0,
                                                          math.min(
                                                            groupBounds
                                                                    .maxWidth *
                                                                0.32,
                                                            groupBounds
                                                                    .maxHeight *
                                                                0.28,
                                                          ),
                                                        );
                                                        final oddsSize = math.min(
                                                          compact ? 18.0 : 28.0,
                                                          math.min(
                                                            groupBounds
                                                                    .maxWidth *
                                                                0.18,
                                                            groupBounds
                                                                    .maxHeight *
                                                                0.22,
                                                          ),
                                                        );
                                                        return Stack(
                                                          key: const ValueKey(
                                                            'baccarat-lucky7-group',
                                                          ),
                                                          children: [
                                                            Positioned.fill(
                                                              top:
                                                                  bettingZoneTop,
                                                              child: Row(
                                                                children: [
                                                                  Expanded(
                                                                    child: _BetZone(
                                                                      compact:
                                                                          compact,
                                                                      option:
                                                                          optionsByKey['lucky7Two'],
                                                                      label: '',
                                                                      showOdds:
                                                                          false,
                                                                      color: const Color(
                                                                        0xFF57AFC8,
                                                                      ),
                                                                      confirmed:
                                                                          confirmedBets['lucky7Two']
                                                                              ?.amount ??
                                                                          0,
                                                                      pending:
                                                                          pendingBets[optionsByKey['lucky7Two']
                                                                              ?.id] ??
                                                                          0,
                                                                      poolAmount: _poolAmount(
                                                                        optionsByKey['lucky7Two'],
                                                                        poolTotals,
                                                                      ),
                                                                      chipDenominations:
                                                                          stackDenominations,
                                                                      settlementAmount:
                                                                          settlementAmounts['lucky7Two'],
                                                                      settlementMotion:
                                                                          settlementMotion['lucky7Two'],
                                                                      settlementFinished:
                                                                          settlementFinished
                                                                              .contains(
                                                                                'lucky7Two',
                                                                              ),
                                                                      settlementAnimationId:
                                                                          settlementAnimationId,
                                                                      settlementTravelDistance:
                                                                          resultTravelDistance,
                                                                      enabled:
                                                                          bettingOpen,
                                                                      submitting:
                                                                          submittingResultId ==
                                                                          optionsByKey['lucky7Two']
                                                                              ?.id,
                                                                      onTap: () {
                                                                        final option =
                                                                            optionsByKey['lucky7Two'];
                                                                        if (option !=
                                                                            null) {
                                                                          onPlaceBet(
                                                                            option,
                                                                          );
                                                                        }
                                                                      },
                                                                      onConfirm: () {
                                                                        final option =
                                                                            optionsByKey['lucky7Two'];
                                                                        if (option !=
                                                                            null) {
                                                                          onConfirmZone(
                                                                            option,
                                                                          );
                                                                        }
                                                                      },
                                                                      onCancelStage: () {
                                                                        final option =
                                                                            optionsByKey['lucky7Two'];
                                                                        if (option !=
                                                                            null) {
                                                                          onCancelZone(
                                                                            option,
                                                                          );
                                                                        }
                                                                      },
                                                                    ),
                                                                  ),
                                                                  Expanded(
                                                                    child: _BetZone(
                                                                      compact:
                                                                          compact,
                                                                      option:
                                                                          optionsByKey['lucky7Three'],
                                                                      label: '',
                                                                      showOdds:
                                                                          false,
                                                                      color: const Color(
                                                                        0xFF57AFC8,
                                                                      ),
                                                                      confirmed:
                                                                          confirmedBets['lucky7Three']
                                                                              ?.amount ??
                                                                          0,
                                                                      pending:
                                                                          pendingBets[optionsByKey['lucky7Three']
                                                                              ?.id] ??
                                                                          0,
                                                                      poolAmount: _poolAmount(
                                                                        optionsByKey['lucky7Three'],
                                                                        poolTotals,
                                                                      ),
                                                                      chipDenominations:
                                                                          stackDenominations,
                                                                      settlementAmount:
                                                                          settlementAmounts['lucky7Three'],
                                                                      settlementMotion:
                                                                          settlementMotion['lucky7Three'],
                                                                      settlementFinished:
                                                                          settlementFinished
                                                                              .contains(
                                                                                'lucky7Three',
                                                                              ),
                                                                      settlementAnimationId:
                                                                          settlementAnimationId,
                                                                      settlementTravelDistance:
                                                                          resultTravelDistance,
                                                                      enabled:
                                                                          bettingOpen,
                                                                      submitting:
                                                                          submittingResultId ==
                                                                          optionsByKey['lucky7Three']
                                                                              ?.id,
                                                                      onTap: () {
                                                                        final option =
                                                                            optionsByKey['lucky7Three'];
                                                                        if (option !=
                                                                            null) {
                                                                          onPlaceBet(
                                                                            option,
                                                                          );
                                                                        }
                                                                      },
                                                                      onConfirm: () {
                                                                        final option =
                                                                            optionsByKey['lucky7Three'];
                                                                        if (option !=
                                                                            null) {
                                                                          onConfirmZone(
                                                                            option,
                                                                          );
                                                                        }
                                                                      },
                                                                      onCancelStage: () {
                                                                        final option =
                                                                            optionsByKey['lucky7Three'];
                                                                        if (option !=
                                                                            null) {
                                                                          onCancelZone(
                                                                            option,
                                                                          );
                                                                        }
                                                                      },
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                            ),
                                                            Center(
                                                              child: FittedBox(
                                                                fit: BoxFit
                                                                    .scaleDown,
                                                                child: Column(
                                                                  mainAxisSize:
                                                                      MainAxisSize
                                                                          .min,
                                                                  children: [
                                                                    _BrightResultLabel(
                                                                      text:
                                                                          title,
                                                                      color:
                                                                          contentColor,
                                                                      size:
                                                                          titleSize,
                                                                      flash:
                                                                          flashLucky7,
                                                                    ),
                                                                    SizedBox(
                                                                      height:
                                                                          compact
                                                                          ? 2
                                                                          : 4,
                                                                    ),
                                                                    Row(
                                                                      mainAxisSize:
                                                                          MainAxisSize
                                                                              .min,
                                                                      children: [
                                                                        if (firstOption !=
                                                                            null)
                                                                          GestureDetector(
                                                                            key: const ValueKey(
                                                                              'lucky7-two-odds',
                                                                            ),
                                                                            behavior:
                                                                                HitTestBehavior.opaque,
                                                                            onTap:
                                                                                bettingOpen
                                                                                ? () => onPlaceBet(firstOption)
                                                                                : null,
                                                                            child: Text(
                                                                              '1:${_formatOdds(firstOption.ratio)}',
                                                                              style: TextStyle(
                                                                                color: contentColor,
                                                                                fontSize: oddsSize,
                                                                                fontWeight: FontWeight.w700,
                                                                                height: 1,
                                                                              ),
                                                                            ),
                                                                          ),
                                                                        if (firstOption !=
                                                                                null &&
                                                                            secondOption !=
                                                                                null)
                                                                          SizedBox(
                                                                            width:
                                                                                compact
                                                                                ? 4
                                                                                : 6,
                                                                          ),
                                                                        if (secondOption !=
                                                                            null)
                                                                          GestureDetector(
                                                                            key: const ValueKey(
                                                                              'lucky7-three-odds',
                                                                            ),
                                                                            behavior:
                                                                                HitTestBehavior.opaque,
                                                                            onTap:
                                                                                bettingOpen
                                                                                ? () => onPlaceBet(secondOption)
                                                                                : null,
                                                                            child: Text(
                                                                              '1:${_formatOdds(secondOption.ratio)}',
                                                                              style: TextStyle(
                                                                                color: contentColor,
                                                                                fontSize: oddsSize,
                                                                                fontWeight: FontWeight.w700,
                                                                                height: 1,
                                                                              ),
                                                                            ),
                                                                          ),
                                                                      ],
                                                                    ),
                                                                  ],
                                                                ),
                                                              ),
                                                            ),
                                                          ],
                                                        );
                                                      },
                                                    ),
                                                  ),
                                                  Expanded(
                                                    child: LayoutBuilder(
                                                      builder: (context, groupBounds) {
                                                        final bettingZoneTop =
                                                            groupBounds
                                                                .maxHeight *
                                                            0.32;
                                                        final contentColor =
                                                            bettingOpen
                                                            ? const Color(
                                                                0xFFF2172D,
                                                              )
                                                            : const Color(
                                                                0xFFF2172D,
                                                              ).withValues(
                                                                alpha: 0.55,
                                                              );
                                                        final title =
                                                            optionsByKey['lucky6Two']
                                                                ?.name ??
                                                            optionsByKey['lucky6Three']
                                                                ?.name ??
                                                            '';
                                                        final firstOption =
                                                            optionsByKey['lucky6Two'];
                                                        final secondOption =
                                                            optionsByKey['lucky6Three'];
                                                        final flashLucky6 =
                                                            resultZoneWins(
                                                              'lucky6Two',
                                                              resultWinners,
                                                            );
                                                        final titleSize = math.min(
                                                          compact ? 24.0 : 36.0,
                                                          math.min(
                                                            groupBounds
                                                                    .maxWidth *
                                                                0.32,
                                                            groupBounds
                                                                    .maxHeight *
                                                                0.28,
                                                          ),
                                                        );
                                                        final oddsSize = math.min(
                                                          compact ? 18.0 : 28.0,
                                                          math.min(
                                                            groupBounds
                                                                    .maxWidth *
                                                                0.18,
                                                            groupBounds
                                                                    .maxHeight *
                                                                0.22,
                                                          ),
                                                        );
                                                        return Stack(
                                                          key: const ValueKey(
                                                            'baccarat-lucky6-group',
                                                          ),
                                                          children: [
                                                            Positioned.fill(
                                                              top:
                                                                  bettingZoneTop,
                                                              child: Row(
                                                                children: [
                                                                  Expanded(
                                                                    child: _BetZone(
                                                                      compact:
                                                                          compact,
                                                                      option:
                                                                          optionsByKey['lucky6Two'],
                                                                      label: '',
                                                                      showOdds:
                                                                          false,
                                                                      color: const Color(
                                                                        0xFFF2172D,
                                                                      ),
                                                                      confirmed:
                                                                          confirmedBets['lucky6Two']
                                                                              ?.amount ??
                                                                          0,
                                                                      pending:
                                                                          pendingBets[optionsByKey['lucky6Two']
                                                                              ?.id] ??
                                                                          0,
                                                                      poolAmount: _poolAmount(
                                                                        optionsByKey['lucky6Two'],
                                                                        poolTotals,
                                                                      ),
                                                                      chipDenominations:
                                                                          stackDenominations,
                                                                      settlementAmount:
                                                                          settlementAmounts['lucky6Two'],
                                                                      settlementMotion:
                                                                          settlementMotion['lucky6Two'],
                                                                      settlementFinished:
                                                                          settlementFinished
                                                                              .contains(
                                                                                'lucky6Two',
                                                                              ),
                                                                      settlementAnimationId:
                                                                          settlementAnimationId,
                                                                      settlementTravelDistance:
                                                                          resultTravelDistance,
                                                                      enabled:
                                                                          bettingOpen,
                                                                      submitting:
                                                                          submittingResultId ==
                                                                          optionsByKey['lucky6Two']
                                                                              ?.id,
                                                                      onTap: () {
                                                                        final option =
                                                                            optionsByKey['lucky6Two'];
                                                                        if (option !=
                                                                            null) {
                                                                          onPlaceBet(
                                                                            option,
                                                                          );
                                                                        }
                                                                      },
                                                                      onConfirm: () {
                                                                        final option =
                                                                            optionsByKey['lucky6Two'];
                                                                        if (option !=
                                                                            null) {
                                                                          onConfirmZone(
                                                                            option,
                                                                          );
                                                                        }
                                                                      },
                                                                      onCancelStage: () {
                                                                        final option =
                                                                            optionsByKey['lucky6Two'];
                                                                        if (option !=
                                                                            null) {
                                                                          onCancelZone(
                                                                            option,
                                                                          );
                                                                        }
                                                                      },
                                                                    ),
                                                                  ),
                                                                  Expanded(
                                                                    child: _BetZone(
                                                                      compact:
                                                                          compact,
                                                                      option:
                                                                          optionsByKey['lucky6Three'],
                                                                      label: '',
                                                                      showOdds:
                                                                          false,
                                                                      color: const Color(
                                                                        0xFFF2172D,
                                                                      ),
                                                                      confirmed:
                                                                          confirmedBets['lucky6Three']
                                                                              ?.amount ??
                                                                          0,
                                                                      pending:
                                                                          pendingBets[optionsByKey['lucky6Three']
                                                                              ?.id] ??
                                                                          0,
                                                                      poolAmount: _poolAmount(
                                                                        optionsByKey['lucky6Three'],
                                                                        poolTotals,
                                                                      ),
                                                                      chipDenominations:
                                                                          stackDenominations,
                                                                      settlementAmount:
                                                                          settlementAmounts['lucky6Three'],
                                                                      settlementMotion:
                                                                          settlementMotion['lucky6Three'],
                                                                      settlementFinished:
                                                                          settlementFinished
                                                                              .contains(
                                                                                'lucky6Three',
                                                                              ),
                                                                      settlementAnimationId:
                                                                          settlementAnimationId,
                                                                      settlementTravelDistance:
                                                                          resultTravelDistance,
                                                                      enabled:
                                                                          bettingOpen,
                                                                      submitting:
                                                                          submittingResultId ==
                                                                          optionsByKey['lucky6Three']
                                                                              ?.id,
                                                                      onTap: () {
                                                                        final option =
                                                                            optionsByKey['lucky6Three'];
                                                                        if (option !=
                                                                            null) {
                                                                          onPlaceBet(
                                                                            option,
                                                                          );
                                                                        }
                                                                      },
                                                                      onConfirm: () {
                                                                        final option =
                                                                            optionsByKey['lucky6Three'];
                                                                        if (option !=
                                                                            null) {
                                                                          onConfirmZone(
                                                                            option,
                                                                          );
                                                                        }
                                                                      },
                                                                      onCancelStage: () {
                                                                        final option =
                                                                            optionsByKey['lucky6Three'];
                                                                        if (option !=
                                                                            null) {
                                                                          onCancelZone(
                                                                            option,
                                                                          );
                                                                        }
                                                                      },
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                            ),
                                                            Center(
                                                              child: FittedBox(
                                                                fit: BoxFit
                                                                    .scaleDown,
                                                                child: Column(
                                                                  mainAxisSize:
                                                                      MainAxisSize
                                                                          .min,
                                                                  children: [
                                                                    _BrightResultLabel(
                                                                      text:
                                                                          title,
                                                                      color:
                                                                          contentColor,
                                                                      size:
                                                                          titleSize,
                                                                      flash:
                                                                          flashLucky6,
                                                                    ),
                                                                    SizedBox(
                                                                      height:
                                                                          compact
                                                                          ? 2
                                                                          : 4,
                                                                    ),
                                                                    Row(
                                                                      mainAxisSize:
                                                                          MainAxisSize
                                                                              .min,
                                                                      children: [
                                                                        if (firstOption !=
                                                                            null)
                                                                          GestureDetector(
                                                                            key: const ValueKey(
                                                                              'lucky6-two-odds',
                                                                            ),
                                                                            behavior:
                                                                                HitTestBehavior.opaque,
                                                                            onTap:
                                                                                bettingOpen
                                                                                ? () => onPlaceBet(firstOption)
                                                                                : null,
                                                                            child: Text(
                                                                              '1:${_formatOdds(firstOption.ratio)}',
                                                                              style: TextStyle(
                                                                                color: contentColor,
                                                                                fontSize: oddsSize,
                                                                                fontWeight: FontWeight.w700,
                                                                                height: 1,
                                                                              ),
                                                                            ),
                                                                          ),
                                                                        if (firstOption !=
                                                                                null &&
                                                                            secondOption !=
                                                                                null)
                                                                          SizedBox(
                                                                            width:
                                                                                compact
                                                                                ? 4
                                                                                : 6,
                                                                          ),
                                                                        if (secondOption !=
                                                                            null)
                                                                          GestureDetector(
                                                                            key: const ValueKey(
                                                                              'lucky6-three-odds',
                                                                            ),
                                                                            behavior:
                                                                                HitTestBehavior.opaque,
                                                                            onTap:
                                                                                bettingOpen
                                                                                ? () => onPlaceBet(secondOption)
                                                                                : null,
                                                                            child: Text(
                                                                              '1:${_formatOdds(secondOption.ratio)}',
                                                                              style: TextStyle(
                                                                                color: contentColor,
                                                                                fontSize: oddsSize,
                                                                                fontWeight: FontWeight.w700,
                                                                                height: 1,
                                                                              ),
                                                                            ),
                                                                          ),
                                                                      ],
                                                                    ),
                                                                  ],
                                                                ),
                                                              ),
                                                            ),
                                                          ],
                                                        );
                                                      },
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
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
                                                          optionsByKey['big'],
                                                      label:
                                                          optionsByKey['big']
                                                              ?.name ??
                                                          '',
                                                      color: const Color(
                                                        0xFF57AFC8,
                                                      ),
                                                      oddsBeside: true,
                                                      confirmed:
                                                          confirmedBets['big']
                                                              ?.amount ??
                                                          0,
                                                      pending:
                                                          pendingBets[optionsByKey['big']
                                                              ?.id] ??
                                                          0,
                                                      poolAmount: _poolAmount(
                                                        optionsByKey['big'],
                                                        poolTotals,
                                                      ),
                                                      chipDenominations:
                                                          stackDenominations,
                                                      settlementAmount:
                                                          settlementAmounts['big'],
                                                      settlementMotion:
                                                          settlementMotion['big'],
                                                      settlementFinished:
                                                          settlementFinished
                                                              .contains('big'),
                                                      settlementAnimationId:
                                                          settlementAnimationId,
                                                      settlementTravelDistance:
                                                          resultTravelDistance,
                                                      enabled: bettingOpen,
                                                      submitting:
                                                          submittingResultId ==
                                                          optionsByKey['big']
                                                              ?.id,
                                                      onTap: () {
                                                        final option =
                                                            optionsByKey['big'];
                                                        if (option != null) {
                                                          onPlaceBet(option);
                                                        }
                                                      },
                                                      onConfirm: () {
                                                        final option =
                                                            optionsByKey['big'];
                                                        if (option != null) {
                                                          onConfirmZone(option);
                                                        }
                                                      },
                                                      onCancelStage: () {
                                                        final option =
                                                            optionsByKey['big'];
                                                        if (option != null) {
                                                          onCancelZone(option);
                                                        }
                                                      },
                                                    ),
                                                  ),
                                                  Expanded(
                                                    child: _BetZone(
                                                      compact: compact,
                                                      option:
                                                          optionsByKey['small'],
                                                      label:
                                                          optionsByKey['small']
                                                              ?.name ??
                                                          '',
                                                      color: const Color(
                                                        0xFFF2172D,
                                                      ),
                                                      oddsBeside: true,
                                                      confirmed:
                                                          confirmedBets['small']
                                                              ?.amount ??
                                                          0,
                                                      pending:
                                                          pendingBets[optionsByKey['small']
                                                              ?.id] ??
                                                          0,
                                                      poolAmount: _poolAmount(
                                                        optionsByKey['small'],
                                                        poolTotals,
                                                      ),
                                                      chipDenominations:
                                                          stackDenominations,
                                                      settlementAmount:
                                                          settlementAmounts['small'],
                                                      settlementMotion:
                                                          settlementMotion['small'],
                                                      settlementFinished:
                                                          settlementFinished
                                                              .contains(
                                                                'small',
                                                              ),
                                                      settlementAnimationId:
                                                          settlementAnimationId,
                                                      settlementTravelDistance:
                                                          resultTravelDistance,
                                                      enabled: bettingOpen,
                                                      submitting:
                                                          submittingResultId ==
                                                          optionsByKey['small']
                                                              ?.id,
                                                      onTap: () {
                                                        final option =
                                                            optionsByKey['small'];
                                                        if (option != null) {
                                                          onPlaceBet(option);
                                                        }
                                                      },
                                                      onConfirm: () {
                                                        final option =
                                                            optionsByKey['small'];
                                                        if (option != null) {
                                                          onConfirmZone(option);
                                                        }
                                                      },
                                                      onCancelStage: () {
                                                        final option =
                                                            optionsByKey['small'];
                                                        if (option != null) {
                                                          onCancelZone(option);
                                                        }
                                                      },
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Expanded(
                                              flex: 1,
                                              child: _BetZone(
                                                compact: compact,
                                                option: optionsByKey['tie'],
                                                label:
                                                    optionsByKey['tie']?.name ??
                                                    '',
                                                color: const Color(0xFF32B760),
                                                oddsBeside: true,
                                                confirmed:
                                                    confirmedBets['tie']
                                                        ?.amount ??
                                                    0,
                                                pending:
                                                    pendingBets[optionsByKey['tie']
                                                        ?.id] ??
                                                    0,
                                                poolAmount: _poolAmount(
                                                  optionsByKey['tie'],
                                                  poolTotals,
                                                ),
                                                chipDenominations:
                                                    stackDenominations,
                                                settlementAmount:
                                                    settlementAmounts['tie'],
                                                settlementMotion:
                                                    settlementMotion['tie'],
                                                settlementFinished:
                                                    settlementFinished.contains(
                                                      'tie',
                                                    ),
                                                settlementAnimationId:
                                                    settlementAnimationId,
                                                settlementTravelDistance:
                                                    resultTravelDistance,
                                                enabled: bettingOpen,
                                                submitting:
                                                    submittingResultId ==
                                                    optionsByKey['tie']?.id,
                                                onTap: () {
                                                  final option =
                                                      optionsByKey['tie'];
                                                  if (option != null) {
                                                    onPlaceBet(option);
                                                  }
                                                },
                                                onConfirm: () {
                                                  final option =
                                                      optionsByKey['tie'];
                                                  if (option != null) {
                                                    onConfirmZone(option);
                                                  }
                                                },
                                                onCancelStage: () {
                                                  final option =
                                                      optionsByKey['tie'];
                                                  if (option != null) {
                                                    onCancelZone(option);
                                                  }
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Expanded(
                                        flex: 29,
                                        child: Column(
                                          children: [
                                            Expanded(
                                              flex: 1,
                                              child: _BetZone(
                                                compact: compact,
                                                option:
                                                    optionsByKey['bankerPair'],
                                                label:
                                                    optionsByKey['bankerPair']
                                                        ?.name ??
                                                    '',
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
                                                chipDenominations:
                                                    stackDenominations,
                                                settlementAmount:
                                                    settlementAmounts['bankerPair'],
                                                settlementMotion:
                                                    settlementMotion['bankerPair'],
                                                settlementFinished:
                                                    settlementFinished.contains(
                                                      'bankerPair',
                                                    ),
                                                settlementAnimationId:
                                                    settlementAnimationId,
                                                settlementTravelDistance:
                                                    resultTravelDistance,
                                                enabled: bettingOpen,
                                                submitting:
                                                    submittingResultId ==
                                                    optionsByKey['bankerPair']
                                                        ?.id,
                                                onTap: () {
                                                  final option =
                                                      optionsByKey['bankerPair'];
                                                  if (option != null) {
                                                    onPlaceBet(option);
                                                  }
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
                                                    onCancelZone(option);
                                                  }
                                                },
                                              ),
                                            ),
                                            Expanded(
                                              flex: 2,
                                              child: _BetZone(
                                                compact: compact,
                                                option: optionsByKey['banker'],
                                                label:
                                                    optionsByKey['banker']
                                                        ?.name ??
                                                    '',
                                                color: const Color(0xFFF2172D),
                                                confirmed:
                                                    confirmedBets['banker']
                                                        ?.amount ??
                                                    0,
                                                pending:
                                                    pendingBets[optionsByKey['banker']
                                                        ?.id] ??
                                                    0,
                                                poolAmount: _poolAmount(
                                                  optionsByKey['banker'],
                                                  poolTotals,
                                                ),
                                                chipDenominations:
                                                    stackDenominations,
                                                settlementAmount:
                                                    settlementAmounts['banker'],
                                                settlementMotion:
                                                    settlementMotion['banker'],
                                                settlementFinished:
                                                    settlementFinished.contains(
                                                      'banker',
                                                    ),
                                                settlementAnimationId:
                                                    settlementAnimationId,
                                                settlementTravelDistance:
                                                    resultTravelDistance,
                                                enabled: bettingOpen,
                                                submitting:
                                                    submittingResultId ==
                                                    optionsByKey['banker']?.id,
                                                onTap: () {
                                                  final option =
                                                      optionsByKey['banker'];
                                                  if (option != null) {
                                                    onPlaceBet(option);
                                                  }
                                                },
                                                onConfirm: () {
                                                  final option =
                                                      optionsByKey['banker'];
                                                  if (option != null) {
                                                    onConfirmZone(option);
                                                  }
                                                },
                                                onCancelStage: () {
                                                  final option =
                                                      optionsByKey['banker'];
                                                  if (option != null) {
                                                    onCancelZone(option);
                                                  }
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                      cardOverlay,
                      if (boardBanner != null)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: boardBanner!,
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
        // Result pill sits on the chip row (not over dealt cards / board).
        final chips = SizedBox(
          key: const ValueKey('baccarat-chip-row'),
          height: chipRowHeight,
          child: Stack(
            alignment: Alignment.center,
            children: [
              ColoredBox(
                color: panelBlue,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    compact ? 2 : 4,
                    compact ? 1 : 2,
                    compact ? 2 : 4,
                    compact ? 1 : 2,
                  ),
                  child: _chipRow(
                    allowCancelConfirmed: allowCancelConfirmed,
                    compact: compact,
                  ),
                ),
              ),
              if (resultOverlay != null)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Center(
                      child: ConstrainedBox(
                        key: const ValueKey('baccarat-result-overlay-slot'),
                        constraints: BoxConstraints(
                          maxWidth: width * 0.56,
                          maxHeight: chipRowHeight - 2,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: resultOverlay!,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
        return ColoredBox(
          color: panelBlue,
          child: Column(
            mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Container(
                key: const ValueKey('baccarat-balance-row'),
                height: balanceHeight,
                padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 8),
                color: const Color(0xFF182536),
                child: Row(
                  children: [
                    Expanded(
                      flex: compact ? 1 : 4,
                      child: _AmountMetric(
                        label: '总分',
                        value: _formatAmount(balance),
                        compact: compact,
                      ),
                    ),
                    Expanded(
                      flex: compact ? 1 : 3,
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
                    SizedBox(width: compact ? 4 : 8),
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
              if (bounded && boardGapTop > 0) SizedBox(height: boardGapTop),
              // Keep the board aspect; leftover height stays outside the zones.
              if (boardSlack > 0 && compact)
                SizedBox(
                  key: const ValueKey('baccarat-betting-board-slack'),
                  height: boardSlackAbove,
                ),
              if (boardSlackAbove > 0 && !compact)
                SizedBox(
                  key: const ValueKey('baccarat-betting-board-top-slack'),
                  height: boardSlackAbove,
                ),
              SizedBox(
                key: const ValueKey('baccarat-betting-board-slot'),
                height: boardHeight,
                child: board,
              ),
              if (boardSlack > 0 && compact)
                SizedBox(height: boardSlack - boardSlackAbove),
              if (bounded && boardGapBottom > 0)
                SizedBox(height: boardGapBottom),
              chips,
              if (boardSlack > 0 && !compact)
                SizedBox(
                  key: const ValueKey('baccarat-betting-board-bottom-slack'),
                  height: boardSlack - boardSlackAbove,
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _chipRow({required bool allowCancelConfirmed, required bool compact}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Reference: large chips + near-square Cancel/续投 filling the strip.
        final actionWidth = compact
            ? (constraints.maxWidth * 0.128).clamp(48.0, 54.0).toDouble()
            : (constraints.maxWidth * 0.130).clamp(52.0, 118.0).toDouble();
        final rowHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 66.0;
        final actionHeight = math.min(
          rowHeight * (compact ? 0.90 : 0.92),
          (constraints.maxWidth * (compact ? 0.130 : 0.095)).clamp(
            44.0,
            compact ? 58.0 : 80.0,
          ),
        );
        final chipActionGap = constraints.maxWidth * (compact ? 0.010 : 0.016);
        final actionGap = constraints.maxWidth * (compact ? 0.010 : 0.018);
        final trailingInset = constraints.maxWidth * (compact ? 0.008 : 0.03);
        final chipWidth = math.max(
          0.0,
          constraints.maxWidth -
              actionWidth * 2 -
              chipActionGap -
              actionGap -
              trailingInset,
        );
        // Exactly four complete chips in the viewport (compact and wide).
        // Extra denominations remain reachable by horizontal scroll.
        final itemExtent = chipWidth / 4;
        final chipSide = math.min(
          rowHeight * (compact ? 0.92 : 0.88) / _selectedChipFootprintFactor,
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
                borderWidth: compact ? 1.2 : 1.4,
                fontSize: compact ? 15 : 18,
                enabled: !canceling && allowCancelConfirmed,
                dimWhenDisabled: false,
                loading: canceling,
                onPressed: onCancel,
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
                borderWidth: compact ? 1.6 : 1.8,
                textColor: Colors.white,
                fontSize: compact ? 15 : 18,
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
    List<BaccaratResultOption> options,
    bool compact,
    List<int> stackDenominations,
    double resultTravelDistance,
  ) {
    Color toneColor(LonghuZoneTone tone) {
      switch (tone) {
        case LonghuZoneTone.dragon:
          return const Color(0xFFF2172D);
        case LonghuZoneTone.tiger:
          return const Color(0xFF3B91C7);
        case LonghuZoneTone.tie:
          return const Color(0xFF32B760);
      }
    }

    Widget topCell(LonghuSpotSpec spec) {
      final option = resolveLonghuOption(options, spec);
      final key = option?.key ?? spec.id;
      final restricted = isLonghuBetRestricted(roundNo, key);
      final cellEnabled = bettingOpen && !restricted && option != null;
      final label = option?.name.isNotEmpty == true ? option!.name : spec.label;
      return _LonghuSideCell(
        key: ValueKey('bet-zone-$key'),
        compact: compact,
        option: option,
        label: label,
        color: toneColor(spec.tone),
        confirmed: option != null
            ? (confirmedBets[option.key]?.amount ?? 0)
            : 0,
        pending: option != null ? (pendingBets[option.id] ?? 0) : 0,
        chipDenominations: stackDenominations,
        settlementAmount: option != null ? settlementAmounts[option.key] : null,
        settlementMotion: option != null ? settlementMotion[option.key] : null,
        settlementFinished:
            option != null && settlementFinished.contains(option.key),
        settlementAnimationId: settlementAnimationId,
        settlementTravelDistance: resultTravelDistance,
        enabled: cellEnabled,
        dimmed: !bettingOpen || restricted,
        submitting: option != null && submittingResultId == option.id,
        onTap: () {
          if (option != null) onPlaceBet(option);
        },
        onConfirm: () {
          if (option != null) onConfirmZone(option);
        },
        onCancelStage: () {
          if (option != null) onCancelZone(option);
        },
      );
    }

    Widget mainZone(LonghuSpotSpec spec) {
      final option = resolveLonghuOption(options, spec);
      return _BetZone(
        compact: compact,
        option: option,
        label: option?.name.isNotEmpty == true ? option!.name : spec.label,
        color: toneColor(spec.tone),
        outlineColor: Colors.white,
        longhuMain: true,
        labelScaleX: spec.tone == LonghuZoneTone.tiger ? 0.72 : 0.78,
        outlineWidthFactor: spec.tone == LonghuZoneTone.tiger ? 0.17 : 0.22,
        confirmed: option != null
            ? (confirmedBets[option.key]?.amount ?? 0)
            : 0,
        pending: option != null ? (pendingBets[option.id] ?? 0) : 0,
        poolAmount: _poolAmount(option, poolTotals),
        chipDenominations: stackDenominations,
        settlementAmount: option != null ? settlementAmounts[option.key] : null,
        settlementMotion: option != null ? settlementMotion[option.key] : null,
        settlementFinished:
            option != null && settlementFinished.contains(option.key),
        settlementAnimationId: settlementAnimationId,
        settlementTravelDistance: resultTravelDistance,
        enabled: bettingOpen && option != null,
        submitting: option != null && submittingResultId == option.id,
        onTap: () {
          if (option != null) onPlaceBet(option);
        },
        onConfirm: () {
          if (option != null) onConfirmZone(option);
        },
        onCancelStage: () {
          if (option != null) onCancelZone(option);
        },
      );
    }

    return LayoutBuilder(
      builder: (context, boardConstraints) {
        const outerBorderWidth = 2.0;
        final boardWidth = boardConstraints.maxWidth;
        final boardHeight = boardConstraints.maxHeight;
        final topSectionHeight = boardHeight * 0.50;
        final bottomSectionHeight = boardHeight - topSectionHeight;

        final topCellWidth = boardWidth * 0.104;
        final topCellHeight = boardHeight * 0.35;
        final topCellLeftInset = boardWidth * 0.014;
        final topCellTopInset = boardHeight * 0.077;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: topSectionHeight,
              child: Padding(
                padding: EdgeInsets.only(
                  left: topCellLeftInset,
                  right: topCellLeftInset,
                  top: topCellTopInset,
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final spec in longhuTopRowSpecs)
                        SizedBox(
                          width: topCellWidth,
                          height: topCellHeight,
                          child: topCell(spec),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(
              height: bottomSectionHeight,
              child: Padding(
                padding: const EdgeInsets.only(
                  left: outerBorderWidth,
                  right: outerBorderWidth,
                  bottom: outerBorderWidth,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final spec in longhuBottomRowSpecs)
                      Expanded(child: mainZone(spec)),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ChipStrip extends StatefulWidget {
  const _ChipStrip({
    super.key,
    required this.denominations,
    required this.itemExtent,
    required this.chipSide,
    required this.selectedChip,
    required this.onSelectChip,
  });

  final List<int> denominations;
  final double itemExtent;
  final double chipSide;
  final int? selectedChip;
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
              child: _ChipButton(
                value: chip,
                size: widget.chipSide,
                selected: chip == widget.selectedChip,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BettingBoardGridPainter extends CustomPainter {
  const _BettingBoardGridPainter({required this.longhu});

  final bool longhu;

  @override
  void paint(Canvas canvas, Size size) {
    final shadowPaint = Paint()
      ..color = const Color(0xFF05273F)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.butt
      ..isAntiAlias = false
      ..style = PaintingStyle.stroke;

    final highlightPaint = Paint()
      ..color = const Color(0xFF306488)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.butt
      ..isAntiAlias = false
      ..style = PaintingStyle.stroke;

    void drawVerticalGroove(double x, double top, double bottom) {
      canvas.drawLine(
        Offset(x - 0.5, top),
        Offset(x - 0.5, bottom),
        highlightPaint,
      );
      canvas.drawLine(
        Offset(x + 0.5, top),
        Offset(x + 0.5, bottom),
        shadowPaint,
      );
    }

    void drawHorizontalGroove(double y, double left, double right) {
      canvas.drawLine(
        Offset(left, y - 0.5),
        Offset(right, y - 0.5),
        shadowPaint,
      );
      canvas.drawLine(
        Offset(left, y + 0.5),
        Offset(right, y + 0.5),
        highlightPaint,
      );
    }

    if (longhu) {
      const outerBorderWidth = 2.0;
      final topHeight = size.height * 0.50;
      final innerWidth = size.width - outerBorderWidth * 2;
      drawHorizontalGroove(topHeight, 0, size.width);
      drawVerticalGroove(
        outerBorderWidth + innerWidth / 3,
        topHeight + 1.0,
        size.height - outerBorderWidth,
      );
      drawVerticalGroove(
        outerBorderWidth + innerWidth * 2 / 3,
        topHeight + 1.0,
        size.height - outerBorderWidth,
      );
      return;
    }

    final left = size.width * 0.29;
    final center = size.width * 0.5;
    final right = size.width * 0.71;
    final topLevel = size.height / 3;
    final middleLevel = size.height * 2 / 3;

    // Draw horizontal grooves first so vertical seams stay continuous and
    // horizontal dividers butt cleanly against them with no rounded corners.
    drawHorizontalGroove(topLevel, 0, size.width);
    drawHorizontalGroove(middleLevel, left + 1.0, right - 1.0);

    drawVerticalGroove(left, 0, size.height);
    drawVerticalGroove(right, 0, size.height);
    drawVerticalGroove(center, 0, middleLevel - 1.0);
  }

  @override
  bool shouldRepaint(_BettingBoardGridPainter oldDelegate) =>
      oldDelegate.longhu != longhu;
}

class _BetZone extends StatelessWidget {
  const _BetZone({
    required this.compact,
    required this.option,
    required this.label,
    required this.color,
    this.outlineColor,
    this.longhuMain = false,
    this.labelScaleX = 1.0,
    this.outlineWidthFactor = 0.22,
    this.oddsBeside = false,
    this.showOdds = true,
    required this.confirmed,
    required this.pending,
    required this.poolAmount,
    required this.chipDenominations,
    required this.settlementAmount,
    required this.settlementMotion,
    required this.settlementFinished,
    required this.settlementAnimationId,
    required this.settlementTravelDistance,
    required this.enabled,
    required this.submitting,
    required this.onTap,
    required this.onConfirm,
    required this.onCancelStage,
  });

  final bool compact;
  final BaccaratResultOption? option;
  final String label;
  final Color color;
  final Color? outlineColor;
  final bool longhuMain;
  final double labelScaleX;
  final double outlineWidthFactor;
  final bool oddsBeside;
  final bool showOdds;
  final num confirmed;
  final num pending;
  final num? poolAmount;
  final List<int> chipDenominations;
  final num? settlementAmount;
  final bool? settlementMotion;
  final bool settlementFinished;
  final int settlementAnimationId;
  final double settlementTravelDistance;
  final bool enabled;
  final bool submitting;
  final VoidCallback onTap;
  final VoidCallback onConfirm;
  final VoidCallback onCancelStage;

  @override
  Widget build(BuildContext context) {
    final ink = (enabled || longhuMain) ? color : color.withValues(alpha: 0.55);
    final odds = option == null || !showOdds
        ? null
        : '1:${_formatOdds(option!.ratio)}';
    final stake = settlementAmount ?? confirmed + pending;
    final staged = pending > 0;
    final reserveStageSpace =
        staged || settlementMotion != null || settlementFinished;
    final side = !oddsBeside && label.length == 1;
    final flashWin =
        option != null &&
        resultZoneWins(option!.key, _BoardResultWinners.of(context));
    return LayoutBuilder(
      builder: (context, constraints) {
        final zoneWidth = constraints.maxWidth;
        final zoneHeight = constraints.maxHeight;
        final labelSize = longhuMain
            ? math.min(zoneHeight * 0.39, zoneWidth * 0.44)
            : math.min(
                compact ? (side ? 62.0 : 28.0) : (side ? 120.0 : 48.0),
                math.min(
                  zoneHeight * (side ? 0.38 : 0.29) * 0.99,
                  zoneWidth * (side ? 0.56 : 0.29),
                ),
              );
        final oddsSize = longhuMain
            ? math.min(zoneHeight * 0.135, zoneWidth * 0.20)
            : math.min(
                compact ? (side ? 24.0 : 21.0) : (side ? 42.0 : 34.0),
                math.min(
                  zoneHeight *
                      (label.isEmpty ? 0.22 : (side ? 0.15 : 0.19)) *
                      0.99,
                  zoneWidth * (label.isEmpty ? 0.22 : (side ? 0.20 : 0.19)),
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
                  padding: longhuMain
                      ? EdgeInsets.fromLTRB(
                          zoneWidth * 0.04,
                          zoneHeight * 0.11,
                          zoneWidth * 0.04,
                          staged ? (compact ? 48 : 52) : zoneHeight * 0.115,
                        )
                      : EdgeInsets.fromLTRB(
                          compact ? 4 : 6,
                          compact ? 2 : 4,
                          compact ? 4 : 6,
                          staged ? (compact ? 48 : 52) : (compact ? 2 : 4),
                        ),
                  child: longhuMain
                      ? _longhuMainContent(
                          staged: staged,
                          label: label,
                          ink: ink,
                          labelSize: labelSize,
                          odds: odds,
                          oddsSize: oddsSize,
                          flashWin: flashWin,
                          labelScaleX: labelScaleX,
                          outlineWidthFactor: outlineWidthFactor,
                        )
                      : Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: oddsBeside
                                ? Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (label.isNotEmpty) ...[
                                        _plainZoneText(
                                          label,
                                          ink,
                                          besideLabelSize,
                                          flash: flashWin,
                                        ),
                                        if (odds != null)
                                          SizedBox(width: compact ? 6 : 14),
                                      ],
                                      if (odds != null)
                                        _plainZoneText(
                                          odds,
                                          ink,
                                          besideOddsSize,
                                        ),
                                    ],
                                  )
                                : Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _plainZoneText(
                                        label,
                                        ink,
                                        labelSize,
                                        flash: flashWin,
                                      ),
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
                if (stake > 0) ...[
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
                    bottom: reserveStageSpace
                        ? (compact ? 48 : 52)
                        : (compact ? 2 : 4),
                    child: IgnorePointer(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          if (settlementFinished) {
                            return const SizedBox.shrink();
                          }
                          final chipValues = breakAmountIntoChipDenominations(
                            stake,
                            chipDenominations,
                          );
                          if (chipValues.isEmpty) {
                            return const SizedBox.shrink();
                          }

                          final overlapStep = 1 - _chipStackOverlap;
                          final maxChipSide = math.min(
                            compact ? 46.0 : 62.0,
                            zoneHeight * 0.72,
                          );
                          final stackWidthFactor =
                              1 + (chipValues.length - 1) * overlapStep;
                          final chipSide = math.min(
                            maxChipSide,
                            constraints.maxWidth / stackWidthFactor,
                          );
                          final resultId = option?.id;
                          return Align(
                            alignment: Alignment.topCenter,
                            child: _BetChipStack(
                              key: ValueKey(
                                settlementMotion == null
                                    ? 'bet-chip-stack-$resultId'
                                    : 'settlement-chip-stack-$resultId-'
                                          '$settlementAnimationId',
                              ),
                              values: chipValues,
                              chipSide: chipSide,
                              overlapStep: overlapStep,
                              resultId: resultId,
                              wins: settlementMotion,
                              animationId: settlementAnimationId,
                              travelDistance: settlementTravelDistance,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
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

  Widget _longhuMainContent({
    required bool staged,
    required String label,
    required Color ink,
    required double labelSize,
    required String? odds,
    required double oddsSize,
    required bool flashWin,
    required double labelScaleX,
    required double outlineWidthFactor,
  }) {
    Widget labelText() {
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: labelScaleX == 1.0
            ? _plainZoneText(label, ink, labelSize, flash: flashWin)
            : Transform.scale(
                scaleX: labelScaleX,
                scaleY: 1.0,
                child: _plainZoneText(
                  label,
                  ink,
                  labelSize,
                  flash: flashWin,
                  outlineWidthFactor: outlineWidthFactor,
                ),
              ),
      );
    }

    final oddsText = odds == null
        ? null
        : FittedBox(
            fit: BoxFit.scaleDown,
            child: _plainZoneText(odds, ink, oddsSize),
          );

    final column = Column(
      mainAxisAlignment: staged
          ? MainAxisAlignment.center
          : MainAxisAlignment.spaceBetween,
      mainAxisSize: staged ? MainAxisSize.min : MainAxisSize.max,
      children: [labelText(), ?oddsText],
    );
    if (!staged) return column;
    return FittedBox(fit: BoxFit.scaleDown, child: column);
  }

  Widget _plainZoneText(
    String text,
    Color color,
    double size, {
    bool flash = false,
    double outlineWidthFactor = 0.22,
  }) {
    if (text.isEmpty) return const SizedBox.shrink();
    final effectiveOutline = outlineColor == null
        ? null
        : ((enabled || longhuMain)
              ? outlineColor!
              : outlineColor!.withValues(alpha: 0.72));
    return _BrightResultLabel(
      text: text,
      color: color,
      outlineColor: effectiveOutline,
      outlineWidthFactor: outlineWidthFactor,
      size: size,
      flash: flash,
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
    this.borderWidth = 1.4,
    this.textColor = Colors.white,
    this.dimWhenDisabled = true,
  });

  final String label;
  final Color color;
  final Color? borderColor;
  final double borderWidth;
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
              border: Border.all(
                color: borderColor ?? activeColor,
                width: borderWidth,
              ),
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
                        height: 1,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BetChipStack extends StatefulWidget {
  const _BetChipStack({
    super.key,
    required this.values,
    required this.chipSide,
    required this.overlapStep,
    required this.resultId,
    required this.wins,
    required this.animationId,
    required this.travelDistance,
  });

  final List<int> values;
  final double chipSide;
  final double overlapStep;
  final int? resultId;
  final bool? wins;
  final int animationId;
  final double travelDistance;

  @override
  State<_BetChipStack> createState() => _BetChipStackState();
}

class _BetChipStackState extends State<_BetChipStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _startDelay;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _resultAnimationDuration,
    );
    _scheduleAnimation();
  }

  @override
  void didUpdateWidget(covariant _BetChipStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animationId == oldWidget.animationId &&
        widget.wins == oldWidget.wins) {
      return;
    }
    _startDelay?.cancel();
    _controller
      ..stop()
      ..value = 0;
    _scheduleAnimation();
  }

  void _scheduleAnimation() {
    if (widget.wins == null) return;
    _startDelay = Timer(_resultAnimationDelay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _startDelay?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final progress = Curves.easeInOut.transform(_controller.value);
        final direction = widget.wins == true ? 1.0 : -1.0;
        return Opacity(
          opacity: 1 - progress,
          child: Transform.translate(
            offset: Offset(
              0,
              widget.wins == null
                  ? 0
                  : direction * widget.travelDistance * progress,
            ),
            child: _stack(),
          ),
        );
      },
    );
  }

  Widget _stack() {
    final stackWidth =
        widget.chipSide * (1 + (widget.values.length - 1) * widget.overlapStep);
    return SizedBox(
      width: stackWidth,
      height: widget.chipSide,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var index = 0; index < widget.values.length; index++)
            Positioned(
              left: widget.chipSide * widget.overlapStep * index,
              top: 0,
              child: Image.asset(
                'assets/images/coins/${widget.values[index]}chip.png',
                key: ValueKey(
                  widget.wins == null
                      ? index == 0
                            ? 'zone-chip-${widget.resultId}'
                            : 'zone-chip-${widget.resultId}-$index'
                      : index == 0
                      ? 'settlement-chip-image-${widget.resultId}'
                      : 'settlement-chip-image-${widget.resultId}-$index',
                ),
                width: widget.chipSide,
                height: widget.chipSide,
              ),
            ),
        ],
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
    final glow = size * _selectedChipGlowBlurOverSize;
    final extent = size * _selectedChipFootprintFactor;
    final chipImage = Image.asset(
      'assets/images/coins/${widget.value}chip.png',
      key: ValueKey('chip-image-${widget.value}'),
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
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
                                color: const Color.fromRGBO(
                                  255,
                                  230,
                                  0,
                                  _selectedChipGlowOpacity,
                                ),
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
                  chipImage,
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
            fontSize: compact ? 17 : 24,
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
          horizontal: compact ? 5 : 8,
          vertical: compact ? 5 : 6,
        ),
        backgroundColor: const Color(0xFF1669A6),
        foregroundColor: Colors.white,
        minimumSize: Size(0, compact ? 30 : 44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(compact ? 15 : 16),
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
              style: TextStyle(fontSize: compact ? 14 : 18, height: 1),
            ),
          ),
        ],
      ),
    );
  }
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

/// Matches member-site lucky6 / lucky7 winner matching on the board flash.
bool resultZoneWins(String betKey, Set<String> winners) {
  if (betKey.startsWith('lucky6') || betKey.startsWith('luckySix')) {
    return winners.any(
      (winner) => winner.startsWith('lucky6') || winner.startsWith('luckySix'),
    );
  }
  if (betKey.startsWith('lucky7') || betKey.startsWith('luckySeven')) {
    return winners.any(
      (winner) =>
          winner.startsWith('lucky7') || winner.startsWith('luckySeven'),
    );
  }
  return longhuKeyWins(betKey, winners);
}

class _BoardResultWinners extends InheritedWidget {
  const _BoardResultWinners({required this.winners, required super.child});

  final Set<String> winners;

  static Set<String> of(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<_BoardResultWinners>()
            ?.winners ??
        const {};
  }

  @override
  bool updateShouldNotify(_BoardResultWinners oldWidget) =>
      oldWidget.winners != winners;
}

/// Brightness pulse on winning result labels only (not the whole zone).
class _BrightResultLabel extends StatefulWidget {
  const _BrightResultLabel({
    required this.text,
    required this.color,
    this.outlineColor,
    this.outlineWidthFactor = 0.22,
    required this.size,
    required this.flash,
    this.fontWeight = FontWeight.w800,
  });

  final String text;
  final Color color;
  final Color? outlineColor;
  final double outlineWidthFactor;
  final double size;
  final bool flash;
  final FontWeight fontWeight;

  @override
  State<_BrightResultLabel> createState() => _BrightResultLabelState();
}

class _BrightResultLabelState extends State<_BrightResultLabel>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _pulse;

  @override
  void initState() {
    super.initState();
    if (widget.flash) _startFlash();
  }

  @override
  void didUpdateWidget(covariant _BrightResultLabel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.flash == oldWidget.flash) return;
    if (widget.flash) {
      _startFlash();
    } else {
      _stopFlash();
    }
  }

  void _startFlash() {
    _controller ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _pulse = CurvedAnimation(parent: _controller!, curve: Curves.easeInOut);
    _controller!.repeat(reverse: true);
  }

  void _stopFlash() {
    _controller?.stop();
    _controller?.dispose();
    _controller = null;
    _pulse = null;
  }

  @override
  void dispose() {
    _stopFlash();
    super.dispose();
  }

  Widget _buildText({required Color fillColor, List<Shadow>? shadows}) {
    final outline = widget.outlineColor;
    final weight = outline != null ? FontWeight.w900 : widget.fontWeight;
    final fill = Text(
      widget.text,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: fillColor,
        fontSize: widget.size,
        fontWeight: weight,
        height: 1,
        shadows: shadows,
      ),
    );
    if (outline == null) return fill;
    final strokeWidth = math.max(2.8, widget.size * widget.outlineWidthFactor);
    final outlinePad = math.max(2.8, widget.size * 0.22) * 0.5;
    return Padding(
      padding: EdgeInsets.all(outlinePad),
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Text(
            widget.text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: widget.size,
              fontWeight: weight,
              height: 1,
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = strokeWidth
                ..strokeJoin = StrokeJoin.round
                ..color = outline,
            ),
          ),
          fill,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final base = _buildText(fillColor: widget.color);
    final pulse = _pulse;
    if (!widget.flash || pulse == null) return base;

    return AnimatedBuilder(
      animation: pulse,
      builder: (context, _) {
        final t = pulse.value;
        // Soft lift toward white — keep the zone color dominant.
        final bright = Color.lerp(widget.color, Colors.white, 0.28 * t)!;
        return Transform.scale(
          scale: 1 + 0.03 * t,
          child: _buildText(
            fillColor: bright,
            shadows: [
              Shadow(
                color: bright.withValues(alpha: 0.22 * t),
                blurRadius: 5 * t,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LonghuSideCell extends StatelessWidget {
  const _LonghuSideCell({
    super.key,
    required this.compact,
    required this.option,
    required this.label,
    required this.color,
    required this.confirmed,
    required this.pending,
    required this.chipDenominations,
    required this.settlementAmount,
    required this.settlementMotion,
    required this.settlementFinished,
    required this.settlementAnimationId,
    required this.settlementTravelDistance,
    required this.enabled,
    required this.dimmed,
    required this.submitting,
    required this.onTap,
    required this.onConfirm,
    required this.onCancelStage,
  });

  final bool compact;
  final BaccaratResultOption? option;
  final String label;
  final Color color;
  final num confirmed;
  final num pending;
  final List<int> chipDenominations;
  final num? settlementAmount;
  final bool? settlementMotion;
  final bool settlementFinished;
  final int settlementAnimationId;
  final double settlementTravelDistance;
  final bool enabled;
  final bool dimmed;
  final bool submitting;
  final VoidCallback onTap;
  final VoidCallback onConfirm;
  final VoidCallback onCancelStage;

  @override
  Widget build(BuildContext context) {
    final ink = dimmed
        ? Color.lerp(
            color,
            const Color(0xFF93ADBF),
            0.36,
          )!.withValues(alpha: 0.65)
        : Color.lerp(color, const Color(0xFF93ADBF), 0.14)!;
    final borderColor = const Color(0xFF5D849E)
        .withValues(alpha: dimmed ? 0.58 : 0.88);
    final fillColor = const Color(0xFF335B77)
        .withValues(alpha: dimmed ? 0.48 : 0.64);
    final odds = option == null ? null : '1:${_formatOdds(option!.ratio)}';
    final stake = settlementAmount ?? confirmed + pending;
    final staged = pending > 0;
    final reserveStageSpace =
        staged || settlementMotion != null || settlementFinished;
    final flashWin =
        option != null &&
        resultZoneWins(option!.key, _BoardResultWinners.of(context));

    return LayoutBuilder(
      builder: (context, constraints) {
        final zoneWidth = constraints.maxWidth;
        final zoneHeight = constraints.maxHeight;
        final radius = BorderRadius.circular(
          (zoneWidth * 0.26).clamp(6.0, 26.0).toDouble(),
        );
        final labelSize = math.min(zoneHeight * 0.235, zoneWidth * 0.40);
        final oddsSize = math.min(zoneHeight * 0.175, zoneWidth * 0.28);
        final amountSize = math.min(zoneHeight * 0.17, zoneWidth * 0.25);
        final textGap = zoneHeight * 0.10;

        return Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.none,
          child: Ink(
            decoration: BoxDecoration(
              color: fillColor,
              borderRadius: radius,
              border: Border.all(
                color: borderColor,
                width: compact ? 1.1 : 1.4,
              ),
            ),
            child: InkWell(
              borderRadius: radius,
              onTap: enabled ? onTap : null,
              child: Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      2,
                      compact ? 2 : 4,
                      2,
                      staged ? (compact ? 24 : 30) : (compact ? 2 : 4),
                    ),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _BrightResultLabel(
                              text: label,
                              color: ink,
                              size: labelSize,
                              flash: flashWin,
                              fontWeight: FontWeight.w700,
                            ),
                            if (odds != null) ...[
                              SizedBox(height: textGap),
                              _BrightResultLabel(
                                text: odds,
                                color: ink,
                                size: oddsSize,
                                flash: false,
                                fontWeight: FontWeight.w700,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (stake > 0) ...[
                    Positioned(
                      top: 1,
                      right: 2,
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
                      top: compact ? 10 : 14,
                      left: 1,
                      right: 1,
                      bottom: reserveStageSpace ? (compact ? 22 : 28) : 2,
                      child: IgnorePointer(
                        child: LayoutBuilder(
                          builder: (context, stackConstraints) {
                            if (settlementFinished) {
                              return const SizedBox.shrink();
                            }
                            final chipValues = breakAmountIntoChipDenominations(
                              stake,
                              chipDenominations,
                            );
                            if (chipValues.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            final overlapStep = 1 - _chipStackOverlap;
                            final maxChipSide = math.min(
                              compact ? 26.0 : 38.0,
                              stackConstraints.maxHeight * 0.85,
                            );
                            final stackWidthFactor =
                                1 + (chipValues.length - 1) * overlapStep;
                            final chipSide = math.min(
                              maxChipSide,
                              stackConstraints.maxWidth / stackWidthFactor,
                            );
                            final resultId = option?.id;
                            return Align(
                              alignment: Alignment.topCenter,
                              child: _BetChipStack(
                                key: ValueKey(
                                  settlementMotion == null
                                      ? 'bet-chip-stack-$resultId'
                                      : 'settlement-chip-stack-$resultId-'
                                            '$settlementAnimationId',
                                ),
                                values: chipValues,
                                chipSide: chipSide,
                                overlapStep: overlapStep,
                                resultId: resultId,
                                wins: settlementMotion,
                                animationId: settlementAnimationId,
                                travelDistance: settlementTravelDistance,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                  if (staged)
                    Positioned(
                      left: 1,
                      right: 1,
                      bottom: 2,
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
          ),
        );
      },
    );
  }
}
