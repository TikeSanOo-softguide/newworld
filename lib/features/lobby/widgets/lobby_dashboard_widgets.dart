import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../core/theme/app_theme.dart';
import '../desk_name.dart';
import '../models/lobby_dashboard_data.dart';
import '../roadmap/roadmap_board.dart';
import '../roadmap/roadmap_metrics.dart';
import '../realtime/desk_betting_clock.dart';

export '../roadmap/roadmap_metrics.dart';

/// Dim wash used only while 洗牌中... is showing. Other desks stay sharp.
const listShuffleBoardColor = Color(0xFF808483);
const listShuffleLineColor = Color(0xFF565A59);

const _lobbyGold = Color(0xFFDDB67A);
const _lobbyReferenceWidth = 480.0;
const _lobbyRoadmapSpacing = RoadmapBoardSpacing(
  marginOverBeadCell: detailBoardMarginOverBeadCell,
  boardGapOverBeadCell: detailBoardGapOverBeadCell,
  sectionGapOverBeadCell: detailSectionGapOverBeadCell,
  beadCellHeightOverWidth: 1.0,
  targetHeightOverWidth: 0.376,
);
const _lobbyTabletRoadmapSpacing = RoadmapBoardSpacing(
  marginOverBeadCell: detailBoardMarginOverBeadCell,
  boardGapOverBeadCell: detailBoardGapOverBeadCell,
  sectionGapOverBeadCell: detailSectionGapOverBeadCell,
  beadCellHeightOverWidth: 0.87,
);

/// Chrome sizes are calibrated to a 480 logical-pixel viewport width.
double lobbyChromeScale(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  if (width <= 0) return 1;
  return (width / _lobbyReferenceWidth).clamp(0.6, 1.35);
}

bool lobbyIsTabletViewport(Size size) =>
    size.width >= 600 && size.height >= 480;

bool lobbyUsesCompactTabletChrome(Size size) =>
    lobbyIsTabletViewport(size) && size.height < 800;

double lobbyTabletSectionWidth({
  required double availableWidth,
  required double viewportHeight,
  required bool compact,
}) {
  const minimumWidth = 232.0;
  final maxWidth = math.max(minimumWidth, availableWidth);

  double requiredHeight(double sectionWidth) {
    final rowWidth = math.max(0.0, sectionWidth - 3);
    final scale = (rowWidth / _lobbyReferenceWidth).clamp(0.6, 1.35);
    final headerHeight = compact ? (48 * scale).clamp(30.0, 54.0) : 50.0;
    final progressHeight = sectionWidth * (6 / 505);
    const bottomMargin = 0.0;
    final boardHeight = _lobbyTabletRoadmapSpacing.height(rowWidth);
    final fullSectionHeight =
        boardHeight + headerHeight + progressHeight + bottomMargin;
    return 3 * fullSectionHeight + headerHeight + progressHeight;
  }

  if (maxWidth <= minimumWidth ||
      requiredHeight(minimumWidth) > viewportHeight) {
    return minimumWidth;
  }
  if (requiredHeight(maxWidth) <= viewportHeight) return maxWidth;

  var low = minimumWidth;
  var high = maxWidth;
  for (var iteration = 0; iteration < 32; iteration++) {
    final midpoint = (low + high) / 2;
    if (requiredHeight(midpoint) <= viewportHeight) {
      low = midpoint;
    } else {
      high = midpoint;
    }
  }
  return low;
}

class LobbyDashboardHeader extends StatelessWidget {
  const LobbyDashboardHeader({
    super.key,
    required this.account,
    required this.balance,
    required this.onMenu,
  });

  final String account;
  final String balance;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final compactTablet = lobbyUsesCompactTabletChrome(size);
    final scale = compactTablet ? 1.0 : lobbyChromeScale(context);
    final headerHeight = compactTablet
        ? 64.0
        : lobbyIsTabletViewport(size)
        ? 96.0
        : (96 * scale).clamp(72.0, 108.0);
    final userStyle = TextStyle(
      color: const Color(0xFFEAE6EC),
      fontSize: compactTablet ? 13 : (13.5 * scale).clamp(11.0, 16.0),
      height: 1.25,
    );
    return Container(
      height: headerHeight,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF040000), Color(0xFF0A0603), Color(0xFF040000)],
        ),
      ),
      padding: compactTablet
          ? const EdgeInsets.fromLTRB(12, 4, 16, 4)
          : EdgeInsets.fromLTRB(15 * scale, 6 * scale, 18 * scale, 6 * scale),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: compactTablet ? 96 : 106 * scale,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '用户：${account.isEmpty ? '会员' : account}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: userStyle,
                ),
                SizedBox(height: 3 * scale),
                Text(
                  '总分：$balance',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: userStyle,
                ),
              ],
            ),
          ),
          SizedBox(width: compactTablet ? 4 : 6 * scale),
          Image.asset(
            AppAssets.logo,
            width: compactTablet ? 44 : 60 * scale,
            height: compactTablet ? 44 : 65 * scale,
            fit: BoxFit.contain,
          ),
          SizedBox(width: compactTablet ? 6 : 8 * scale),
          Text(
            '新世界在线',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: _lobbyGold,
              fontSize: compactTablet ? 26 : 35 * scale,
              fontWeight: FontWeight.w400,
              fontFamilyFallback: const [
                'PingFang SC',
                'Hiragino Sans GB',
                'Microsoft YaHei',
                'Noto Sans SC',
                'sans-serif',
              ],
              height: 1,
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                onPressed: onMenu,
                tooltip: '菜单',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: BoxConstraints(
                  minWidth: compactTablet ? 32 : 40 * scale,
                  minHeight: compactTablet ? 32 : 40 * scale,
                ),
                icon: _MenuMark(
                  size: compactTablet ? 30 : 39 * scale,
                  color: _lobbyGold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuMark extends StatelessWidget {
  const _MenuMark({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final barHeight = (size * 0.165).clamp(3.0, 7.5);
    final gap = size * 0.25;
    return SizedBox(
      width: size * 1.24,
      height: size,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var index = 0; index < 3; index++) ...[
            if (index > 0) SizedBox(height: gap),
            Container(height: barHeight, color: color),
          ],
        ],
      ),
    );
  }
}

class LobbyAnnouncementBanner extends StatefulWidget {
  const LobbyAnnouncementBanner({super.key, required this.text});

  final String? text;

  @override
  State<LobbyAnnouncementBanner> createState() =>
      _LobbyAnnouncementBannerState();
}

class _LobbyAnnouncementBannerState extends State<LobbyAnnouncementBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  /// Member site list marquee: `max(10, length * 0.2 + 5)` seconds.
  static Duration _durationFor(String message) {
    final seconds = math.max(10.0, message.length * 0.2 + 5);
    return Duration(milliseconds: (seconds * 1000).round());
  }

  String get _message =>
      widget.text?.trim().isNotEmpty == true ? widget.text!.trim() : '暂无公告';

  void _syncDuration() {
    final duration = _durationFor(_message);
    if (_controller.duration == duration) return;
    _controller.duration = duration;
    _controller.repeat();
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _durationFor(_message),
    )..repeat();
  }

  @override
  void didUpdateWidget(covariant LobbyAnnouncementBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncDuration();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = size.width;
    final compactTablet = lobbyUsesCompactTabletChrome(size);
    final message = _message;
    final scale = compactTablet ? 1.0 : lobbyChromeScale(context);
    return Container(
      height: compactTablet
          ? 32
          : width >= 480
          ? 64
          : 62,
      margin: compactTablet
          ? const EdgeInsets.fromLTRB(2, 3, 2, 3)
          : EdgeInsets.fromLTRB(2, 7 * scale, 2, 6 * scale),
      padding: EdgeInsets.symmetric(horizontal: 10 * scale),
      decoration: BoxDecoration(
        color: const Color(0xFF100F0A),
        border: Border.all(color: const Color(0xFF766438), width: 1),
      ),
      child: Row(
        children: [
          Icon(
            Icons.campaign,
            color: const Color(0xFFC9A45A),
            size: compactTablet ? 16 : 26 * scale,
          ),
          SizedBox(width: compactTablet ? 5 : 8 * scale),
          Expanded(
            child: ClipRect(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final style = TextStyle(
                    color: Colors.white,
                    fontSize: compactTablet ? 15 : 19 * scale,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  );
                  final textScaler = MediaQuery.textScalerOf(context);
                  final textPainter = TextPainter(
                    text: TextSpan(text: message, style: style),
                    maxLines: 1,
                    textDirection: TextDirection.ltr,
                    textScaler: textScaler,
                  )..layout();
                  final viewport = constraints.maxWidth;
                  final textWidth = textPainter.width;
                  return AnimatedBuilder(
                    animation: _controller,
                    builder: (context, child) {
                      final start = viewport;
                      final end = -textWidth;
                      return Transform.translate(
                        offset: Offset(
                          start + (end - start) * _controller.value,
                          0,
                        ),
                        child: child,
                      );
                    },
                    child: OverflowBox(
                      alignment: Alignment.centerLeft,
                      minWidth: textWidth,
                      maxWidth: textWidth,
                      child: Text(
                        message,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.clip,
                        textScaler: textScaler,
                        style: style,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class LobbyGameCategoryTabs extends StatelessWidget {
  const LobbyGameCategoryTabs({
    super.key,
    required this.categories,
    required this.selectedId,
    required this.onSelected,
  });

  final List<LobbyGameCategory> categories;
  final int selectedId;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = size.width;
    final compactTablet = lobbyUsesCompactTabletChrome(size);
    final scale = compactTablet ? 1.0 : lobbyChromeScale(context);
    final height = compactTablet
        ? 34.0
        : width >= 480
        ? 72.0
        : (54 * scale).clamp(48.0, 54.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        return Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: constraints.maxWidth * 0.8,
            height: height,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 0.5 * scale),
              child: Row(
                children: [
                  Expanded(
                    child: _CategoryTab(
                      label: '全部',
                      selected: selectedId == 0,
                      onTap: () => onSelected(0),
                      isFirst: true,
                      isLast: categories.isEmpty,
                    ),
                  ),
                  for (var index = 0; index < categories.length; index++)
                    Expanded(
                      child: _CategoryTab(
                        key: ValueKey(categories[index].id),
                        label: categories[index].name,
                        selected: selectedId == categories[index].id,
                        onTap: () => onSelected(categories[index].id),
                        isLast: index == categories.length - 1,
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

class _CategoryTab extends StatelessWidget {
  const _CategoryTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.isFirst = false,
    this.isLast = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool isFirst;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = size.width;
    final compactTablet = lobbyUsesCompactTabletChrome(size);
    final scale = compactTablet ? 1.0 : lobbyChromeScale(context);
    final borderRadius = BorderRadius.only(
      topLeft: Radius.circular(isFirst ? 14 : 0),
      topRight: Radius.circular(isLast ? 14 : 0),
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 2.5 * scale),
      child: InkWell(
        borderRadius: borderRadius,
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: selected
                  ? const [Color(0xFF526D7D), Color(0xFF8FA7B3)]
                  : const [Color(0xFF1D3449), Color(0xFF496A80)],
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected
                  ? const Color(0xFFFFFFFF)
                  : const Color(0xFF111111),
              fontSize: compactTablet
                  ? 16
                  : width >= 480
                  ? 24
                  : 20 * scale,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class LobbyGameTableSection extends StatelessWidget {
  const LobbyGameTableSection({
    super.key,
    required this.desk,
    required this.isTrial,
    required this.onEnter,
    this.progressFor,
    this.progressMotion,
  });

  final LobbyDeskDashboardData desk;
  final bool isTrial;
  final VoidCallback onEnter;
  final double Function(int deskId)? progressFor;
  final ValueListenable<bool>? progressMotion;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = MediaQuery.sizeOf(context);
        final tablet = lobbyIsTabletViewport(size);
        final compactTablet = lobbyUsesCompactTabletChrome(size);
        final rowWidth = math.max(0.0, constraints.maxWidth - 3);
        final displayScale = (rowWidth / _lobbyReferenceWidth).clamp(0.6, 1.35);
        final width = constraints.maxWidth;
        final boardSpacing = tablet
            ? _lobbyTabletRoadmapSpacing
            : _lobbyRoadmapSpacing;
        final bottomMargin = tablet ? 0.0 : (4 * displayScale).clamp(4.0, 10.0);
        final headerHeight = tablet
            ? compactTablet
                  ? (48 * displayScale).clamp(30.0, 54.0)
                  : 50.0
            : width >= 480
            ? 54.0
            : (48 * displayScale).clamp(42.0, 54.0);
        final headerFontSize = tablet
            ? compactTablet
                  ? (24 * displayScale).clamp(14.0, 21.0)
                  : 28.0
            : width >= 480
            ? 28.0
            : (24 * displayScale).clamp(16.0, 21.0);
        final progressHeight = width * (6 / 505);
        final beadCellWidth = boardSpacing.beadCellWidth(rowWidth);
        final boardColor = desk.shuffling
            ? listShuffleBoardColor
            : listRoadBoardColor;
        final lineColor = desk.shuffling
            ? listShuffleLineColor
            : listRoadLineColor;
        return GestureDetector(
          onTap: onEnter,
          behavior: HitTestBehavior.opaque,
          child: Container(
            margin: EdgeInsets.only(bottom: bottomMargin),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: headerHeight,
                  padding: EdgeInsets.symmetric(
                    horizontal: (8 * displayScale).clamp(
                      compactTablet ? 4.0 : 8.0,
                      12.0,
                    ),
                  ),
                  decoration: const BoxDecoration(color: Colors.transparent),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: Text(
                          formatDeskDisplayName(
                            gameName: desk.gameName,
                            deskName: desk.name,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: const Color(0xFFE6E2D9),
                            fontSize: headerFontSize,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      for (final statistic in desk.statistics)
                        Expanded(
                          flex: 3,
                          child: _StatisticText(
                            statistic: statistic,
                            scale: displayScale,
                          ),
                        ),
                    ],
                  ),
                ),
                _BettingProgressBar(
                  deskId: desk.id,
                  fallbackProgress: _bettingFill(desk),
                  betting: desk.status == 'betting',
                  height: progressHeight,
                  progressFor: progressFor,
                  progressMotion: progressMotion,
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 3),
                  child: Stack(
                    children: [
                      RoadmapBoard(
                        markerRoad: desk.markerRoad,
                        bigRoad: desk.bigRoad,
                        bigEyeRoad: desk.bigEyeRoad,
                        smallRoad: desk.smallRoad,
                        cockroachRoad: desk.cockroachRoad,
                        secondBigRoad: desk.secondBigRoad,
                        boardColor: boardColor,
                        lineColor: lineColor,
                        spacing: boardSpacing,
                        gridLineWidth: 1,
                        squareRightCells: !tablet,
                      ),
                      if (isTrial || desk.shuffling)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: _ListRoadStamp(
                              shuffling: desk.shuffling,
                              isTrial: isTrial,
                              cellWidth: beadCellWidth / 2,
                            ),
                          ),
                        ),
                    ],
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

class LobbyStateMessage extends StatelessWidget {
  const LobbyStateMessage({
    super.key,
    required this.message,
    this.error = false,
    this.onRetry,
  });

  final String message;
  final bool error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: error ? const Color(0xFFFFB8A8) : CasinoColors.muted,
                fontSize: 14,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('重试'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatisticText extends StatelessWidget {
  const _StatisticText({required this.statistic, required this.scale});

  final LobbyOutcomeStat statistic;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${statistic.label} ${statistic.count}',
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: RichText(
          text: TextSpan(
            style: TextStyle(
              fontSize: (20 * scale).clamp(14.0, 20.0),
              fontWeight: FontWeight.w500,
            ),
            children: [
              TextSpan(
                text: '${statistic.label}:',
                style: const TextStyle(color: Color(0xFFE0E0E0)),
              ),
              TextSpan(
                text: '${statistic.count}',
                style: TextStyle(
                  color: const Color(0xFFE0E0E0),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 试玩中 stays centered over the table. The shuffle label is offset above and
/// to the left, matching the reference's separate loading-label placement.
class _ListRoadStamp extends StatelessWidget {
  const _ListRoadStamp({
    required this.shuffling,
    required this.isTrial,
    required this.cellWidth,
  });

  final bool shuffling;
  final bool isTrial;
  final double cellWidth;

  @override
  Widget build(BuildContext context) {
    final stamp = isTrial ? _TrialWatermark(cellWidth: cellWidth) : null;
    if (!shuffling) return Center(child: stamp);
    final label = _ShufflingLabel(cellWidth: cellWidth);
    if (!isTrial) return Center(child: label);
    return Center(
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          stamp!,
          Transform.translate(
            offset: Offset(-cellWidth * 2.4, -cellWidth * 1.8),
            child: label,
          ),
        ],
      ),
    );
  }
}

class _ShufflingLabel extends StatelessWidget {
  const _ShufflingLabel({required this.cellWidth});

  final double cellWidth;

  @override
  Widget build(BuildContext context) {
    return Text(
      '洗牌中...',
      style: TextStyle(
        color: const Color(0xF2F20300),
        fontSize: (cellWidth * 1.9).clamp(22.0, 38.0),
        fontStyle: FontStyle.italic,
        fontWeight: FontWeight.w800,
        height: 1,
      ),
    );
  }
}

const _trialStampColor = Color(0x9AC44746);

double _bettingFill(LobbyDeskDashboardData desk) {
  return countdownProgress(
    remainingSeconds: desk.remainingSeconds,
    bettingDuration: desk.bettingSeconds,
  );
}

class _BettingProgressBar extends StatefulWidget {
  const _BettingProgressBar({
    required this.deskId,
    required this.fallbackProgress,
    required this.betting,
    required this.height,
    this.progressFor,
    this.progressMotion,
  });

  final int deskId;
  final double fallbackProgress;
  final bool betting;
  final double height;
  final double Function(int deskId)? progressFor;
  final ValueListenable<bool>? progressMotion;

  @override
  State<_BettingProgressBar> createState() => _BettingProgressBarState();
}

class _BettingProgressBarState extends State<_BettingProgressBar>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late double _progress;

  bool get _motionRunning => widget.progressMotion?.value ?? true;

  @override
  void initState() {
    super.initState();
    _progress = _readProgress();
    _ticker = createTicker(_onTick);
    widget.progressMotion?.addListener(_onMotionChanged);
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant _BettingProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.progressMotion != widget.progressMotion) {
      oldWidget.progressMotion?.removeListener(_onMotionChanged);
      widget.progressMotion?.addListener(_onMotionChanged);
    }
    // Snap immediately on desk change, new round, timer correction, or status change.
    _progress = _readProgress();
    _syncTicker();
  }

  @override
  void dispose() {
    widget.progressMotion?.removeListener(_onMotionChanged);
    _ticker.dispose();
    super.dispose();
  }

  void _onMotionChanged() {
    if (!mounted) return;
    if (_motionRunning) {
      setState(() => _progress = _readProgress());
    }
    _syncTicker();
  }

  void _onTick(Duration _) {
    if (!_motionRunning || !widget.betting) {
      _ticker.stop();
      return;
    }
    final next = _readProgress();
    if (next == _progress) {
      if (next <= 0) _ticker.stop();
      return;
    }
    setState(() => _progress = next);
    if (next <= 0) _ticker.stop();
  }

  void _syncTicker() {
    final shouldRun =
        widget.progressFor != null &&
        widget.betting &&
        _motionRunning &&
        _progress > 0;
    if (shouldRun) {
      if (!_ticker.isActive) _ticker.start();
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  double _readProgress() {
    if (!widget.betting) return 0;
    final reader = widget.progressFor;
    if (reader != null) {
      return reader(widget.deskId).clamp(0.0, 1.0).toDouble();
    }
    return widget.fallbackProgress.clamp(0.0, 1.0).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '下注进度',
      child: SizedBox(
        key: const Key('betting-progress'),
        height: widget.height,
        child: ColoredBox(
          color: const Color(0xFF12352C),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: _progress,
            child: ColoredBox(
              key: const Key('betting-progress-fill'),
              color: widget.betting
                  ? const Color(0xFF00E6A7)
                  : const Color(0xFF12352C),
            ),
          ),
        ),
      ),
    );
  }
}

class _TrialWatermark extends StatelessWidget {
  const _TrialWatermark({required this.cellWidth});

  final double cellWidth;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: cellWidth * 1.05,
        vertical: cellWidth * 0.42,
      ),
      decoration: BoxDecoration(
        border: Border.all(
          color: _trialStampColor,
          width: (cellWidth * 0.07).clamp(1.0, 2.2),
        ),
      ),
      child: Text(
        '试玩中',
        style: TextStyle(
          color: _trialStampColor,
          fontSize: (cellWidth * 1.35).clamp(18.0, 30.0),
          fontWeight: FontWeight.w500,
          height: 1,
        ),
      ),
    );
  }
}
