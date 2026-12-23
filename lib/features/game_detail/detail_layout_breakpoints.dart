import 'dart:math' as math;

const detailCompactWidthBreakpoint = 600.0;

enum DetailDeviceCategory {
  compactMobile,
  largeMobile,
  smallPortraitTablet,
  standardPortraitTablet,
  largePortraitTablet,
  landscapeTablet,
}

DetailDeviceCategory detailDeviceCategory({
  required double width,
  required double height,
}) {
  if (width > height && width >= 844 && math.min(width, height) >= 600) {
    return DetailDeviceCategory.landscapeTablet;
  }
  if (width < detailCompactWidthBreakpoint) {
    return DetailDeviceCategory.compactMobile;
  }
  if (width < 600 || height < 960) {
    return DetailDeviceCategory.largeMobile;
  }
  if (width < 834) {
    return DetailDeviceCategory.smallPortraitTablet;
  }
  if (width < 1024) {
    return DetailDeviceCategory.standardPortraitTablet;
  }
  return DetailDeviceCategory.largePortraitTablet;
}

bool detailIsTabletViewport({required double width, required double height}) {
  final category = detailDeviceCategory(width: width, height: height);
  return category != DetailDeviceCategory.compactMobile &&
      category != DetailDeviceCategory.largeMobile;
}

double detailVideoAnnouncementHeaderHeight(double width) =>
    width < detailCompactWidthBreakpoint ? 30.0 : 42.0;

/// Reference capture used to normalize portrait section shares.
/// Full frame 1080×2400; status 80; bottom system area 44; usable 2276.
const detailReferenceUsableHeightPx = 2276.0;
const detailReferenceVideoBandPx = 882.0;
const detailReferenceBettingBandPx = 918.0;
const detailReferenceRoadmapBandPx = 476.0;

/// Portrait section shares of the usable viewport (SafeArea height).
const detailPortraitVideoShare =
    detailReferenceVideoBandPx / detailReferenceUsableHeightPx;
const detailPortraitBettingShare =
    detailReferenceBettingBandPx / detailReferenceUsableHeightPx;
const detailPortraitRoadmapShare =
    detailReferenceRoadmapBandPx / detailReferenceUsableHeightPx;

/// Portrait video *container* width ÷ height at the 1080-wide reference
/// (1080 / 882 ≈ 1.224). The planner sizes the slot from usable-height
/// share; this constant remains the width-based fallback.
///
/// Live frames keep their own aspect. Portrait uses cover-fit so the
/// picture fills the slot without stretching. The announcement header
/// overlays the picture, so callers must not add
/// [detailVideoAnnouncementHeaderHeight] on top of the slot height.
const detailVideoLayoutAspect = 1080 / 882;

/// Fallback source aspect (width ÷ height) until decoded dimensions arrive.
const detailVideoSourceAspectFallback = 16 / 9;

/// Decoded stream width ÷ height, or [detailVideoSourceAspectFallback].
double detailVideoSourceAspect({double? width, double? height}) {
  if (width != null && height != null && width > 0 && height > 0) {
    return width / height;
  }
  return detailVideoSourceAspectFallback;
}

/// Betting board outer width ÷ height targets (reference cyan box ≈ 1.91).
const detailBettingBoardTargetAspect = 1.91;
const detailBettingBoardMinAspect = 1.85;
const detailBettingBoardMaxAspect = 1.97;
const detailTabletBettingBoardTargetAspect = 2.7;
const detailTabletBettingBoardMinAspect = 3.3;

/// Absolute cap so wide tablets do not grow an oversized board or starve
/// the video band on short tablet viewports (e.g. 768×1024).
const detailBettingBoardMaxHeight = 300.0;

bool detailIsCompactWidth(double width) => width < detailCompactWidthBreakpoint;

/// Horizontal inset applied around the betting board inside the panel.
double detailBettingBoardInset(double panelWidth) => panelWidth * 0.012;

/// Full width available after the panel's horizontal inset.
double detailBettingBoardOuterWidth(double panelWidth) {
  final inset = detailBettingBoardInset(panelWidth);
  return math.max(0.0, panelWidth - inset * 2);
}

/// Board width used for aspect math. Tablet portrait uses the full panel
/// width; the 591px/300px phone-era cap is not applied to tablets.
double detailBettingBoardContentWidth(double panelWidth) {
  final outer = detailBettingBoardOuterWidth(panelWidth);
  if (!detailIsCompactWidth(panelWidth)) return outer;
  final maxWidthForAspect =
      detailBettingBoardMaxHeight * detailBettingBoardMaxAspect;
  return math.min(outer, maxWidthForAspect);
}

double detailTabletBettingBoardMaxHeight(double panelWidth) {
  if (detailIsCompactWidth(panelWidth)) return detailBettingBoardMaxHeight;
  final contentWidth = detailBettingBoardContentWidth(panelWidth);
  return (contentWidth / detailTabletBettingBoardTargetAspect)
      .clamp(180.0, detailBettingBoardMaxHeight)
      .toDouble();
}

/// Balance strip height used by the betting panel and portrait planner.
///
/// Width-based with clamps so leftover [Expanded] betting height does not
/// stretch the info row on tall tablets or crush it on short phones.
double detailBettingBalanceHeight({
  required double panelWidth,
  required double panelHeight,
  required bool bounded,
}) {
  if (!bounded) return 48.0;
  final compact = detailIsCompactWidth(panelWidth);
  if (compact) {
    // Reference balance strip: 143 / 1080 ≈ 0.132 of width.
    return (panelWidth * 0.132).clamp(46.0, 54.0).toDouble();
  }
  return (panelWidth * 0.094).clamp(56.0, 88.0).toDouble();
}

/// Chip row height used by the betting panel and portrait planner.
double detailBettingChipRowHeight({
  required double panelWidth,
  required double panelHeight,
  required bool bounded,
}) {
  if (!bounded) return 66.0;
  final compact = detailIsCompactWidth(panelWidth);
  if (compact) {
    // Reference chip strip: 167 / 1080 ≈ 0.155 of width.
    return (panelWidth * 0.155).clamp(56.0, 68.0).toDouble();
  }
  return (panelWidth * 0.102).clamp(68.0, 96.0).toDouble();
}

/// Space under the balance strip before the betting board.
double detailBettingBoardGapTop(double panelWidth) =>
    detailIsCompactWidth(panelWidth) ? panelWidth * 0.008 : panelWidth * 0.0182;

/// Leftover betting height placed above the aspect-locked board.
///
/// A 50/50 split sits the reference cyan box about 7px below the design
/// capture. Compact phones keep the smaller of that half-share and the
/// measured balance-to-board gap. Tablets keep the even split.
double detailBettingBoardSlackAbove({
  required double panelWidth,
  required double gapTop,
  required double slack,
}) {
  if (slack <= 0) return 0;
  final half = slack / 2;
  if (!detailIsCompactWidth(panelWidth)) {
    return slack > panelWidth * 0.06 ? half : 0.0;
  }
  final targetAbove = (panelWidth * 0.0234 - gapTop).clamp(0.0, slack);
  return math.min(half, targetAbove).toDouble();
}

/// A narrow lower gutter separates the board from the chip tray on wide layouts.
double detailBettingBoardGapBottom(double panelWidth) =>
    detailIsCompactWidth(panelWidth) ? 0.0 : panelWidth * 0.0143;

/// Ideal / min / max board heights for [contentWidth] before applying the
/// leftover slot from the parent.
({double ideal, double min, double max}) detailBettingBoardHeightRange(
  double contentWidth,
) {
  if (contentWidth <= 0) {
    return (ideal: 0.0, min: 0.0, max: 0.0);
  }
  final tallest = contentWidth / detailBettingBoardMinAspect;
  final flattest = contentWidth / detailBettingBoardMaxAspect;
  final target = contentWidth / detailBettingBoardTargetAspect;
  final panelWidth = contentWidth / (1 - 2 * 0.012);
  if (panelWidth >= detailCompactWidthBreakpoint) {
    final tabletHeight = detailTabletBettingBoardMaxHeight(panelWidth);
    final minimumHeight = math.min(
      tabletHeight,
      contentWidth / detailTabletBettingBoardMinAspect,
    );
    return (ideal: tabletHeight, min: minimumHeight, max: tabletHeight);
  }
  final maxHeight = math.min(tallest, detailBettingBoardMaxHeight);
  final minHeight = math.min(flattest, maxHeight);
  final ideal = target.clamp(minHeight, maxHeight).toDouble();
  return (ideal: ideal, min: minHeight, max: maxHeight);
}

/// Board height that fits [availableHeight] without stretching past the
/// reference aspect window.
double detailBettingBoardHeight({
  required double panelWidth,
  required double availableHeight,
}) {
  final contentWidth = detailBettingBoardContentWidth(panelWidth);
  final range = detailBettingBoardHeightRange(contentWidth);
  if (range.max <= 0) return 0;
  if (!availableHeight.isFinite) return range.ideal;
  if (availableHeight <= 0) return 0;
  if (!detailIsCompactWidth(panelWidth)) {
    return math.min(range.ideal, availableHeight);
  }
  // Prefer the ideal proportion; leftover panel height must not flatten
  // or tallen the board past the 1.91 target.
  if (availableHeight >= range.ideal) {
    return range.ideal;
  }
  if (availableHeight >= range.min) {
    return availableHeight;
  }
  return availableHeight;
}

/// Chrome around the board (balance, gaps, chips) for a planned panel height.
double detailBettingChromeHeight({
  required double panelWidth,
  required double panelHeight,
  required bool bounded,
}) {
  return detailBettingBalanceHeight(
        panelWidth: panelWidth,
        panelHeight: panelHeight,
        bounded: bounded,
      ) +
      detailBettingBoardGapTop(panelWidth) +
      detailBettingBoardGapBottom(panelWidth) +
      detailBettingChipRowHeight(
        panelWidth: panelWidth,
        panelHeight: panelHeight,
        bounded: bounded,
      );
}

/// Portrait betting-panel height that fits an ideal board without relying on
/// leftover [Expanded] space.
double detailIdealBettingPanelHeight(double panelWidth) {
  final range = detailBettingBoardHeightRange(
    detailBettingBoardContentWidth(panelWidth),
  );
  // Seed chrome from the unbounded defaults, then recompute once with the
  // resulting panel height so fractional caps match the live panel.
  var panelHeight =
      44.0 +
      detailBettingBoardGapTop(panelWidth) +
      range.ideal +
      detailBettingBoardGapBottom(panelWidth) +
      58.0;
  for (var i = 0; i < 2; i++) {
    final chrome = detailBettingChromeHeight(
      panelWidth: panelWidth,
      panelHeight: panelHeight,
      bounded: true,
    );
    panelHeight = chrome + range.ideal;
  }
  return panelHeight;
}

double detailMinimumBettingPanelHeight(double panelWidth) {
  final range = detailBettingBoardHeightRange(
    detailBettingBoardContentWidth(panelWidth),
  );
  var panelHeight =
      44.0 +
      detailBettingBoardGapTop(panelWidth) +
      range.min +
      detailBettingBoardGapBottom(panelWidth) +
      58.0;
  for (var i = 0; i < 2; i++) {
    final chrome = detailBettingChromeHeight(
      panelWidth: panelWidth,
      panelHeight: panelHeight,
      bounded: true,
    );
    panelHeight = chrome + range.min;
  }
  return panelHeight;
}
