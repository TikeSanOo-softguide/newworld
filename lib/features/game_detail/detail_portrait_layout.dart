import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'detail_layout_breakpoints.dart';
import 'widgets/baccarat_roadmap_panel.dart';

/// Portrait section heights for the Baccarat / LONGHU detail page.
///
/// Reference stack (top → bottom): video → balance/board/chips → roadmap →
/// footer strip. Heights come from usable-viewport shares measured on the
/// 1080×2400 reference (status and bottom system area excluded). Leftover
/// height is not dumped into the video band.
@immutable
class DetailPortraitLayout {
  const DetailPortraitLayout({
    required this.videoHeight,
    required this.bettingHeight,
    required this.roadmapHeight,
    required this.needsScroll,
  });

  final double videoHeight;
  final double bettingHeight;
  final double roadmapHeight;
  final bool needsScroll;

  double get totalHeight => videoHeight + bettingHeight + roadmapHeight;
}

/// Compact roadmap band: intrinsic boards + boxed footer + tight gutters.
///
/// Uses [detailRoadBoardHeight] (tallest of pages 1–3) so page switches do not
/// clip. The planner may grow the band past this intrinsic height; cells keep
/// the reference height/width.
double detailPortraitRoadmapHeight(double width) {
  final footer = detailRoadFooterHeight(width);
  // Live panel: top gutter plus a slightly larger compact bottom inset.
  final gutter = math.max(4.2, footer * 0.28);
  return detailRoadBoardHeight(width) + footer + gutter;
}

/// Intrinsic roadmap height. Extra band height stays unused rather than
/// stretching cells past the reference ratio.
double detailPortraitMaxRoadmapHeight(double width) {
  return detailPortraitRoadmapHeight(width);
}

/// Preferred roadmap height — at least the intrinsic band, otherwise the
/// usable-viewport share.
double detailPortraitPreferredRoadmapHeight({
  required double width,
  required double usableHeight,
}) {
  final minimum = detailPortraitRoadmapHeight(width);
  if (usableHeight <= 0) return minimum;
  return math.max(minimum, usableHeight * detailPortraitRoadmapShare);
}

/// Width-based video slot height. Header overlays the picture — do not add
/// [detailVideoAnnouncementHeaderHeight].
double detailPortraitVideoHeightForWidth(double width) {
  if (width <= 0) return 0;
  return width / detailVideoLayoutAspect;
}

/// Width-based reference slot. The planner sizes video from usable-height
/// share, not by absorbing leftover into this slot.
double detailPortraitMaxVideoHeightForWidth(double width) {
  return detailPortraitVideoHeightForWidth(width);
}

/// Allocates portrait video / betting / roadmap from usable-viewport shares.
///
/// Preference:
/// 1. Reference shares of usable height (same proportions on pages 1–3)
/// 2. Raise a section only when its share is below the content minimum
/// 3. Take that deficit from video first, then the other flexible section
/// 4. Scroll when even the minima cannot fit
DetailPortraitLayout detailPortraitLayout({
  required double width,
  required double availableHeight,
  double additionalContentHeight = 0,
}) {
  if (!detailIsCompactWidth(width)) {
    final usable = availableHeight.isFinite
        ? math.max(0.0, availableHeight - additionalContentHeight)
        : 0.0;
    if (usable <= 0) {
      return const DetailPortraitLayout(
        videoHeight: 0,
        bettingHeight: 0,
        roadmapHeight: 0,
        needsScroll: true,
      );
    }

    final footerHeight = detailRoadFooterHeight(width);
    final minimumRoadmap = math
        .max(150.0, footerHeight + width * 0.06)
        .clamp(150.0, 260.0)
        .toDouble();
    final targetVideo = usable * detailPortraitVideoShare;
    final targetBetting = usable * detailPortraitBettingShare;
    final targetRoadmap = usable * detailPortraitRoadmapShare;
    final minVideo = math.min(180.0, targetVideo);
    final minBetting = detailMinimumBettingPanelHeight(width);
    final minimumStack = minVideo + minBetting + minimumRoadmap;

    if (usable + 0.5 < minimumStack) {
      return DetailPortraitLayout(
        videoHeight: targetVideo,
        bettingHeight: minBetting,
        roadmapHeight: minimumRoadmap,
        needsScroll: true,
      );
    }

    var videoHeight = targetVideo;
    var bettingHeight = math.max(targetBetting, minBetting);
    var roadmapHeight = math.max(targetRoadmap, minimumRoadmap);
    var overflow = videoHeight + bettingHeight + roadmapHeight - usable;

    if (overflow > 0) {
      final videoRoom = math.max(0.0, videoHeight - minVideo);
      final fromVideo = math.min(overflow, videoRoom);
      videoHeight -= fromVideo;
      overflow -= fromVideo;
    }
    if (overflow > 0 && roadmapHeight > minimumRoadmap) {
      final fromRoad = math.min(overflow, roadmapHeight - minimumRoadmap);
      roadmapHeight -= fromRoad;
      overflow -= fromRoad;
    }
    if (overflow > 0 && bettingHeight > minBetting) {
      final fromBetting = math.min(overflow, bettingHeight - minBetting);
      bettingHeight -= fromBetting;
      overflow -= fromBetting;
    }

    final needsScroll = overflow > 0.5;
    if (!needsScroll) {
      roadmapHeight += math.max(
        0.0,
        usable - (videoHeight + bettingHeight + roadmapHeight),
      );
    }

    return DetailPortraitLayout(
      videoHeight: videoHeight,
      bettingHeight: bettingHeight,
      roadmapHeight: roadmapHeight,
      needsScroll: needsScroll,
    );
  }

  final minRoadmap = detailPortraitRoadmapHeight(width);
  final minBetting = detailMinimumBettingPanelHeight(width);

  final usable = availableHeight.isFinite
      ? math.max(0.0, availableHeight - additionalContentHeight)
      : 0.0;

  final targetVideo = usable * detailPortraitVideoShare;
  final targetBetting = usable * detailPortraitBettingShare;
  final targetRoadmap = usable * detailPortraitRoadmapShare;
  final minVideo = math.min(
    targetVideo,
    math.max(96.0, math.min(width * 0.28, targetVideo)),
  );
  final idealBetting = detailIdealBettingPanelHeight(width);
  final preferredStack = targetVideo + idealBetting + minRoadmap;
  // Short compact phones cannot keep the reference video slot, a usable
  // board, and the square roadmap at once. Scroll instead of crushing video
  // and flattening the board. Tablets stay on the no-scroll path.
  final shortCompactScroll =
      detailIsCompactWidth(width) &&
      usable > 0 &&
      usable + 0.5 < preferredStack &&
      usable < width * 1.85;

  var needsScroll =
      shortCompactScroll ||
      !availableHeight.isFinite ||
      usable <= 0 ||
      usable + 0.5 < minBetting + minRoadmap + minVideo;

  double videoHeight;
  double bettingHeight;
  double roadmapHeight;

  if (shortCompactScroll) {
    videoHeight = targetVideo;
    bettingHeight = idealBetting;
    roadmapHeight = minRoadmap;
  } else if (needsScroll) {
    final roomWithMinRoad = math.max(0.0, usable - minRoadmap);
    videoHeight = math
        .min(targetVideo, math.max(0.0, roomWithMinRoad - minBetting))
        .clamp(0.0, math.max(0.0, usable));
    bettingHeight = minBetting;
    roadmapHeight = math.max(0.0, usable - videoHeight - bettingHeight);
    if (roadmapHeight < minRoadmap * 0.9) {
      roadmapHeight = minRoadmap;
    }
  } else {
    videoHeight = targetVideo;
    bettingHeight = targetBetting;
    roadmapHeight = targetRoadmap;

    if (bettingHeight < minBetting) {
      bettingHeight = minBetting;
    }
    if (roadmapHeight < minRoadmap) {
      roadmapHeight = minRoadmap;
    }

    var overflow = videoHeight + bettingHeight + roadmapHeight - usable;
    if (overflow > 0) {
      final videoRoom = math.max(0.0, videoHeight - minVideo);
      final fromVideo = math.min(overflow, videoRoom);
      videoHeight -= fromVideo;
      overflow -= fromVideo;
    }
    if (overflow > 0 && roadmapHeight > minRoadmap) {
      final fromRoad = math.min(overflow, roadmapHeight - minRoadmap);
      roadmapHeight -= fromRoad;
      overflow -= fromRoad;
    }
    if (overflow > 0 && bettingHeight > minBetting) {
      final fromBet = math.min(overflow, bettingHeight - minBetting);
      bettingHeight -= fromBet;
      overflow -= fromBet;
    }
    if (overflow > 0.5) {
      needsScroll = true;
      videoHeight = math.min(targetVideo, math.max(minVideo, usable * 0.28));
      bettingHeight = minBetting;
      roadmapHeight = math.max(
        minRoadmap,
        usable - videoHeight - bettingHeight,
      );
      if (videoHeight + bettingHeight + roadmapHeight > usable) {
        videoHeight = math.max(0.0, usable - bettingHeight - roadmapHeight);
      }
    } else {
      final leftover = usable - (videoHeight + bettingHeight + roadmapHeight);
      // Do not give leftover to video. Roadmap may occupy the expected band.
      if (leftover > 0) {
        roadmapHeight += leftover;
      }
    }
  }

  return DetailPortraitLayout(
    videoHeight: videoHeight,
    bettingHeight: bettingHeight,
    roadmapHeight: roadmapHeight,
    needsScroll: needsScroll,
  );
}

/// Legacy helper: picture height for a known source aspect. Header overlays
/// the picture, so this is only `width / sourceAspectRatio`.
@visibleForTesting
double detailVideoPanelHeightForAspectRatio(
  double width,
  double sourceAspectRatio,
) {
  if (width <= 0 || sourceAspectRatio <= 0) return 0;
  return width / sourceAspectRatio;
}

@visibleForTesting
double detailRequiredPortraitHeight(double width, double sourceAspectRatio) {
  final layout = detailPortraitLayout(
    width: width,
    // Large stand-in so the planner returns non-scroll ideal heights.
    availableHeight: 4000,
  );
  // Keep the source-aspect overload testable without using it in the page.
  final video = detailVideoPanelHeightForAspectRatio(width, sourceAspectRatio);
  return math.max(video, layout.videoHeight) +
      layout.bettingHeight +
      layout.roadmapHeight;
}

@visibleForTesting
bool detailPortraitNeedsScroll({
  required double availableHeight,
  required double width,
  required double sourceAspectRatio,
  double additionalContentHeight = 0,
}) {
  final layout = detailPortraitLayout(
    width: width,
    availableHeight: availableHeight,
    additionalContentHeight: additionalContentHeight,
  );
  return layout.needsScroll;
}
