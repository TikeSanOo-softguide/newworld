import 'package:flutter/material.dart';

const beadPlateRows = 6;
const beadPlateColumns = 6;
const bigRoadRows = 6;
const bigRoadColumns = 27;
const bigEyeBoyRows = 3;
const bigEyeBoyColumns = 14;
const cockroachPigRows = 3;
const cockroachPigColumns = 13;
const smallRoadRows = 3;
const smallRoadColumns = 14;
const secondBigRoadRows = 3;
const secondBigRoadColumns = 13;

/// Detail-page bead cells retain the original 32:28 proportions.
const listRoadCellHeightOverWidth = 28 / 32;

/// Detail-page main roads use square cells so the 6-row boards retain more
/// vertical space without changing their logical grid dimensions.
const detailRoadCellHeightOverWidth = 1.0;

/// Gap between the bead plate and the Big Road on the list page, as a
/// fraction of one bead cell.
const listRoadGapOverBeadCell = 17 / 90;

/// White space between a board edge and its grid lines, in bead-cell widths.
/// This padding applies to the left, right, top, and bottom of each board.
const detailBoardMarginOverBeadCell = 0.07;

/// Extra space between the two boards, beyond each board's inner margin.
/// This remains separate from the board padding.
const detailBoardGapOverBeadCell = 0.02;

/// Small white gap between the big road and the derived roads, in bead-cell
/// widths. About 0.5 px on a 1024-wide board. List and detail share it.
const detailSectionGapOverBeadCell = 0.05;

/// Spacing of one roadmap board. List and detail share it.
class RoadmapBoardSpacing {
  const RoadmapBoardSpacing({
    this.marginOverBeadCell = 0,
    this.boardGapOverBeadCell = listRoadGapOverBeadCell,
    this.sectionGapOverBeadCell = 0,
    this.beadCellHeightOverWidth = listRoadCellHeightOverWidth,
  });

  final double marginOverBeadCell;
  final double boardGapOverBeadCell;
  final double sectionGapOverBeadCell;
  final double beadCellHeightOverWidth;

  static const detail = RoadmapBoardSpacing(
    marginOverBeadCell: detailBoardMarginOverBeadCell,
    boardGapOverBeadCell: detailBoardGapOverBeadCell,
    sectionGapOverBeadCell: detailSectionGapOverBeadCell,
  );

  static const lobbyList = RoadmapBoardSpacing(
    marginOverBeadCell: detailBoardMarginOverBeadCell,
    boardGapOverBeadCell: detailBoardGapOverBeadCell,
    sectionGapOverBeadCell: detailSectionGapOverBeadCell,
    beadCellHeightOverWidth: 1,
  );

  double beadCellWidth(double width) {
    final units =
        4 * marginOverBeadCell +
        boardGapOverBeadCell +
        beadPlateColumns +
        bigRoadColumns / 2;
    return width / units;
  }

  double margin(double beadCellWidth) => marginOverBeadCell * beadCellWidth;

  double boardGap(double beadCellWidth) => boardGapOverBeadCell * beadCellWidth;

  double sectionGap(double beadCellWidth) =>
      sectionGapOverBeadCell * beadCellWidth;

  /// Road cells stay half as wide as a bead and fill the bead plate height.
  double rightHeightOverWidth(double beadCellWidth) {
    final gridHeight = beadCellWidth * beadCellHeightOverWidth * beadPlateRows;
    final halfRows = bigRoadRows + bigEyeBoyRows + smallRoadRows;
    final cellHeight = (gridHeight - sectionGap(beadCellWidth)) / halfRows;
    return cellHeight / (beadCellWidth / 2);
  }

  double height(double width) {
    final bead = beadCellWidth(width);
    return margin(bead) * 2 + bead * beadCellHeightOverWidth * beadPlateRows;
  }
}

const listRoadBoardColor = Color(0xFFFFFFFF);
const listRoadLineColor = Color(0xFF9A9A9A);

const roadTitleColor = Color(0xFF999999);
