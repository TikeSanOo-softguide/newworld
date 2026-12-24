import 'package:flutter/material.dart';

import 'roadmap_metrics.dart';
import 'roadmap_models.dart';
import 'roadmap_painter.dart';

/// Bead plate plus the four roads stacked beside it.
///
/// The list card and detail page 1 both use this board, so the cell size,
/// gap, and column counts cannot drift apart.
class RoadmapBoard extends StatelessWidget {
  const RoadmapBoard({
    super.key,
    required this.markerRoad,
    required this.bigRoad,
    required this.bigEyeRoad,
    required this.smallRoad,
    required this.cockroachRoad,
    required this.secondBigRoad,
    this.boardColor = listRoadBoardColor,
    this.lineColor = listRoadLineColor,
    this.spacing = RoadmapBoardSpacing.detail,
    this.trailingOverlay,
    this.guessPulse = 0,
    this.gridLineWidth = 0.8,
    this.ovalMarkers = false,
    this.squareRightCells = false,
  });

  final RoadmapGrid markerRoad;
  final RoadmapGrid bigRoad;
  final RoadmapGrid bigEyeRoad;
  final RoadmapGrid smallRoad;
  final RoadmapGrid cockroachRoad;
  final RoadmapGrid secondBigRoad;
  final Color boardColor;
  final Color lineColor;
  final RoadmapBoardSpacing spacing;
  final Widget? trailingOverlay;
  final double guessPulse;
  final double gridLineWidth;

  /// Detail roads draw markers as ellipses that follow the cell aspect.
  /// Lobby cards keep circular markers.
  final bool ovalMarkers;

  /// When true, computes right-side road column counts from the available width
  /// so right-side cells stay square while matching the 6-row bead plate height.
  final bool squareRightCells;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final beadCellWidth = spacing.beadCellWidth(constraints.maxWidth);
        final margin = spacing.margin(beadCellWidth);
        final boardGap = spacing.boardGap(beadCellWidth);
        final sectionGap = spacing.sectionGap(beadCellWidth);
        final rightHeightOverWidth = spacing.rightHeightOverWidth(
          beadCellWidth,
        );
        return ColoredBox(
          color: boardColor,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: margin * 2 + beadCellWidth * beadPlateColumns,
                child: Padding(
                  padding: EdgeInsets.all(margin),
                  child: _grid(
                    markerRoad,
                    rows: beadPlateRows,
                    columns: beadPlateColumns,
                    cellWidth: beadCellWidth,
                    heightOverWidth: spacing.beadCellHeightOverWidth,
                  ),
                ),
              ),
              SizedBox(width: boardGap),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: margin),
                  child: LayoutBuilder(
                    builder: (context, roadConstraints) {
                      final rightCellHeight =
                          (beadCellWidth *
                                  spacing.beadCellHeightOverWidth *
                                  beadPlateRows -
                              sectionGap) /
                          (bigRoadRows + bigEyeBoyRows + smallRoadRows);
                      final effectiveBigCols = squareRightCells &&
                              rightCellHeight > 0
                          ? (roadConstraints.maxWidth / rightCellHeight)
                                .floor()
                                .clamp(12, 30)
                          : bigRoadColumns;
                      final effectiveLeftDerivedCols = squareRightCells
                          ? (effectiveBigCols / 2).ceil()
                          : bigEyeBoyColumns;
                      final effectiveRightDerivedCols = squareRightCells
                          ? effectiveBigCols - effectiveLeftDerivedCols
                          : cockroachPigColumns;
                      final effectiveRightHeightOverWidth =
                          squareRightCells &&
                              rightCellHeight > 0 &&
                              roadConstraints.maxWidth > 0
                          ? (rightCellHeight * effectiveBigCols) /
                                roadConstraints.maxWidth
                          : rightHeightOverWidth;
                      final wideDerivedRoadWidth =
                          roadConstraints.maxWidth *
                          effectiveLeftDerivedCols /
                          effectiveBigCols;
                      final narrowDerivedRoadWidth =
                          roadConstraints.maxWidth - wideDerivedRoadWidth;
                      return Stack(
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: EdgeInsets.only(top: margin),
                                child: KeyedSubtree(
                                  key: const ValueKey('big-road'),
                                  child: _grid(
                                    bigRoad,
                                    rows: bigRoadRows,
                                    columns: effectiveBigCols,
                                    heightOverWidth:
                                        effectiveRightHeightOverWidth,
                                  ),
                                ),
                              ),
                              SizedBox(height: sectionGap),
                              Padding(
                                padding: EdgeInsets.only(bottom: margin),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        SizedBox(
                                          width: wideDerivedRoadWidth,
                                          child: _grid(
                                            bigEyeRoad,
                                            rows: bigEyeBoyRows,
                                            columns: effectiveLeftDerivedCols,
                                            heightOverWidth:
                                                effectiveRightHeightOverWidth,
                                          ),
                                        ),
                                        SizedBox(
                                          width: narrowDerivedRoadWidth,
                                          child: _grid(
                                            cockroachRoad,
                                            rows: cockroachPigRows,
                                            columns: effectiveRightDerivedCols,
                                            heightOverWidth:
                                                effectiveRightHeightOverWidth,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Row(
                                      children: [
                                        SizedBox(
                                          width: wideDerivedRoadWidth,
                                          child: _grid(
                                            smallRoad,
                                            rows: smallRoadRows,
                                            columns: effectiveLeftDerivedCols,
                                            heightOverWidth:
                                                effectiveRightHeightOverWidth,
                                          ),
                                        ),
                                        SizedBox(
                                          width: narrowDerivedRoadWidth,
                                          child: _grid(
                                            secondBigRoad,
                                            rows: secondBigRoadRows,
                                            columns: effectiveRightDerivedCols,
                                            heightOverWidth:
                                                effectiveRightHeightOverWidth,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (trailingOverlay != null)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: Center(child: trailingOverlay),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _grid(
    RoadmapGrid grid, {
    required int rows,
    required int columns,
    double? cellWidth,
    double heightOverWidth = listRoadCellHeightOverWidth,
  }) {
    return RoadmapGridView(
      key: ValueKey('road-grid-${grid.type.name}'),
      grid: grid,
      cellWidth: cellWidth ?? 12,
      cellHeight: 12,
      visibleRows: rows,
      visibleColumns: columns,
      heightOverWidth: heightOverWidth,
      boardColor: boardColor,
      gridLineColor: lineColor,
      gridLineWidth: gridLineWidth,
      referenceMarkers: true,
      ovalMarkers: ovalMarkers,
      guessPulse: guessPulse,
    );
  }
}
