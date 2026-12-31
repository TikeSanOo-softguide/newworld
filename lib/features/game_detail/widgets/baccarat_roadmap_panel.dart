import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../lobby/models/lobby_round_result.dart';
import '../../lobby/roadmap/roadmap_board.dart';
import '../../lobby/roadmap/roadmap_calculations.dart';
import '../../lobby/roadmap/roadmap_metrics.dart';
import '../../lobby/roadmap/roadmap_models.dart';
import '../../lobby/roadmap/roadmap_painter.dart';
import '../../lobby/roadmap/roadmap_title_watermark.dart';
import '../detail_layout_breakpoints.dart';
import '../detail_status_notice.dart';

const detailBeadColumns = 6;
const detailBigColumns = 14;
const detailDerivedColumns = 10;
const detailTrialStampColor = Color(0xA8E02028);

/// Thin dark frame around the stats/legend strip (reference enclosed box).
const detailRoadFooterBorderColor = Color(0xFF555555);
const detailRoadFooterBorderWidth = 1.0;
const detailBigResultColumns = 13;
const detailMainBoardGapOverWidth = 0.006;

/// Inner inset of the detail roadmap boards, in logical pixels.
const detailRoadBoardMargin = 2.0;
const detailDerivedBoardGap = 2.0;
const detailMainMarkerScale = 1.0;
const detailBeadMarkerScale = 1.0;

/// Detail road cells keep the reference height/width. Extra slot height is
/// not used to stretch cells past this ratio.
const detailMainMaxHeightOverWidth = detailRoadCellHeightOverWidth;

/// Detail Page 3 only — do not change [RoadmapBoardSpacing.lobbyList].
const detailListBoardMarginOverBeadCell = 0.04;
const detailListBoardGapOverBeadCell = 0.01;
const detailListSectionGapOverBeadCell = 0.02;

/// Height reserved for the roadmap. Page 3 is the tallest once each road has
/// an inner margin and a small gap.
double detailRoadBoardHeight(double width) {
  final listPage = const RoadmapBoardSpacing(
    marginOverBeadCell: detailListBoardMarginOverBeadCell,
    boardGapOverBeadCell: detailListBoardGapOverBeadCell,
    sectionGapOverBeadCell: detailListSectionGapOverBeadCell,
    beadCellHeightOverWidth: detailRoadCellHeightOverWidth,
    fixedMargin: detailRoadBoardMargin,
  ).height(width);
  final mainMetrics = _detailMainMetrics(width);
  final mainPage = math.max(
    mainMetrics.marker.cardHeight(6),
    mainMetrics.big.cardHeight(6),
  );
  final derivedAvailable =
      width - detailRoadBoardMargin * 2 - detailDerivedBoardGap;
  final derivedCell = derivedAvailable <= 0
      ? 0.0
      : derivedAvailable / (detailDerivedColumns * 2);
  final derivedPage =
      detailRoadBoardMargin * 2 +
      detailDerivedBoardGap +
      derivedCell * detailRoadCellHeightOverWidth * 3 * 2;
  var height = listPage;
  if (mainPage > height) height = mainPage;
  if (derivedPage > height) height = derivedPage;
  return height;
}

double detailRoadFooterHeight(double width) {
  final font = _footerFontSize(width);
  // Matches live footer: vertical padding ×2 + full box border.
  return font +
      detailRoadFooterVerticalPadding(width) * 2 +
      detailRoadFooterBorderWidth * 2;
}

double detailRoadFooterTotalHeight(double width) {
  final font = _footerFontSize(width);
  final pad = font * 0.18;
  final footerGap = math.max(1.5, pad * 0.9);
  final footerBottomGap = footerGap + (detailIsCompactWidth(width) ? 1.1 : 0.0);
  return detailRoadFooterHeight(width) + footerGap + footerBottomGap;
}

/// Compact phones use a width-based footer size. The cell-derived size
/// floors at 11 and leaves the reference footer shorter than the design box.
double _footerFontSize(double width) {
  final fromCell = (_detailMainMetrics(width).marker.cell * 0.52).clamp(
    11.0,
    20.0,
  );
  if (!detailIsCompactWidth(width)) return fromCell;
  final fromWidth = (width * 0.0395).clamp(13.0, 17.0);
  return math.max(fromCell, fromWidth).toDouble();
}

double detailRoadFooterVerticalPadding(double width) {
  final font = _footerFontSize(width);
  final factor = detailIsCompactWidth(width) ? 0.92 : 0.55;
  return font * 0.18 * factor;
}

double _footerStatsFontSize(double width) =>
    (_footerFontSize(width) * 0.9).clamp(11.0, 18.0);

DetailStatusNoticeMetrics detailRoadStatusNoticeMetrics(
  double boardWidth, {
  double? maxHeight,
  String text = '',
}) {
  final font = _footerFontSize(boardWidth);
  final pad = font * 0.18;
  final compact = boardWidth < detailCompactWidthBreakpoint;
  final fontSize = compact
      ? (font * 1.7).clamp(16.0, 20.0).toDouble()
      : (font * 1.7).clamp(18.0, 32.0).toDouble();
  final metrics = DetailStatusNoticeMetrics(
    width: boardWidth,
    fontSize: fontSize,
    horizontalPadding: compact ? 8.0 : pad * 1.5,
    verticalPadding: compact ? font * 1.6 : font * 2.2,
  );
  if (maxHeight == null || !maxHeight.isFinite || maxHeight <= 0) {
    return metrics;
  }
  return _fitDetailRoadStatusNoticeMetrics(
    metrics: metrics,
    maxHeight: maxHeight,
    text: text,
  );
}

/// Keeps the reference band when the board is tall enough. Short boards
/// lose vertical padding first so the phrase can stay at the reference size.
DetailStatusNoticeMetrics _fitDetailRoadStatusNoticeMetrics({
  required DetailStatusNoticeMetrics metrics,
  required double maxHeight,
  required String text,
}) {
  const readableMinFontSize = 16.0;
  final textWidth = math.max(
    0.0,
    metrics.width - metrics.horizontalPadding * 2,
  );
  double bandHeight(double fontSize, double verticalPadding) {
    return _statusNoticeTextHeight(
          text: text,
          fontSize: fontSize,
          maxWidth: textWidth,
        ) +
        verticalPadding * 2;
  }

  if (bandHeight(metrics.fontSize, metrics.verticalPadding) <= maxHeight + 0.01) {
    return metrics;
  }

  var fontSize = metrics.fontSize;
  var verticalPadding = metrics.verticalPadding;
  final paddedTextHeight = bandHeight(fontSize, 0);
  if (paddedTextHeight <= maxHeight + 0.01) {
    verticalPadding = math.max(0.0, (maxHeight - paddedTextHeight) / 2);
    return DetailStatusNoticeMetrics(
      width: metrics.width,
      fontSize: fontSize,
      horizontalPadding: metrics.horizontalPadding,
      verticalPadding: verticalPadding,
    );
  }

  verticalPadding = 0;
  while (fontSize > readableMinFontSize &&
      bandHeight(fontSize, verticalPadding) > maxHeight + 0.01) {
    fontSize = math.max(readableMinFontSize, fontSize - 0.5);
  }
  final fittedTextHeight = bandHeight(fontSize, 0);
  if (fittedTextHeight < maxHeight) {
    verticalPadding = math.min(
      metrics.verticalPadding,
      (maxHeight - fittedTextHeight) / 2,
    );
  }
  return DetailStatusNoticeMetrics(
    width: metrics.width,
    fontSize: fontSize,
    horizontalPadding: metrics.horizontalPadding,
    verticalPadding: verticalPadding,
  );
}

double _statusNoticeTextHeight({
  required String text,
  required double fontSize,
  required double maxWidth,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text.isEmpty ? ' ' : text,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        height: 1.1,
      ),
    ),
    textAlign: TextAlign.center,
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: maxWidth);
  final height = painter.height;
  painter.dispose();
  return height;
}

/// Fits [detailRoadCellHeightOverWidth] into [maxHeight] without clipping.
/// A taller slot keeps the reference ratio instead of stretching cells.
double detailFittedRoadHeightOverWidth({
  required double cell,
  required int rows,
  required double fixedHeight,
  double? maxHeight,
}) {
  const target = detailRoadCellHeightOverWidth;
  if (cell <= 0 ||
      rows <= 0 ||
      maxHeight == null ||
      !maxHeight.isFinite ||
      maxHeight <= 0) {
    return target;
  }
  final targetHeight = fixedHeight + cell * target * rows;
  if (maxHeight + 0.01 >= targetHeight) return target;
  return ((maxHeight - fixedHeight) / (cell * rows))
      .clamp(0.5, target)
      .toDouble();
}

_DetailMainMetrics _detailMainMetrics(double width, {double? maxHeight}) {
  final gap = width * detailMainBoardGapOverWidth;
  const margin = detailRoadBoardMargin;
  // Shared pitch so bead (6) and big (14 incl. the explanation rail) share
  // one row height. The rail stays; only the 赔率说明 text is omitted.
  final units = detailBeadColumns + detailBigColumns;
  final available = math.max(0.0, width - gap - margin * 4);
  final cell = available <= 0 || units <= 0 ? 0.0 : available / units;
  // Keep the reference ratio. Shrink only when the slot cannot fit the board.
  final heightOverWidth = detailFittedRoadHeightOverWidth(
    cell: cell,
    rows: 6,
    fixedHeight: margin * 2,
    maxHeight: maxHeight,
  );
  final marker = _DetailBoardMetrics(
    cell: cell,
    margin: margin,
    gap: gap,
    heightOverWidth: heightOverWidth,
  );
  final big = _DetailBoardMetrics(
    cell: cell,
    margin: margin,
    gap: gap,
    heightOverWidth: heightOverWidth,
  );
  return _DetailMainMetrics(marker: marker, big: big, gap: gap);
}

class BaccaratRoadmapPanel extends StatefulWidget {
  const BaccaratRoadmapPanel({
    super.key,
    required this.results,
    this.stamp,
    this.stampColor = detailTrialStampColor,
    this.statusText,
    this.longhu = false,
    this.deskId,
    this.sessionId,
    this.roundId,
    this.clearSignal = 0,
    this.remainingSeconds = 0,
    this.predictionValidity,
    this.initialPage = 0,
  });

  final List<LobbyRoundResult> results;
  final String? stamp;
  final Color stampColor;

  /// Current status phrase drawn across the board. `试玩中` stays in [stamp].
  final String? statusText;
  final bool longhu;
  final int? deskId;
  final int? sessionId;
  final int? roundId;
  final int clearSignal;
  final int remainingSeconds;
  final Duration? predictionValidity;
  final int initialPage;

  @override
  State<BaccaratRoadmapPanel> createState() => _BaccaratRoadmapPanelState();
}

class _BaccaratRoadmapPanelState extends State<BaccaratRoadmapPanel>
    with SingleTickerProviderStateMixin {
  late var _page = widget.initialPage;
  String? _askGuess;
  Timer? _askPredictionTimer;
  late final AnimationController _askPulseController;
  late final CurvedAnimation _askPulse;

  @override
  void initState() {
    super.initState();
    _askPulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );
    _askPulse = CurvedAnimation(
      parent: _askPulseController,
      curve: Curves.easeInOut,
    );
  }

  void _nextPage() => setState(() => _page = (_page + 1) % 3);

  @override
  void didUpdateWidget(covariant BaccaratRoadmapPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deskId != widget.deskId ||
        oldWidget.sessionId != widget.sessionId ||
        oldWidget.roundId != widget.roundId ||
        oldWidget.clearSignal != widget.clearSignal ||
        oldWidget.longhu != widget.longhu ||
        !_sameResultHistory(oldWidget.results, widget.results)) {
      _clearAskPrediction();
    }
  }

  @override
  void dispose() {
    _askPredictionTimer?.cancel();
    _askPulse.dispose();
    _askPulseController.dispose();
    super.dispose();
  }

  bool _sameResultHistory(
    List<LobbyRoundResult> previous,
    List<LobbyRoundResult> current,
  ) {
    if (previous.length != current.length) return false;
    for (var index = 0; index < previous.length; index++) {
      final oldResult = previous[index];
      final newResult = current[index];
      if (oldResult.deskId != newResult.deskId ||
          oldResult.roundId != newResult.roundId ||
          oldResult.key != newResult.key) {
        return false;
      }
    }
    return true;
  }

  void _selectAskPrediction(String sideKey) {
    if (_askGuess == sideKey) return;
    _askPredictionTimer?.cancel();
    _askPulseController
      ..stop()
      ..value = 0
      ..repeat(reverse: true);
    setState(() => _askGuess = sideKey);

    final validity =
        widget.predictionValidity ??
        (widget.remainingSeconds > 0
            ? Duration(seconds: widget.remainingSeconds)
            : const Duration(seconds: 2));

    _askPredictionTimer = Timer(validity, () {
      if (!mounted || _askGuess != sideKey) return;
      setState(_clearAskPrediction);
    });
  }

  void _clearAskPrediction() {
    _askPredictionTimer?.cancel();
    _askPredictionTimer = null;
    _askGuess = null;
    _askPulseController
      ..stop()
      ..value = 0;
  }

  @override
  Widget build(BuildContext context) {
    final results = widget.results;
    final actualRoadmapResults = results
        .map((result) => RoadmapResult(key: result.key))
        .toList(growable: false);
    final roadmapResults = [
      ...actualRoadmapResults,
      if (_askGuess != null)
        RoadmapResult(key: _askPredictionKey(_askGuess!), isGuess: true),
    ];
    final markerRoad = _Road(
      '珠盘路',
      calculateMarkerRoad(roadmapResults),
      detailBeadColumns,
      6,
    );
    final bigRoad = _Road(
      '大路',
      calculateBigRoad(roadmapResults),
      detailBigColumns,
      6,
    );
    final derivedRoads = [
      _Road(
        '大眼仔',
        calculateBigEyeRoad(roadmapResults),
        detailDerivedColumns,
        3,
      ),
      _Road(
        '曱甴路',
        calculateCockroachRoad(roadmapResults),
        detailDerivedColumns,
        3,
      ),
      _Road('小眼仔', calculateSmallRoad(roadmapResults), detailDerivedColumns, 3),
      _Road(
        '三星路',
        calculateSecondBigRoad(roadmapResults),
        detailDerivedColumns,
        3,
      ),
    ];
    final longhu = widget.longhu;
    final bankerSide = longhu ? 'dragon' : 'banker';
    final playerSide = longhu ? 'tiger' : 'player';
    final bankerAsk = _AskPreview.from(actualRoadmapResults, bankerSide);
    final playerAsk = _AskPreview.from(actualRoadmapResults, playerSide);
    final banker = _count(results, longhu ? 'dragon' : 'banker');
    final player = _count(results, longhu ? 'tiger' : 'player');
    final tie = _count(results, 'tie');
    final bankerPair = _count(results, 'bankerPair');
    final playerPair = _count(results, 'playerPair');

    final grid = AnimatedBuilder(
      animation: _askPulse,
      builder: (context, child) => _RoadmapGrid(
        page: _page,
        markerRoad: markerRoad,
        bigRoad: bigRoad,
        derivedRoads: derivedRoads,
        stamp: widget.stamp,
        stampColor: widget.stampColor,
        onTap: _nextPage,
        guessPulse: _askGuess == null ? 0 : _askPulse.value,
      ),
    );
    return Container(
      color: listRoadBoardColor,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final mainMetrics = _detailMainMetrics(width);
          final font = _footerFontSize(width);
          final pad = font * 0.18;
          final verticalPad = detailRoadFooterVerticalPadding(width);
          final statsFont = _footerStatsFontSize(width);
          final statsInset = RoadmapBoardSpacing.lobbyList.beadCellWidth(width);
          final legendRightInset = math.max(
            0.0,
            mainMetrics.big.cell + mainMetrics.big.margin - 1 - pad * 2,
          );
          final statsMaxWidth = math.max(
            0.0,
            (width - 2 - pad * 4 - statsInset) * 0.62,
          );
          final statistics = <Widget>[
            _CountLabel(
              label: longhu ? '龙' : '庄',
              count: banker,
              color: _bankerRed,
              fontSize: statsFont,
            ),
            _CountLabel(
              label: longhu ? '虎' : '闲',
              count: player,
              color: _playerBlue,
              fontSize: statsFont,
            ),
            _CountLabel(
              label: '和',
              count: tie,
              color: _tieGreen,
              fontSize: statsFont,
            ),
            if (!longhu) ...[
              _CountLabel(
                label: '庄对',
                count: bankerPair,
                color: _bankerRed,
                fontSize: statsFont,
              ),
              _CountLabel(
                label: '闲对',
                count: playerPair,
                color: _playerBlue,
                fontSize: statsFont,
              ),
            ],
          ];
          final statusText = widget.statusText;
          final bounded = constraints.maxHeight.isFinite;
          // Tight gutters so the boxed stats rail sits just under the grids.
          final footerGap = math.max(1.5, pad * 0.9);
          // Reference box sits about 3px higher than a symmetric gutter.
          final footerBottomGap =
              footerGap + (detailIsCompactWidth(width) ? 1.1 : 0.0);
          final footerBlock = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                key: const ValueKey('roadmap-footer-top-gap'),
                height: footerGap,
              ),
              Container(
                key: const ValueKey('roadmap-statistics-footer'),
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(
                  pad * 1.35,
                  verticalPad,
                  pad * 1.35,
                  verticalPad,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(
                    color: detailRoadFooterBorderColor,
                    width: detailRoadFooterBorderWidth,
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(width: statsInset),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: statsMaxWidth),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          key: const ValueKey('roadmap-statistics-group'),
                          mainAxisSize: MainAxisSize.min,
                          children: statistics,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: EdgeInsets.only(right: legendRightInset),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Row(
                              key: const ValueKey('roadmap-ask-legend-group'),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _AskRoadLabel(
                                  label: longhu ? '龙问路' : '庄问路',
                                  color: _bankerRed,
                                  fontSize: font,
                                  preview: bankerAsk,
                                  onTap: () => _selectAskPrediction(bankerSide),
                                ),
                                SizedBox(width: font * 0.7),
                                _AskRoadLabel(
                                  label: longhu ? '虎问路' : '闲问路',
                                  color: _playerBlue,
                                  fontSize: font,
                                  preview: playerAsk,
                                  onTap: () => _selectAskPrediction(playerSide),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                key: const ValueKey('roadmap-footer-bottom-gap'),
                height: footerBottomGap,
              ),
            ],
          );
          final board = Stack(
            fit: StackFit.expand,
            children: [
              grid,
              if (statusText != null && statusText.isNotEmpty)
                Positioned.fill(
                  child: IgnorePointer(
                    child: LayoutBuilder(
                      builder: (context, overlayConstraints) {
                        return Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            DetailStatusNoticeBand(
                              text: statusText,
                              metrics: detailRoadStatusNoticeMetrics(
                                width,
                                maxHeight: overlayConstraints.maxHeight,
                                text: statusText,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
            ],
          );
          if (!bounded) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [grid, footerBlock],
            );
          }
          return Column(
            children: [
              Expanded(child: board),
              footerBlock,
            ],
          );
        },
      ),
    );
  }
}

class _RoadmapGrid extends StatelessWidget {
  const _RoadmapGrid({
    required this.page,
    required this.markerRoad,
    required this.bigRoad,
    required this.derivedRoads,
    required this.stamp,
    required this.stampColor,
    required this.onTap,
    required this.guessPulse,
  });

  final int page;
  final _Road markerRoad;
  final _Road bigRoad;
  final List<_Road> derivedRoads;
  final String? stamp;
  final Color stampColor;
  final VoidCallback onTap;
  final double guessPulse;

  @override
  Widget build(BuildContext context) {
    final stampWidget = stamp == null || stamp!.isEmpty
        ? null
        : _RoadStamp(stamp: stamp!, color: stampColor);
    // Page 3 (list) stamps the right stack only via RoadmapBoard.trailingOverlay.
    final pageContent = switch (page) {
      0 => _ListStylePage(
        markerRoad: markerRoad,
        bigRoad: bigRoad,
        derivedRoads: derivedRoads,
        guessPulse: guessPulse,
        stamp: stampWidget,
      ),
      1 => _TitledMainPage(
        markerRoad: markerRoad,
        bigRoad: bigRoad,
        guessPulse: guessPulse,
        stamp: stampWidget,
      ),
      _ => _DerivedPage(
        roads: derivedRoads,
        guessPulse: guessPulse,
        stamp: stampWidget,
      ),
    };
    return GestureDetector(
      key: const ValueKey('roadmap-page'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: pageContent,
    );
  }
}

class _ListStylePage extends StatelessWidget {
  const _ListStylePage({
    required this.markerRoad,
    required this.bigRoad,
    required this.derivedRoads,
    required this.guessPulse,
    this.stamp,
  });

  final _Road markerRoad;
  final _Road bigRoad;
  final List<_Road> derivedRoads;
  final double guessPulse;
  final Widget? stamp;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Keep the reference ratio. Lobby list metrics stay untouched
        // (RoadmapBoardSpacing.lobbyList).
        final probe = const RoadmapBoardSpacing(
          marginOverBeadCell: detailListBoardMarginOverBeadCell,
          boardGapOverBeadCell: detailListBoardGapOverBeadCell,
          sectionGapOverBeadCell: detailListSectionGapOverBeadCell,
          beadCellHeightOverWidth: detailRoadCellHeightOverWidth,
          fixedMargin: detailRoadBoardMargin,
        );
        final bead = probe.beadCellWidth(constraints.maxWidth);
        final margin = probe.margin(bead);
        final heightOverWidth = detailFittedRoadHeightOverWidth(
          cell: bead,
          rows: beadPlateRows,
          fixedHeight: margin * 2,
          maxHeight: constraints.maxHeight.isFinite
              ? constraints.maxHeight
              : null,
        );
        final spacing = RoadmapBoardSpacing(
          marginOverBeadCell: detailListBoardMarginOverBeadCell,
          boardGapOverBeadCell: detailListBoardGapOverBeadCell,
          sectionGapOverBeadCell: detailListSectionGapOverBeadCell,
          beadCellHeightOverWidth: heightOverWidth,
          fixedMargin: detailRoadBoardMargin,
        );
        final board = RoadmapBoard(
          markerRoad: markerRoad.grid,
          bigRoad: bigRoad.grid,
          bigEyeRoad: derivedRoads[0].grid,
          cockroachRoad: derivedRoads[1].grid,
          smallRoad: derivedRoads[2].grid,
          secondBigRoad: derivedRoads[3].grid,
          spacing: spacing,
          guessPulse: guessPulse,
          gridLineWidth: 0.7,
          ovalMarkers: true,
          trailingOverlay: stamp == null
              ? null
              : IgnorePointer(child: Center(child: stamp)),
        );
        if (!constraints.maxHeight.isFinite) return board;
        // Same as Page 1: pin to top so grids sit under the chip row.
        return SizedBox(
          height: constraints.maxHeight,
          width: constraints.maxWidth,
          child: Align(alignment: Alignment.topCenter, child: board),
        );
      },
    );
  }
}

class _TitledMainPage extends StatelessWidget {
  const _TitledMainPage({
    required this.markerRoad,
    required this.bigRoad,
    required this.guessPulse,
    this.stamp,
  });

  final _Road markerRoad;
  final _Road bigRoad;
  final double guessPulse;
  final Widget? stamp;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final metrics = _detailMainMetrics(
          constraints.maxWidth,
          maxHeight: constraints.maxHeight.isFinite
              ? constraints.maxHeight
              : null,
        );
        final titleSize =
            (math.min(metrics.marker.cell, metrics.big.cell) * 1.22).clamp(
              13.0,
              30.0,
            );
        final height = math.max(
          metrics.marker.cardHeight(6),
          metrics.big.cardHeight(6),
        );
        final markerWidth = metrics.marker.boardWidth(detailBeadColumns);
        final bigWidth = metrics.big.boardWidth(detailBigColumns);
        final row = Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: markerWidth,
              child: _RoadCard(
                key: const ValueKey('marker-road'),
                road: markerRoad,
                titleSize: titleSize,
                margin: metrics.marker.margin,
                heightOverWidth: metrics.marker.heightOverWidth,
                markerScale: detailBeadMarkerScale,
                guessPulse: guessPulse,
              ),
            ),
            SizedBox(width: metrics.gap),
            SizedBox(
              width: bigWidth,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _BigRoadCard(
                    key: const ValueKey('big-road'),
                    road: bigRoad,
                    titleSize: titleSize,
                    margin: metrics.big.margin,
                    heightOverWidth: metrics.big.heightOverWidth,
                    markerScale: detailMainMarkerScale,
                    guessPulse: guessPulse,
                  ),
                  if (stamp != null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Align(
                          // Slightly above geometric center — matches reference.
                          alignment: const Alignment(0, -0.08),
                          child: stamp,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
        if (!constraints.maxHeight.isFinite) {
          return SizedBox(height: height, child: row);
        }
        // Pin boards under the chip row (top). Residual letterbox stays above
        // the footer strip — not as a white band between chips and grids.
        return SizedBox(
          height: math.max(height, constraints.maxHeight),
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              height: height,
              width: constraints.maxWidth,
              child: row,
            ),
          ),
        );
      },
    );
  }
}

class _BigRoadCard extends StatelessWidget {
  const _BigRoadCard({
    super.key,
    required this.road,
    required this.titleSize,
    required this.margin,
    required this.heightOverWidth,
    required this.markerScale,
    required this.guessPulse,
  });

  final _Road road;
  final double titleSize;
  final double margin;
  final double heightOverWidth;
  final double markerScale;
  final double guessPulse;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: road.title,
      child: Padding(
        padding: EdgeInsets.all(margin),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final explanationWidth = constraints.maxWidth / detailBigColumns;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      RoadmapGridView(
                        key: const ValueKey('road-grid-big'),
                        grid: road.grid,
                        cellWidth: 12,
                        cellHeight: 12,
                        visibleRows: road.rows,
                        visibleColumns: detailBigResultColumns,
                        heightOverWidth: heightOverWidth,
                        boardColor: listRoadBoardColor,
                        gridLineColor: listRoadLineColor,
                        gridLineWidth: 0.75,
                        referenceMarkers: true,
                        markerScale: markerScale,
                        ovalMarkers: true,
                        guessPulse: guessPulse,
                      ),
                      RoadmapTitleWatermark(label: road.title, size: titleSize),
                    ],
                  ),
                ),
                SizedBox(
                  width: explanationWidth,
                  child: const ColoredBox(
                    key: ValueKey('roadmap-explanation-rail'),
                    color: listRoadBoardColor,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DerivedPage extends StatelessWidget {
  const _DerivedPage({
    required this.roads,
    required this.guessPulse,
    this.stamp,
  });

  final List<_Road> roads;
  final double guessPulse;
  final Widget? stamp;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = detailDerivedBoardGap;
        final derivedColumns = detailDerivedColumns * 2;
        final availableWidth =
            constraints.maxWidth - detailRoadBoardMargin * 2 - gap;
        final derivedCell = availableWidth <= 0
            ? 0.0
            : availableWidth / derivedColumns;
        final metrics = _DetailBoardMetrics(
          cell: derivedCell,
          margin: detailRoadBoardMargin,
          gap: gap,
        );
        final titleSize = (metrics.cell * 0.95).clamp(11.0, 22.0);
        // Derived cells use the same reference ratio as the main roads.
        // Half-cells then read as about 27×32 on the 1080-wide reference.
        final heightOverWidth = detailFittedRoadHeightOverWidth(
          cell: metrics.cell,
          rows: 6,
          fixedHeight: metrics.margin * 2 + metrics.gap,
          maxHeight: constraints.maxHeight.isFinite
              ? constraints.maxHeight
              : null,
        );
        final rowHeight = metrics.cell * heightOverWidth * 3;
        final contentHeight = metrics.margin * 2 + metrics.gap + rowHeight * 2;
        final grid = Padding(
          padding: EdgeInsets.all(metrics.margin),
          child: SizedBox(
            height: contentHeight - metrics.margin * 2,
            child: Column(
              children: [
                for (var index = 0; index < roads.length; index += 2) ...[
                  if (index > 0) SizedBox(height: metrics.gap),
                  SizedBox(
                    height: rowHeight,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final road in roads.skip(index).take(2)) ...[
                          if (road != roads[index])
                            SizedBox(width: metrics.gap),
                          Expanded(
                            child: _RoadCard(
                              key: ValueKey('road-${road.grid.type.name}'),
                              road: road,
                              titleSize: titleSize,
                              subcellGrid: true,
                              heightOverWidth: heightOverWidth,
                              guessPulse: guessPulse,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
        final stack = Stack(
          fit: StackFit.expand,
          children: [
            grid,
            if (stamp != null)
              Positioned.fill(
                child: IgnorePointer(child: Center(child: stamp)),
              ),
          ],
        );
        if (!constraints.maxHeight.isFinite) {
          return SizedBox(height: contentHeight, child: stack);
        }
        return SizedBox(
          height: math.max(contentHeight, constraints.maxHeight),
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(height: contentHeight, child: stack),
          ),
        );
      },
    );
  }
}

class _RoadStamp extends StatelessWidget {
  const _RoadStamp({required this.stamp, required this.color});

  final String stamp;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 96.0;
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : height * 1.4;
        final fontSize = (math.min(
          height * 0.20,
          width * 0.155,
        )).clamp(20.0, 68.0).toDouble();
        final borderWidth = (fontSize * 0.055).clamp(1.2, 2.6).toDouble();
        return Transform.rotate(
          // ≈ −20° — reference stamp slant on Big Road.
          angle: -0.35,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: fontSize * 0.38,
              vertical: fontSize * 0.10,
            ),
            decoration: BoxDecoration(
              border: Border.all(color: color, width: borderWidth),
            ),
            child: Text(
              stamp,
              style: TextStyle(
                color: color,
                fontSize: fontSize,
                fontWeight: FontWeight.w600,
                height: 1,
                letterSpacing: fontSize * 0.06,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Road {
  const _Road(this.title, this.grid, this.columns, this.rows);

  final String title;
  final RoadmapGrid grid;
  final int columns;
  final int rows;
}

/// Cell size for a row of titled detail boards, leaving a margin inside each
/// board and a small gap between them.
class _DetailBoardMetrics {
  const _DetailBoardMetrics({
    required this.cell,
    required this.margin,
    required this.gap,
    this.heightOverWidth = listRoadCellHeightOverWidth,
  });

  final double cell;
  final double margin;
  final double gap;
  final double heightOverWidth;

  _DetailBoardMetrics copyWith({double? heightOverWidth}) =>
      _DetailBoardMetrics(
        cell: cell,
        margin: margin,
        gap: gap,
        heightOverWidth: heightOverWidth ?? this.heightOverWidth,
      );

  double boardWidth(int columns) => margin * 2 + cell * columns;

  double gridHeight(int rows) => cell * heightOverWidth * rows;

  double cardHeight(int rows) => margin * 2 + gridHeight(rows);
}

class _DetailMainMetrics {
  const _DetailMainMetrics({
    required this.marker,
    required this.big,
    required this.gap,
  });

  final _DetailBoardMetrics marker;
  final _DetailBoardMetrics big;
  final double gap;
}

class _RoadCard extends StatelessWidget {
  const _RoadCard({
    super.key,
    required this.road,
    required this.titleSize,
    required this.guessPulse,
    this.margin = 0,
    this.subcellGrid = false,
    this.heightOverWidth = listRoadCellHeightOverWidth,
    this.markerScale = 1,
  });

  final _Road road;
  final double titleSize;
  final double guessPulse;
  final double margin;
  final bool subcellGrid;
  final double heightOverWidth;
  final double markerScale;

  @override
  Widget build(BuildContext context) {
    final fineCells = subcellGrid && road.grid.type == RoadmapType.secondBig;
    final cockroachSubGrid =
        subcellGrid && road.grid.type == RoadmapType.cockroach;
    final reserveTrailing =
        subcellGrid &&
        (road.grid.type == RoadmapType.cockroach ||
            road.grid.type == RoadmapType.secondBig);
    return Semantics(
      label: road.title,
      child: Padding(
        padding: EdgeInsets.all(margin),
        child: Stack(
          alignment: Alignment.center,
          children: [
            RoadmapGridView(
              key: ValueKey('road-grid-${road.grid.type.name}'),
              grid: road.grid,
              cellWidth: 12,
              cellHeight: 12,
              visibleRows: fineCells ? road.rows * 2 : road.rows,
              visibleColumns: fineCells ? road.columns * 2 : road.columns,
              heightOverWidth: heightOverWidth,
              boardColor: listRoadBoardColor,
              gridLineColor: listRoadLineColor,
              gridLineWidth: subcellGrid ? 0.65 : 0.85,
              referenceMarkers: true,
              markerScale: markerScale,
              ovalMarkers: true,
              subcellGrid: subcellGrid && !fineCells,
              visibleSubColumns: cockroachSubGrid ? road.columns * 2 : null,
              reservedTrailingColumns: reserveTrailing ? 1 : 0,
              ungriddedTrailingSubColumns: reserveTrailing ? 1 : 0,
              guessPulse: guessPulse,
            ),
            RoadmapTitleWatermark(
              label: road.title,
              size: titleSize,
              color: subcellGrid ? const Color(0xFF7D7D7D) : null,
              fontWeight: subcellGrid ? FontWeight.w400 : null,
              letterSpacing: subcellGrid ? titleSize * 0.52 : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _CountLabel extends StatelessWidget {
  const _CountLabel({
    required this.label,
    required this.count,
    required this.color,
    required this.fontSize,
  });

  final String label;
  final int count;
  final Color color;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(right: fontSize * 0.2),
      child: Text.rich(
        TextSpan(
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w400,
            height: 1,
          ),
          children: [
            TextSpan(
              text: '$label: ',
              style: TextStyle(color: color),
            ),
            TextSpan(
              text: '$count',
              style: const TextStyle(color: Colors.black),
            ),
          ],
        ),
      ),
    );
  }
}

class _AskPreview {
  const _AskPreview({this.bigEye, this.smallRoad, this.cockroach});

  final Color? bigEye;
  final Color? smallRoad;
  final Color? cockroach;

  static _AskPreview from(List<RoadmapResult> results, String sideKey) {
    return _AskPreview(
      bigEye: _ink(_predictedAskColor(results, sideKey, calculateBigEyeRoad)),
      smallRoad: _ink(_predictedAskColor(results, sideKey, calculateSmallRoad)),
      cockroach: _ink(
        _predictedAskColor(results, sideKey, calculateCockroachRoad),
      ),
    );
  }
}

/// Color of the derived-road cell added by one hypothetical next result.
/// Uses the existing road functions and does not change their rules.
RoadmapMarkerColor? _predictedAskColor(
  List<RoadmapResult> results,
  String sideKey,
  RoadmapGrid Function(List<RoadmapResult> results) calculate,
) {
  final before = calculate(results);
  final after = calculate([
    ...results,
    RoadmapResult(key: sideKey, isGuess: true),
  ]);
  RoadmapMarkerColor? added;
  for (final entry in after.markers.entries) {
    final previous = before.markers[entry.key];
    if (previous == null || previous.color != entry.value.color) {
      added = entry.value.color;
    }
  }
  return added;
}

Color? _ink(RoadmapMarkerColor? color) => switch (color) {
  RoadmapMarkerColor.red => _bankerRed,
  RoadmapMarkerColor.blue => _playerBlue,
  _ => null,
};

String _askPredictionKey(String sideKey) =>
    '${sideKey}Double|$sideKey|${sideKey}Double';

class _AskRoadLabel extends StatelessWidget {
  const _AskRoadLabel({
    required this.label,
    required this.color,
    required this.fontSize,
    required this.preview,
    required this.onTap,
  });

  final String label;
  final Color color;
  final double fontSize;
  final _AskPreview preview;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final mark = fontSize * 0.95;
    final symbols = <Widget>[
      if (preview.bigEye != null)
        _AskRing(color: preview.bigEye!, size: mark, label: label),
      if (preview.smallRoad != null)
        _AskDot(color: preview.smallRoad!, size: mark, label: label),
      if (preview.cockroach != null)
        _AskSlash(color: preview.cockroach!, size: mark, label: label),
    ];
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(color: color, fontSize: fontSize, height: 1),
          ),
          for (var index = 0; index < symbols.length; index++) ...[
            SizedBox(width: index == 0 ? mark * 0.38 : mark * 0.28),
            symbols[index],
          ],
        ],
      ),
    );
  }
}

class _AskRing extends StatelessWidget {
  const _AskRing({
    required this.color,
    required this.size,
    required this.label,
  });

  final Color color;
  final double size;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey('ask-ring-$label'),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color, width: (size * 0.14).clamp(1.0, 3.0)),
      ),
    );
  }
}

class _AskDot extends StatelessWidget {
  const _AskDot({required this.color, required this.size, required this.label});

  final Color color;
  final double size;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey('ask-dot-$label'),
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    );
  }
}

class _AskSlash extends StatelessWidget {
  const _AskSlash({
    required this.color,
    required this.size,
    required this.label,
  });

  final Color color;
  final double size;
  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: ValueKey('ask-slash-$label'),
      width: size,
      height: size,
      child: Center(
        child: Transform.rotate(
          angle: -math.pi / 4,
          child: DecoratedBox(
            decoration: BoxDecoration(color: color),
            child: SizedBox(
              width: size * 0.92,
              height: math.max(1.4, size * 0.16),
            ),
          ),
        ),
      ),
    );
  }
}

const _bankerRed = Color(0xFFD52F38);
const _playerBlue = Color(0xFF245ED0);
const _tieGreen = Color(0xFF168A3A);

int _count(List<LobbyRoundResult> results, String key) =>
    results.where((result) => result.key.split('|').contains(key)).length;
