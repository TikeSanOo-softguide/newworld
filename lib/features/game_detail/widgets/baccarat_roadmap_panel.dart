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
const detailTrialStampColor = Color(0xB3F0444B);
const detailCompactBoardMarginOverBeadCell = detailBoardMarginOverBeadCell;
const detailMainMarkerFlex = 34;
const detailMainBigFlex = 66;
const detailBigResultColumns = 13;
const detailMainBoardGapOverWidth = 0.008;
const detailMainMarkerScale = 1.08;

double _detailBoardMarginOverCell(double width) =>
    width < detailCompactWidthBreakpoint
    ? detailCompactBoardMarginOverBeadCell
    : detailBoardMarginOverBeadCell;

RoadmapBoardSpacing _detailRoadmapSpacing(double width) => RoadmapBoardSpacing(
  marginOverBeadCell: _detailBoardMarginOverCell(width),
  boardGapOverBeadCell: detailBoardGapOverBeadCell,
  sectionGapOverBeadCell: detailSectionGapOverBeadCell,
);

/// Height reserved for the roadmap. Page 3 is the tallest once each road has
/// an inner margin and a small gap.
double detailRoadBoardHeight(double width) {
  final marginOverCell = _detailBoardMarginOverCell(width);
  final listPage = _detailRoadmapSpacing(width).height(width);
  final mainMetrics = _detailMainMetrics(width);
  final mainPage = math.max(
    mainMetrics.marker.cardHeight(6),
    mainMetrics.big.cardHeight(6),
  );
  final derived = _DetailBoardMetrics.forRow(
    width,
    columns: detailDerivedColumns * 2,
    boards: 2,
    marginOverCell: marginOverCell,
    gapOverCell: detailSectionGapOverBeadCell,
    marginPerBoard: false,
  );
  final derivedPage =
      derived.margin * 2 + derived.gridHeight(3) * 2 + derived.gap;
  var height = listPage;
  if (mainPage > height) height = mainPage;
  if (derivedPage > height) height = derivedPage;
  return height;
}

double detailRoadFooterHeight(double width) {
  final font = _footerFontSize(width);
  final vertical = font * 0.18;
  return font + vertical * 2 + 1;
}

double _footerFontSize(double width) =>
    (_detailMainMetrics(width).marker.cell * 0.52).clamp(11.0, 20.0);

_DetailMainMetrics _detailMainMetrics(double width) {
  final gap = width * detailMainBoardGapOverWidth;
  final available = math.max(0.0, width - gap);
  final totalFlex = detailMainMarkerFlex + detailMainBigFlex;
  final markerWidth = available * detailMainMarkerFlex / totalFlex;
  final bigWidth = available * detailMainBigFlex / totalFlex;
  final marginOverCell = _detailBoardMarginOverCell(width);
  final marker = _DetailBoardMetrics.forBoard(
    markerWidth,
    columns: detailBeadColumns,
    marginOverCell: marginOverCell,
    heightOverWidth: detailRoadCellHeightOverWidth,
  );
  final big = _DetailBoardMetrics.forBoard(
    bigWidth,
    columns: detailBigColumns,
    marginOverCell: marginOverCell,
  );
  return _DetailMainMetrics(
    marker: marker,
    big: big.copyWith(heightOverWidth: marker.cell / big.cell),
    gap: gap,
  );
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
            : const Duration(seconds: 5));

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
          final font = _footerFontSize(width);
          final compact = width < detailCompactWidthBreakpoint;
          final statusFontSize = compact
              ? (font * 1.7).clamp(16.0, 20.0).toDouble()
              : (font * 1.7).clamp(18.0, 32.0).toDouble();
          final statusVerticalPadding = compact ? font * 1.6 : font * 2.2;
          final pad = font * 0.18;
          final statusText = widget.statusText;
          final statusBand = statusText == null || statusText.isEmpty
              ? null
              : DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      stops: [0.0, 0.22, 0.50, 0.78, 1.0],
                      colors: [
                        Color(0x26262626),
                        Color(0x991E1E1E),
                        Color(0xB31A1A1A),
                        Color(0x991E1E1E),
                        Color(0x26262626),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: statusVerticalPadding,
                      ),
                      child: Text(
                        statusText,
                        textAlign: TextAlign.center,
                        softWrap: true,
                        style: TextStyle(
                          color: detailStatusPhraseInk(statusText),
                          fontSize: statusFontSize,
                          fontWeight: FontWeight.w700,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ),
                );
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                children: [
                  grid,
                  if (statusBand != null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: compact ? 8 : pad * 1.5,
                              ),
                              child: statusBand,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              Container(
                key: const ValueKey('roadmap-statistics-footer'),
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(pad * 2, pad, pad * 2, pad),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: listRoadLineColor)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 62,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          children: [
                            _CountLabel(
                              label: longhu ? '龙' : '庄',
                              count: banker,
                              color: _bankerRed,
                              fontSize: font,
                            ),
                            _CountLabel(
                              label: longhu ? '虎' : '闲',
                              count: player,
                              color: _playerBlue,
                              fontSize: font,
                            ),
                            _CountLabel(
                              label: '和',
                              count: tie,
                              color: _tieGreen,
                              fontSize: font,
                            ),
                            if (!longhu) ...[
                              _CountLabel(
                                label: '庄对',
                                count: bankerPair,
                                color: _bankerRed,
                                fontSize: font,
                              ),
                              _CountLabel(
                                label: '闲对',
                                count: playerPair,
                                color: _playerBlue,
                                fontSize: font,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 38,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Row(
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
                  ],
                ),
              ),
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
    final pageContent = switch (page) {
      0 => _ListStylePage(
        markerRoad: markerRoad,
        bigRoad: bigRoad,
        derivedRoads: derivedRoads,
        guessPulse: guessPulse,
      ),
      1 => _TitledMainPage(
        markerRoad: markerRoad,
        bigRoad: bigRoad,
        guessPulse: guessPulse,
      ),
      _ => _DerivedPage(roads: derivedRoads, guessPulse: guessPulse),
    };
    return GestureDetector(
      key: const ValueKey('roadmap-page'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Stack(
        children: [
          pageContent,
          if (stampWidget != null)
            Positioned.fill(
              child: IgnorePointer(child: Center(child: stampWidget)),
            ),
        ],
      ),
    );
  }
}

class _ListStylePage extends StatelessWidget {
  const _ListStylePage({
    required this.markerRoad,
    required this.bigRoad,
    required this.derivedRoads,
    required this.guessPulse,
  });

  final _Road markerRoad;
  final _Road bigRoad;
  final List<_Road> derivedRoads;
  final double guessPulse;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return RoadmapBoard(
          markerRoad: markerRoad.grid,
          bigRoad: bigRoad.grid,
          bigEyeRoad: derivedRoads[0].grid,
          cockroachRoad: derivedRoads[1].grid,
          smallRoad: derivedRoads[2].grid,
          secondBigRoad: derivedRoads[3].grid,
          spacing: _detailRoadmapSpacing(constraints.maxWidth),
          guessPulse: guessPulse,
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
  });

  final _Road markerRoad;
  final _Road bigRoad;
  final double guessPulse;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final metrics = _detailMainMetrics(constraints.maxWidth);
        final titleSize =
            (math.min(metrics.marker.cell, metrics.big.cell) * 1.25).clamp(
              12.0,
              28.0,
            );
        final height = math.max(
          metrics.marker.cardHeight(6),
          metrics.big.cardHeight(6),
        );
        return SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: detailMainMarkerFlex,
                child: _RoadCard(
                  key: const ValueKey('marker-road'),
                  road: markerRoad,
                  titleSize: titleSize,
                  margin: metrics.marker.margin,
                  heightOverWidth: metrics.marker.heightOverWidth,
                  markerScale: detailMainMarkerScale,
                  guessPulse: guessPulse,
                ),
              ),
              SizedBox(width: metrics.gap),
              Expanded(
                flex: detailMainBigFlex,
                child: _BigRoadCard(
                  key: const ValueKey('big-road'),
                  road: bigRoad,
                  titleSize: titleSize,
                  margin: metrics.big.margin,
                  heightOverWidth: metrics.big.heightOverWidth,
                  markerScale: detailMainMarkerScale,
                  guessPulse: guessPulse,
                ),
              ),
            ],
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
                        gridLineWidth: 1,
                        referenceMarkers: true,
                        markerScale: markerScale,
                        guessPulse: guessPulse,
                      ),
                      RoadmapTitleWatermark(label: road.title, size: titleSize),
                    ],
                  ),
                ),
                SizedBox(
                  width: explanationWidth,
                  child: ColoredBox(
                    key: ValueKey('roadmap-explanation-rail'),
                    color: listRoadBoardColor,
                    child: Center(
                      child: Text(
                        '路\n单\n说\n明',
                        textAlign: TextAlign.start,
                        style: TextStyle(
                          color: const Color(0xFF245ED0),
                          fontSize: (explanationWidth * 0.28).clamp(8.0, 11.0),
                          fontWeight: FontWeight.w500,
                          height: 1.1,
                        ),
                      ),
                    ),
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
  const _DerivedPage({required this.roads, required this.guessPulse});

  final List<_Road> roads;
  final double guessPulse;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final metrics = _DetailBoardMetrics.forRow(
          constraints.maxWidth,
          columns: detailDerivedColumns * 2,
          boards: 2,
          marginOverCell: _detailBoardMarginOverCell(constraints.maxWidth),
          gapOverCell: detailSectionGapOverBeadCell,
          marginPerBoard: false,
        );
        final titleSize = (metrics.cell * listRoadCellHeightOverWidth * 0.9)
            .clamp(11.0, 22.0);
        final cardWidth = metrics.cell * detailDerivedColumns;
        return Padding(
          padding: EdgeInsets.all(metrics.margin),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var index = 0; index < roads.length; index += 2) ...[
                if (index > 0) SizedBox(height: metrics.gap),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final road in roads.skip(index).take(2)) ...[
                      if (road != roads[index]) SizedBox(width: metrics.gap),
                      SizedBox(
                        width: cardWidth,
                        child: _RoadCard(
                          key: ValueKey('road-${road.grid.type.name}'),
                          road: road,
                          titleSize: titleSize,
                          subcellGrid: true,
                          guessPulse: guessPulse,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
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
        final fontSize = (height * 0.22).clamp(24.0, 90.0).toDouble();
        final borderWidth = (fontSize * 0.055).clamp(1.5, 3.0).toDouble();
        return Transform.rotate(
          angle: -0.32,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: fontSize * 0.43,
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
                fontWeight: FontWeight.w700,
                height: 1,
                letterSpacing: fontSize * 0.02,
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

  static _DetailBoardMetrics forBoard(
    double width, {
    required int columns,
    double marginOverCell = detailBoardMarginOverBeadCell,
    double heightOverWidth = listRoadCellHeightOverWidth,
  }) {
    final units = columns + marginOverCell * 2;
    final cell = width <= 0 || units <= 0 ? 0.0 : width / units;
    return _DetailBoardMetrics(
      cell: cell,
      margin: cell * marginOverCell,
      gap: 0,
      heightOverWidth: heightOverWidth,
    );
  }

  static _DetailBoardMetrics forRow(
    double width, {
    required int columns,
    required int boards,
    double marginOverCell = detailBoardMarginOverBeadCell,
    double gapOverCell = detailBoardGapOverBeadCell,
    bool marginPerBoard = true,
  }) {
    final gaps = boards <= 1 ? 0 : boards - 1;
    final marginSpans = marginPerBoard ? boards * 2 : 2;
    final units = columns + gaps * gapOverCell + marginSpans * marginOverCell;
    final cell = width <= 0 || units <= 0 ? 0.0 : width / units;
    return _DetailBoardMetrics(
      cell: cell,
      margin: cell * marginOverCell,
      gap: cell * gapOverCell,
      heightOverWidth: listRoadCellHeightOverWidth,
    );
  }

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
              gridLineWidth: 1,
              referenceMarkers: true,
              markerScale: markerScale,
              subcellGrid: subcellGrid && !fineCells,
              guessPulse: guessPulse,
            ),
            RoadmapTitleWatermark(label: road.title, size: titleSize),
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
      padding: EdgeInsets.only(right: fontSize * 0.36),
      child: Text.rich(
        TextSpan(
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w600,
            height: 1,
          ),
          children: [
            TextSpan(
              text: '$label:',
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
          angle: math.pi / 4,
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
