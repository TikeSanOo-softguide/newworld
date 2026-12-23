import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../camera_playback.dart';
import '../detail_layout_breakpoints.dart';
import '../detail_status_notice.dart';
import 'baccarat_roadmap_panel.dart';
import '../round_badge.dart';
import '../whep_playback.dart';
import 'camera_surface.dart';

class BaccaratVideoPanel extends StatefulWidget {
  const BaccaratVideoPanel({
    super.key,
    required this.deskName,
    this.roundLabel,
    required this.status,
    required this.remainingSeconds,
    this.countdownSeconds = 0,
    this.ticker,
    this.playback = const CameraPlayback.none(),
    this.whep,
    required this.cameraLabel,
    required this.cameraCount,
    this.cameraMenuOpen = false,
    this.cameraOptions = const [],
    this.onSelectCameraOption,
    required this.onBack,
    required this.onSwitchTable,
    required this.onSwitchCamera,
    this.onDismissLimits,
    required this.soundEnabled,
    required this.onSoundChanged,
    this.onToggleLimits,
    this.limitsOpen = false,
    this.limitLines = const [],
    this.onVideoTap,
    this.landscape = false,
    this.cameraSurfaceKey,
    this.trialStamp,
    this.trialStampColor = const Color(0xE6E02028),
    this.statusText,
    this.badgeText,
    this.badgeDetail,
    this.badgeDetailIsNote = false,
    this.badgeOutcomeInk,
    this.onSourceSize,
  });

  final String deskName;
  final String? roundLabel;
  final String status;
  final int remainingSeconds;

  /// Initial betting duration used as the countdown progress denominator.
  final int countdownSeconds;
  final String? ticker;
  final CameraPlayback playback;
  final MemberWhepPlayback? whep;
  final String cameraLabel;
  final int cameraCount;
  final bool cameraMenuOpen;
  final List<String> cameraOptions;
  final ValueChanged<String>? onSelectCameraOption;
  final VoidCallback onBack;
  final VoidCallback onSwitchTable;
  final VoidCallback onSwitchCamera;
  final VoidCallback? onDismissLimits;
  final bool soundEnabled;
  final ValueChanged<bool> onSoundChanged;
  final VoidCallback? onToggleLimits;
  final bool limitsOpen;
  final List<String> limitLines;

  /// Tap on the picture. Portrait enters landscape; landscape returns.
  final VoidCallback? onVideoTap;

  /// Device landscape. The same [CameraSurface] key keeps the player.
  final bool landscape;
  final Key? cameraSurfaceKey;

  /// Trial stamp already decided by the page. Empty for a normal account.
  final String? trialStamp;
  final Color trialStampColor;

  /// The page's current status phrase, shared with the portrait roadmap.
  final String? statusText;

  /// The page's current round outcome, shared with the portrait pill.
  final String? badgeText;

  /// Second line of that pill. Empty when [badgeText] is a single-line host.
  final String? badgeDetail;

  /// White second line. A numeric net is green, except a loss, which is red.
  final bool badgeDetailIsNote;

  /// Betting-board color for [badgeText]. Omitted hosts keep the previous green.
  final Color? badgeOutcomeInk;

  /// Decoded HLS/WHEP frame size when available.
  final ValueChanged<Size>? onSourceSize;

  @override
  State<BaccaratVideoPanel> createState() => _BaccaratVideoPanelState();
}

class _BaccaratVideoPanelState extends State<BaccaratVideoPanel> {
  String? _playbackStatus;
  int _countdownWindow = 0;

  static const TextStyle _headerStyle = TextStyle(
    color: Colors.white,
    fontSize: 16,
    height: 1.2,
    fontWeight: FontWeight.w500,
  );

  @override
  void initState() {
    super.initState();
    _trackCountdown();
  }

  @override
  void didUpdateWidget(covariant BaccaratVideoPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _trackCountdown();
  }

  void _trackCountdown() {
    final counting = widget.status == 'betting' && widget.remainingSeconds > 0;
    if (!counting) {
      _countdownWindow = 0;
      return;
    }
    if (widget.remainingSeconds > _countdownWindow) {
      _countdownWindow = widget.remainingSeconds;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.landscape) return _landscapeVideo();
    final statusLine = _playbackStatus == playbackConnectingText
        ? null
        : _playbackStatus;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 390.0;
        final height = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : width * 0.62;
        final compact = width < detailCompactWidthBreakpoint;
        final headerHeight = detailVideoAnnouncementHeaderHeight(width);
        final headerStyle = _headerStyle.copyWith(
          fontSize: compact ? 12 : _headerStyle.fontSize,
        );
        final deskName = Text(
          widget.deskName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: headerStyle,
        );
        final roundLabel =
            widget.roundLabel == null || widget.roundLabel!.trim().isEmpty
            ? null
            : Text(
                widget.roundLabel!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: headerStyle,
              );
        final railWidth = compact ? 48.0 : 92.0;
        final safeTop = MediaQuery.paddingOf(context).top;
        final limitButtonTop = safeTop + (compact ? headerHeight + 1 : 36);
        final limitButtonHeight = compact ? 20.0 : 31.0;
        final limitButtonWidth = compact
            ? math.max(width * 0.156, 70.0)
            : width * 0.156;
        final limitListWidth = width * 0.44;
        final limitListFontSize = compact
            ? (width * 0.042).clamp(15.0, 17.0).toDouble()
            : (width * 0.03125).clamp(16.0, 24.0).toDouble();
        const limitTapRegionGroup = 'video-limit-selection';
        // Wide tablets can still have a short video band; use compact rail
        // metrics whenever the slot cannot fit large icons without packing.
        final railCompact = compact || height < 300;
        final railScale = height < 210 ? (height / 220).clamp(0.70, 1.0) : 1.0;
        double railBox(double compactSize, double wideSize) =>
            (railCompact ? compactSize : wideSize) * railScale;
        // Relative centers; [_railTops] pins the stack to the video bottom.
        final railCenters = <double>[0.28, 0.42, 0.58, 0.74, 0.90];
        final railSlots = <double>[
          railBox(36, 58),
          railBox(36, 56),
          railBox(48, 84),
          railBox(38, 68),
          railBox(44, 78),
        ];
        final railTops = _railTops(
          videoHeight: height,
          slots: railSlots,
          centers: railCenters,
        );
        // Camera option row centers on the same slot as 切换画面 (index 1).
        const cameraOptionHeight = 28.0;
        final cameraOptionTop =
            (railTops[1] + (railSlots[1] - cameraOptionHeight) / 2)
                .clamp(18.0, math.max(18.0, height - 30.0))
                .toDouble();
        return SizedBox(
          width: constraints.maxWidth.isFinite ? width : null,
          height: height,
          child: ColoredBox(
            color: Colors.black,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _videoPicture(),
                if (statusLine != null)
                  Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? width * 0.12 : 72,
                      ),
                      child: Text(
                        statusLine,
                        key: const ValueKey('video-playback-status'),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFB7C3CE),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                if (widget.onVideoTap != null)
                  Positioned.fill(
                    child: GestureDetector(
                      key: const ValueKey('video-landscape-tap'),
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onVideoTap,
                    ),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: MediaQuery.of(context).padding.top,
                  height: headerHeight,
                  child: Container(
                    key: const ValueKey('video-announcement-header'),
                    color: const Color(0xE6000000),
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 0 : 10,
                      vertical: compact ? 0 : 4,
                    ),
                    child: Row(
                      children: [
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: compact
                                ? width * 0.44
                                : (width * 0.36).clamp(210.0, 360.0),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(child: deskName),
                              if (roundLabel != null) ...[
                                SizedBox(
                                  width: (width * 0.015).clamp(6.0, 14.0),
                                ),
                                Flexible(child: roundLabel),
                              ],
                            ],
                          ),
                        ),
                        SizedBox(width: (width * 0.01).clamp(4.0, 8.0)),
                        Expanded(
                          child: IgnorePointer(
                            ignoring: true,
                            child: _AnnouncementMarquee(
                              key: const ValueKey(
                                'video-announcement-viewport',
                              ),
                              text: widget.ticker,
                              style: headerStyle.copyWith(
                                fontSize: compact ? 12 : headerStyle.fontSize,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 2,
                  top: limitButtonTop,
                  width: limitButtonWidth,
                  height: limitButtonHeight,
                  child: TapRegion(
                    groupId: limitTapRegionGroup,
                    onTapOutside:
                        !widget.limitsOpen || widget.onDismissLimits == null
                        ? null
                        : (_) => widget.onDismissLimits?.call(),
                    child: _LimitButton(
                      onPressed: widget.onToggleLimits,
                      compact: compact,
                    ),
                  ),
                ),
                if (widget.cameraMenuOpen && widget.cameraOptions.isNotEmpty)
                  Positioned(
                    left: 4,
                    right: compact ? railWidth + 8 : 98,
                    top: cameraOptionTop,
                    height: cameraOptionHeight,
                    child: _CameraOptionRow(
                      options: widget.cameraOptions,
                      onSelected: widget.onSelectCameraOption,
                    ),
                  ),
                if (widget.limitsOpen)
                  Positioned(
                    left: 0,
                    top: limitButtonTop + limitButtonHeight,
                    width: limitListWidth,
                    child: TapRegion(
                      groupId: limitTapRegionGroup,
                      child: _LimitList(
                        lines: widget.limitLines,
                        fontSize: limitListFontSize,
                        verticalPadding: compact ? 6 : 8,
                      ),
                    ),
                  ),
                Positioned(
                  right: 8,
                  top: 0,
                  bottom: 0,
                  width: railWidth,
                  child: Builder(
                    builder: (context) {
                      // Wide tablets can still have a short video band; use the
                      // compact rail metrics whenever the slot cannot fit the
                      // large icons without packing into the bottom edge.
                      final railCompact = compact || height < 300;
                      // Scale control boxes down on very short bands so five
                      // targets still fit without overlapping or clipping.
                      final railScale = height < 210
                          ? (height / 220).clamp(0.70, 1.0)
                          : 1.0;
                      double box(double compactSize, double wideSize) =>
                          (railCompact ? compactSize : wideSize) * railScale;
                      // Relative spacing; [_railTops] pins the stack to the
                      // bottom of the video band (切换台桌 near the felt edge).
                      final slots =
                          <({double center, double slot, Widget child})>[
                            (
                              center: 0.28,
                              slot: box(36, 58),
                              child: _RailTap(
                                label: '返回',
                                onPressed: widget.onBack,
                                child: SizedBox(
                                  key: const ValueKey('video-rail-back'),
                                  width: box(36, 60),
                                  height: box(32, 48),
                                  child: CustomPaint(
                                    painter: _ReturnArrowPainter(),
                                  ),
                                ),
                              ),
                            ),
                            (
                              center: 0.42,
                              slot: box(36, 56),
                              child: _CameraSwapButton(
                                label: widget.cameraCount > 1
                                    ? widget.cameraLabel
                                    : '切换画面',
                                compact: railCompact,
                                onPressed: widget.onSwitchCamera,
                              ),
                            ),
                            (
                              center: 0.58,
                              slot: box(48, 84),
                              child: _StatusOrb(
                                label: _statusText,
                                countdown: _greenNumber,
                                progress: _ringProgress,
                                compact: railCompact,
                              ),
                            ),
                            (
                              center: 0.74,
                              slot: box(38, 68),
                              child: _RailTap(
                                label: '声音',
                                onPressed: () =>
                                    widget.onSoundChanged(!widget.soundEnabled),
                                child: SizedBox(
                                  key: const ValueKey('video-rail-speaker'),
                                  width: box(40, 64),
                                  height: box(36, 58),
                                  child: CustomPaint(
                                    painter: _SpeakerPainter(
                                      muted: !widget.soundEnabled,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            (
                              center: 0.90,
                              slot: box(44, 78),
                              child: _TableSwitchButton(
                                compact: railCompact,
                                onPressed: widget.onSwitchTable,
                              ),
                            ),
                          ];
                      final tops = _railTops(
                        videoHeight: height,
                        slots: [for (final s in slots) s.slot],
                        centers: [for (final s in slots) s.center],
                      );
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          for (var i = 0; i < slots.length; i++)
                            Positioned(
                              top: tops[i],
                              left: 0,
                              right: 0,
                              height: slots[i].slot,
                              child: Center(child: slots[i].child),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Existing method signature follows

  bool get _greenNumber =>
      widget.status == 'betting' && widget.remainingSeconds > 0;

  double get _ringProgress {
    if (!_greenNumber) return 0;
    final total = widget.countdownSeconds > 0
        ? widget.countdownSeconds
        : _countdownWindow;
    if (total <= 0) return 0;
    return (widget.remainingSeconds / total).clamp(0.0, 1.0);
  }

  String get _statusText {
    if (widget.status == 'betting') return '${widget.remainingSeconds}';
    if (widget.status == 'dealing') return '停止';
    if (widget.status == 'finished' ||
        widget.status == 'active' ||
        widget.status.isEmpty) {
      return '等待';
    }
    return widget.status;
  }

  Widget _videoPicture() {
    return CameraSurface(
      key: widget.cameraSurfaceKey,
      playback: widget.playback,
      whep: widget.whep,
      soundEnabled: widget.soundEnabled,
      onSourceSize: widget.onSourceSize,
      fit: widget.landscape ? BoxFit.contain : BoxFit.cover,
      onStatus: (line) {
        if (!mounted || _playbackStatus == line) return;
        setState(() => _playbackStatus = line);
      },
    );
  }

  /// The current picture, plus the page's trial stamp and status phrase.
  /// A tap anywhere on the picture returns to the betting page.
  Widget _landscapeVideo() {
    final stamp = widget.trialStamp;
    final phrase = widget.statusText;
    final badge = widget.badgeText;
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _videoPicture(),
          if (stamp != null && stamp.isNotEmpty)
            Align(
              alignment: const Alignment(0, 0.58),
              child: IgnorePointer(
                child: _LandscapeTrialStamp(
                  stamp: stamp,
                  color: widget.trialStampColor,
                ),
              ),
            ),
          if (badge != null && badge.isNotEmpty)
            Align(
              alignment: const Alignment(0, 0.28),
              child: IgnorePointer(
                child: _LandscapeRoundBadge(
                  text: badge,
                  detail: widget.badgeDetail,
                  detailIsNote: widget.badgeDetailIsNote,
                  outcomeInk: widget.badgeOutcomeInk,
                ),
              ),
            ),
          if (phrase != null && phrase.isNotEmpty)
            Align(
              alignment: const Alignment(0, 0.72),
              child: IgnorePointer(child: _LandscapeStatusNotice(text: phrase)),
            ),
          if (widget.onVideoTap != null)
            Positioned.fill(
              child: GestureDetector(
                key: const ValueKey('video-landscape-tap'),
                behavior: HitTestBehavior.opaque,
                onTap: widget.onVideoTap,
              ),
            ),
        ],
      ),
    );
  }
}

/// Same red tilted stamp the portrait roadmap draws for a trial account.
class _LandscapeTrialStamp extends StatelessWidget {
  const _LandscapeTrialStamp({required this.stamp, required this.color});

  final String stamp;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final fontSize = (MediaQuery.sizeOf(context).shortestSide * 0.09).clamp(
      22.0,
      40.0,
    );
    return Transform.rotate(
      angle: -0.26,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: fontSize * 0.45,
          vertical: fontSize * 0.08,
        ),
        decoration: BoxDecoration(border: Border.all(color: color, width: 1.5)),
        child: Text(
          stamp,
          style: TextStyle(
            color: color,
            fontSize: fontSize,
            fontWeight: FontWeight.w500,
            height: 1,
            letterSpacing: 2,
          ),
        ),
      ),
    );
  }
}

/// The portrait roadmap phrase, drawn across the landscape picture.
class _LandscapeStatusNotice extends StatelessWidget {
  const _LandscapeStatusNotice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final metrics = detailRoadStatusNoticeMetrics(
      MediaQuery.sizeOf(context).shortestSide,
    );
    return DetailStatusNoticeBand(
      text: text,
      fontSize: metrics.fontSize,
      horizontalPadding: metrics.horizontalPadding,
      verticalPadding: metrics.verticalPadding,
    );
  }
}

/// Same dark result pill the portrait board draws for the round badge.
class _LandscapeRoundBadge extends StatelessWidget {
  const _LandscapeRoundBadge({
    required this.text,
    this.detail,
    this.detailIsNote = false,
    this.outcomeInk,
  });

  final String text;
  final String? detail;
  final bool detailIsNote;
  final Color? outcomeInk;

  @override
  Widget build(BuildContext context) {
    final line = TextStyle(
      color: outcomeInk ?? roundNetPositiveInk,
      fontSize: 22,
      fontWeight: FontWeight.w800,
      height: 1.1,
    );
    final second = detail;
    return DecoratedBox(
      key: const ValueKey('current-desk-result-pill'),
      decoration: BoxDecoration(
        color: const Color(0xE6222222),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: second == null || second.isEmpty
            ? Text(text, style: line)
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(text, style: line),
                  const SizedBox(height: 2),
                  Text(
                    second,
                    style: line.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: roundResultDetailInk(
                        detail: second,
                        detailIsNote: detailIsNote,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Ideal tops from [centers], then push apart so slots never overlap on short
/// video bands. Pins the stack to the bottom of the video when space allows.
List<double> _railTops({
  required double videoHeight,
  required List<double> slots,
  required List<double> centers,
}) {
  const minGap = 2.0;
  const topInset = 8.0;
  const bottomInset = 6.0;
  final tops = <double>[
    for (var i = 0; i < slots.length; i++)
      (videoHeight * centers[i] - slots[i] / 2)
          .clamp(
            topInset,
            math.max(topInset, videoHeight - slots[i] - bottomInset),
          )
          .toDouble(),
  ];
  for (var i = 1; i < tops.length; i++) {
    final minTop = tops[i - 1] + slots[i - 1] + minGap;
    if (tops[i] < minTop) tops[i] = minTop;
  }
  final targetBottom = videoHeight - bottomInset;
  final lastBottom = tops.last + slots.last;
  if (lastBottom > targetBottom) {
    // Overflow: shift the whole stack up.
    final shift = lastBottom - targetBottom;
    for (var i = 0; i < tops.length; i++) {
      tops[i] = math.max(topInset, tops[i] - shift);
    }
    for (var i = 1; i < tops.length; i++) {
      final minTop = tops[i - 1] + slots[i - 1] + minGap;
      if (tops[i] < minTop) tops[i] = minTop;
    }
  } else if (lastBottom < targetBottom) {
    // Slack: pin 切换台桌 to the bottom edge of the video.
    final shift = targetBottom - lastBottom;
    for (var i = 0; i < tops.length; i++) {
      tops[i] += shift;
    }
  }
  return tops;
}

class _AnnouncementMarquee extends StatefulWidget {
  const _AnnouncementMarquee({
    super.key,
    required this.text,
    required this.style,
  });

  final String? text;
  final TextStyle style;

  @override
  State<_AnnouncementMarquee> createState() => _AnnouncementMarqueeState();
}

class _AnnouncementMarqueeState extends State<_AnnouncementMarquee>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  /// Member site marquee: `max(10, length * 0.2 + 5)` seconds.
  static Duration _durationFor(String? text) {
    final length = text?.trim().length ?? 0;
    final seconds = math.max(10.0, length * 0.2 + 5);
    return Duration(milliseconds: (seconds * 1000).round());
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _durationFor(widget.text),
    )..repeat();
  }

  @override
  void didUpdateWidget(covariant _AnnouncementMarquee oldWidget) {
    super.didUpdateWidget(oldWidget);
    final duration = _durationFor(widget.text);
    if (_controller.duration != duration) {
      _controller.duration = duration;
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.text?.trim() ?? '';
    if (message.isEmpty) return const SizedBox.expand();
    final painter = TextPainter(
      text: TextSpan(text: message, style: widget.style),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final textWidth = painter.width + 4;
    return ClipRect(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewport = constraints.maxWidth;
          return AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final start = viewport;
              final end = -textWidth;
              return Transform.translate(
                offset: Offset(start + (end - start) * _controller.value, 0),
                child: child,
              );
            },
            child: OverflowBox(
              alignment: Alignment.centerLeft,
              minWidth: 0,
              maxWidth: double.infinity,
              child: Text(message, maxLines: 1, style: widget.style),
            ),
          );
        },
      ),
    );
  }
}

class _LimitButton extends StatelessWidget {
  const _LimitButton({required this.onPressed, required this.compact});

  final VoidCallback? onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF3BE83),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      child: InkWell(
        onTap: onPressed,
        child: Center(
          child: Text(
            '限红[滑动]',
            style: TextStyle(
              color: Color(0xFF3E2A12),
              fontSize: compact ? 13 : 14,
              height: 1.1,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
            ),
          ),
        ),
      ),
    );
  }
}

class _LimitList extends StatelessWidget {
  const _LimitList({
    required this.lines,
    required this.fontSize,
    required this.verticalPadding,
  });

  final List<String> lines;
  final double fontSize;
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    final rows = lines.isEmpty ? const ['限红以服务器设置为准'] : lines;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: verticalPadding),
      color: const Color(0x99000000),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final line in rows)
            Text(
              line,
              softWrap: true,
              style: TextStyle(
                color: Colors.white,
                fontSize: fontSize,
                height: 1.15,
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusOrb extends StatelessWidget {
  const _StatusOrb({
    required this.label,
    required this.countdown,
    required this.progress,
    required this.compact,
  });

  final String label;
  final bool countdown;
  final double progress;
  final bool compact;

  static const _green = Color(0xFF3DDC6A);
  static const _red = Color(0xFFE34242);

  @override
  Widget build(BuildContext context) {
    final number = int.tryParse(label) != null;
    final size = compact ? 44.0 : 80.0;
    final stroke = compact ? 2.0 : 3.5;
    return SizedBox(
      key: ValueKey(countdown ? 'video-countdown' : 'video-status'),
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Padding(
            padding: EdgeInsets.all(stroke),
            child: const DecoratedBox(
              decoration: BoxDecoration(
                color: detailStatusNoticeBackgroundColor,
                shape: BoxShape.circle,
              ),
            ),
          ),
          CustomPaint(
            painter: countdown
                ? _CountdownArcPainter(
                    progress: progress,
                    color: _green,
                    strokeWidth: stroke,
                  )
                : _StatusRingPainter(color: _red, strokeWidth: stroke),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: compact
                      ? (number ? 17 : (label.length > 2 ? 12 : 14))
                      : (number ? 28 : (label.length > 2 ? 18 : 22)),
                  fontWeight: FontWeight.w700,
                  height: 1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CountdownArcPainter extends CustomPainter {
  const _CountdownArcPainter({
    required this.progress,
    required this.color,
    this.strokeWidth = 3.5,
  });

  final double progress;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = strokeWidth;
    final rect = Offset.zero & size;
    final sweep = -2 * math.pi * progress.clamp(0.0, 1.0);
    if (sweep == 0) return;
    canvas.drawArc(
      rect.deflate(stroke),
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _CountdownArcPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

class _StatusRingPainter extends CustomPainter {
  const _StatusRingPainter({required this.color, this.strokeWidth = 3.5});

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = strokeWidth;
    final rect = (Offset.zero & size).deflate(stroke);
    canvas.drawArc(
      rect,
      0,
      2 * math.pi,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _StatusRingPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
  }
}

class _TableSwitchButton extends StatelessWidget {
  const _TableSwitchButton({required this.onPressed, required this.compact});

  final VoidCallback onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return _RailTap(
      label: '切换台桌',
      onPressed: onPressed,
      child: SizedBox(
        key: const ValueKey('video-rail-table-switch'),
        width: compact ? 40 : 72,
        height: compact ? 40 : 72,
        child: Padding(
          padding: EdgeInsets.all(compact ? 2 : 4),
          child: CustomPaint(
            painter: const _CycleArrowPainter(),
            child: Center(
              child: Text(
                '切换\n台桌',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: compact ? 10.5 : 17,
                  height: 1.05,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CameraOptionRow extends StatelessWidget {
  const _CameraOptionRow({required this.options, required this.onSelected});

  final List<String> options;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = options.length;
        if (count == 0) return const SizedBox.shrink();

        const gap = 5.0;
        final totalGaps = gap * (count - 1);
        final available = constraints.maxWidth - totalGaps;
        final maxBtnWidth = count <= 4 ? 64.0 : 58.0;
        final btnWidth = (available / count).clamp(40.0, maxBtnWidth);

        return Align(
          alignment: Alignment.centerRight,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < count; i++) ...[
                if (i > 0) const SizedBox(width: gap),
                _CameraOptionButton(
                  label: options[i],
                  width: btnWidth,
                  onPressed: onSelected == null
                      ? null
                      : () => onSelected!(options[i]),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _CameraOptionButton extends StatelessWidget {
  const _CameraOptionButton({
    required this.label,
    required this.width,
    required this.onPressed,
  });

  final String label;
  final double width;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: 28.0,
      child: Material(
        color: const Color(0xA68FCB6A),
        borderRadius: BorderRadius.circular(4),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(4),
          child: Center(
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                height: 1.0,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}

class _CameraSwapButton extends StatelessWidget {
  const _CameraSwapButton({
    required this.label,
    required this.compact,
    required this.onPressed,
  });

  final String label;
  final bool compact;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return _RailTap(
      label: label,
      onPressed: onPressed,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: detailStatusNoticeBackgroundColor,
          borderRadius: BorderRadius.circular(24),
        ),
        child: SizedBox(
          key: const ValueKey('video-rail-camera-swap'),
          width: compact ? 48 : 88,
          height: compact ? 34 : 50,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CustomPaint(
                size: Size(compact ? 36 : 60, compact ? 8 : 12),
                painter: const _FlatArrowPainter(pointsRight: true),
              ),
              SizedBox(height: compact ? 2 : 4),
              CustomPaint(
                size: Size(compact ? 36 : 60, compact ? 8 : 12),
                painter: const _FlatArrowPainter(pointsRight: false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RailTap extends StatelessWidget {
  const _RailTap({
    required this.label,
    required this.onPressed,
    required this.child,
  });

  final String label;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: InkWell(onTap: onPressed, child: child),
    );
  }
}

class _ReturnArrowPainter extends CustomPainter {
  const _ReturnArrowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.min(w, h) * 0.10
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.34, h * 0.24)
        ..lineTo(w * 0.68, h * 0.24)
        ..quadraticBezierTo(w * 0.90, h * 0.24, w * 0.90, h * 0.46)
        ..lineTo(w * 0.90, h * 0.56)
        ..quadraticBezierTo(w * 0.90, h * 0.78, w * 0.66, h * 0.78)
        ..lineTo(w * 0.18, h * 0.78),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.08, h * 0.24)
        ..lineTo(w * 0.42, h * 0.04)
        ..lineTo(w * 0.42, h * 0.44)
        ..close(),
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _FlatArrowPainter extends CustomPainter {
  const _FlatArrowPainter({required this.pointsRight});

  final bool pointsRight;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white;
    final y = size.height / 2;
    final head = size.height * 0.95;
    final thick = size.height * 0.38;
    if (pointsRight) {
      canvas.drawRect(
        Rect.fromLTWH(0, y - thick / 2, size.width - head, thick),
        paint,
      );
      canvas.drawPath(
        Path()
          ..moveTo(size.width - head, y - head * 0.72)
          ..lineTo(size.width, y)
          ..lineTo(size.width - head, y + head * 0.72)
          ..close(),
        paint,
      );
    } else {
      canvas.drawRect(
        Rect.fromLTWH(head, y - thick / 2, size.width - head, thick),
        paint,
      );
      canvas.drawPath(
        Path()
          ..moveTo(head, y - head * 0.72)
          ..lineTo(0, y)
          ..lineTo(head, y + head * 0.72)
          ..close(),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FlatArrowPainter oldDelegate) {
    return oldDelegate.pointsRight != pointsRight;
  }
}

class _CycleArrowPainter extends CustomPainter {
  const _CycleArrowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 2.4;
    final rect = Rect.fromCircle(center: center, radius: radius);
    const sweep = 2.35;
    canvas.drawArc(rect, -2.55, sweep, false, paint);
    canvas.drawArc(rect, 0.59, sweep, false, paint);
    _head(canvas, center, radius, -2.55 + sweep, clockwise: true);
    _head(canvas, center, radius, 0.59 + sweep, clockwise: true);
  }

  void _head(
    Canvas canvas,
    Offset center,
    double radius,
    double angle, {
    required bool clockwise,
  }) {
    final tip = center + Offset(math.cos(angle), math.sin(angle)) * radius;
    final tangent = clockwise ? angle + math.pi / 2 : angle - math.pi / 2;
    const length = 7.0;
    final base = tip - Offset(math.cos(tangent), math.sin(tangent)) * length;
    final normal = Offset(-math.sin(tangent), math.cos(tangent)) * 3.6;
    canvas.drawPath(
      Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(base.dx + normal.dx, base.dy + normal.dy)
        ..lineTo(base.dx - normal.dx, base.dy - normal.dy)
        ..close(),
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SpeakerPainter extends CustomPainter {
  const _SpeakerPainter({required this.muted});

  final bool muted;

  static const _orange = Color(0xFFFF8A2B);

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = _orange;
    final w = size.width;
    final h = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.18, h * 0.38)
        ..lineTo(w * 0.34, h * 0.38)
        ..lineTo(w * 0.52, h * 0.22)
        ..lineTo(w * 0.52, h * 0.78)
        ..lineTo(w * 0.34, h * 0.62)
        ..lineTo(w * 0.18, h * 0.62)
        ..close(),
      fill,
    );
    if (muted) {
      final x = Paint()
        ..color = Colors.white
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(w * 0.60, h * 0.34),
        Offset(w * 0.86, h * 0.66),
        x,
      );
      canvas.drawLine(
        Offset(w * 0.86, h * 0.34),
        Offset(w * 0.60, h * 0.66),
        x,
      );
      return;
    }
    final wave = Paint()
      ..color = _orange
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (final scale in [0.62, 0.82]) {
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(w * 0.50, h * 0.50),
          width: w * scale,
          height: h * scale,
        ),
        -0.9,
        1.8,
        false,
        wave,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpeakerPainter oldDelegate) {
    return oldDelegate.muted != muted;
  }
}
