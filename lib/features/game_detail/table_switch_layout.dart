import 'dart:math' as math;

import '../lobby/roadmap/roadmap_metrics.dart';

/// How many complete desk cards must fit in the Table Switch Panel's
/// initial list viewport, plus one extra desk header (with result columns).
const tableSwitchVisibleCompleteTables = 4;

/// Reference proportions from the 505-wide panel artboard.
/// Desk header is taller than the old 40/505 so title + 庄/闲/和 match reference.
const tableSwitchHeaderOverWidth = 52 / 505;
const tableSwitchTabletHeaderOverWidth = 44 / 505;
const tableSwitchTabletPanelWidthBreakpoint = 480.0;
const tableSwitchBarOverWidth = 6 / 505;
const tableSwitchRoadMarginOverWidth = 5 / 505;

/// Expected table-switch boards use square bead / big-road cells.
const tableSwitchRoadCellAspect = 1.0;
const tableSwitchBeadColumns = 6;
const tableSwitchBigColumns = 13;

/// Category tab strip height over panel width.
const tableSwitchTabOverWidth = 62 / 505;

/// Black gap between desk cards (~2px on phones).
const tableSwitchGapOverWidth = 2 / 505;

double tableSwitchTabHeight(double panelWidth) =>
    panelWidth * tableSwitchTabOverWidth;

double tableSwitchGap(double panelWidth) =>
    math.max(1.0, panelWidth * tableSwitchGapOverWidth);

/// Natural (width-driven) roadmap height before viewport fitting.
double tableSwitchNaturalRoadmapHeight(double panelWidth) {
  final outerMargin = panelWidth * tableSwitchRoadMarginOverWidth;
  final innerWidth = math.max(0.0, panelWidth - outerMargin * 2);
  final units =
      tableSwitchBeadColumns + tableSwitchBigColumns + listRoadGapOverBeadCell;
  final cell = innerWidth / units;
  final gridHeight = cell * tableSwitchRoadCellAspect * beadPlateRows;
  return gridHeight + outerMargin * 2;
}

/// Layout metrics for one desk row inside the Table Switch Panel list.
class TableSwitchListLayout {
  const TableSwitchListLayout({
    required this.panelWidth,
    required this.listViewportHeight,
    required this.headerHeight,
    required this.barHeight,
    required this.sectionGap,
    required this.boardInset,
    required this.cardHeight,
    required this.roadmapHeight,
    required this.naturalRoadmapHeight,
  });

  final double panelWidth;
  final double listViewportHeight;

  /// Desk title row (name + 庄/闲/和) — also the 5th-desk peek height.
  final double headerHeight;
  final double barHeight;

  /// Black gap after each full card (between card N and card N+1).
  final double sectionGap;

  /// Kept at 0 — white roadmap sits flush under the progress bar.
  final double boardInset;

  /// Full desk card height (header + bar + roadmap), excluding gap.
  final double cardHeight;

  /// White roadmap board height derived from [cardHeight].
  final double roadmapHeight;
  final double naturalRoadmapHeight;

  /// One list item: full card + trailing gap.
  double get sectionHeight => cardHeight + sectionGap;

  /// Height of 4 full cards + 4 gaps + the 5th desk header.
  double get initialContentHeight =>
      tableSwitchVisibleCompleteTables * cardHeight +
      tableSwitchVisibleCompleteTables * sectionGap +
      headerHeight;

  bool get fitsInitialVisibility =>
      listViewportHeight <= 0 ||
      (initialContentHeight - listViewportHeight).abs() <= 1.0 ||
      initialContentHeight <= listViewportHeight + 0.5;

  double get roadScale =>
      naturalRoadmapHeight <= 0 ? 1.0 : roadmapHeight / naturalRoadmapHeight;
}

/// Viewport-driven Table Switch list metrics (not Lobby sizing).
///
/// ```
/// cardHeight = (scrollViewportHeight - headerHeight - 4 * gap) / 4
/// ```
/// so cards 1–4 each occupy [cardHeight], and card 5's header sits at the
/// bottom edge of the initial viewport.
///
/// Tall lists keep the reference header / bar / gap and grow the roadmap
/// board. Short lists scale those proportions together so 4 cards + the
/// 5th header still fit.
TableSwitchListLayout tableSwitchListLayout({
  required double panelWidth,
  required double listViewportHeight,
}) {
  final naturalRoad = tableSwitchNaturalRoadmapHeight(panelWidth);
  var gap = tableSwitchGap(panelWidth);
  const boardInset = 0.0;
  final headerOverWidth = panelWidth >= tableSwitchTabletPanelWidthBreakpoint
      ? tableSwitchTabletHeaderOverWidth
      : tableSwitchHeaderOverWidth;
  var headerHeight = math.max(1.0, panelWidth * headerOverWidth);
  var barHeight = math.max(1.0, panelWidth * tableSwitchBarOverWidth);

  final viewport = math.max(0.0, listViewportHeight);
  final naturalCard = headerHeight + barHeight + naturalRoad;
  final needed =
      tableSwitchVisibleCompleteTables * (naturalCard + gap) + headerHeight;

  if (viewport > 0 && needed > viewport && needed > 0) {
    final scale = viewport / needed;
    headerHeight = math.max(1.0, headerHeight * scale);
    barHeight = math.max(1.0, barHeight * scale);
    gap = math.max(0.5, gap * scale);
  }

  var cardHeight = viewport <= 0
      ? math.max(1.0, naturalCard)
      : (viewport - headerHeight - 4 * gap) / 4;

  // Keep a sliver of board so the card column cannot overflow.
  final minCard = headerHeight + barHeight + 1.0;
  if (cardHeight < minCard && viewport > 0) {
    final chrome = headerHeight + barHeight;
    if (chrome > 0) {
      final scale = math.max(0.2, (cardHeight - 1.0) / chrome);
      headerHeight = math.max(1.0, headerHeight * scale);
      barHeight = math.max(1.0, barHeight * scale);
    }
    cardHeight = (viewport - headerHeight - 4 * gap) / 4;
  }

  cardHeight = math.max(1.0, cardHeight);
  final roadmapHeight = math.max(1.0, cardHeight - headerHeight - barHeight);

  return TableSwitchListLayout(
    panelWidth: panelWidth,
    listViewportHeight: listViewportHeight,
    headerHeight: headerHeight,
    barHeight: barHeight,
    sectionGap: gap,
    boardInset: boardInset,
    cardHeight: cardHeight,
    roadmapHeight: roadmapHeight,
    naturalRoadmapHeight: naturalRoad,
  );
}
