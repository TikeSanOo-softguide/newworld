import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'roadmap_models.dart';

const beadPlateMarkerDiameterOverCell = 0.84;
const roadmapMarkerInsetOverCell = 0.03;

class RoadmapGridView extends StatelessWidget {
  const RoadmapGridView({
    super.key,
    required this.grid,
    required this.cellWidth,
    required this.cellHeight,
    this.visibleRows,
    this.visibleColumns,
    this.squareCells = false,
    this.heightOverWidth,
    this.boardColor = const Color(0xFFFFFFFF),
    this.gridLineColor = const Color(0xFF858585),
    this.gridLineWidth = 0.65,
    this.referenceMarkers = false,
    this.markerScale = 1,
    this.ovalMarkers = false,
    this.subcellGrid = false,
    this.visibleSubColumns,
    this.reservedTrailingColumns = 0,
    this.ungriddedTrailingSubColumns = 0,
    this.guessPulse = 0,
  });

  final RoadmapGrid grid;
  final double cellWidth;
  final double cellHeight;
  final int? visibleRows;
  final int? visibleColumns;
  final bool squareCells;

  /// Cell height divided by cell width. The lobby still uses 28/32.
  final double? heightOverWidth;
  final Color boardColor;
  final Color gridLineColor;
  final double gridLineWidth;

  /// List-page marker size, stroke, and color taken from the roadmap reference.
  final bool referenceMarkers;

  /// Detail-only enlargement applied around each marker's existing center.
  final double markerScale;

  /// When true, rings, dots, and slashes follow the cell width and height.
  /// Square cells stay circular. Lobby and table-switch boards leave this off.
  final bool ovalMarkers;

  /// Draws a line through the middle of each logical cell. Derived-road
  /// markers already sit in those halves. Detail page 3 uses this so the
  /// empty board matches the fine reference grid. The list board does not.
  final bool subcellGrid;
  final int? visibleSubColumns;
  final int reservedTrailingColumns;
  final int? ungriddedTrailingSubColumns;
  final double guessPulse;

  int get _visualRows =>
      visibleRows ??
      switch (grid.type) {
        RoadmapType.bigEye || RoadmapType.small || RoadmapType.cockroach => 3,
        _ => grid.rowCount,
      };

  @override
  Widget build(BuildContext context) {
    final defaultHeight = cellHeight * _visualRows;
    return LayoutBuilder(
      builder: (context, constraints) {
        final subColumnLimit = visibleSubColumns;
        if (subColumnLimit != null) {
          final viewportWidth = constraints.hasBoundedWidth
              ? constraints.maxWidth
              : (subcellGrid ? cellWidth / 2 : cellWidth) * subColumnLimit;
          final subCellWidth = viewportWidth / subColumnLimit;
          final displayCellWidth = subcellGrid
              ? subCellWidth * 2
              : subCellWidth;
          final displayCellHeight = heightOverWidth != null
              ? displayCellWidth * heightOverWidth!
              : (squareCells ? displayCellWidth : cellHeight);
          final displayHeight = displayCellHeight * _visualRows;
          final displayGrid = _slidingWindowSubGrid(grid, subColumnLimit);
          return SizedBox(
            width: viewportWidth,
            height: displayHeight,
            child: _gridPaint(
              displayCellWidth,
              displayGrid: displayGrid,
              visualRows: _visualRows,
              height: displayHeight,
              paintCellHeight: displayCellHeight,
              paintWidth: viewportWidth,
            ),
          );
        }

        final columnLimit = visibleColumns;
        if (columnLimit == null) {
          final contentWidth = math.max(
            constraints.maxWidth,
            cellWidth * grid.columnCount,
          );
          return SizedBox(
            height: defaultHeight,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: contentWidth,
                height: defaultHeight,
                child: _gridPaint(cellWidth),
              ),
            ),
          );
        }

        final viewportWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : cellWidth * columnLimit;
        final displayCellWidth = viewportWidth / columnLimit;
        final displayCellHeight = heightOverWidth != null
            ? displayCellWidth * heightOverWidth!
            : (squareCells ? displayCellWidth : cellHeight);
        final displayHeight = displayCellHeight * _visualRows;
        final displayGrid = _slidingWindowGrid(grid, columnLimit);
        return SizedBox(
          width: viewportWidth,
          height: displayHeight,
          child: _gridPaint(
            displayCellWidth,
            displayGrid: displayGrid,
            visualRows: _visualRows,
            height: displayHeight,
            paintCellHeight: displayCellHeight,
          ),
        );
      },
    );
  }

  RoadmapGrid _slidingWindowSubGrid(RoadmapGrid source, int subColumnLimit) {
    final subdivisions = subcellGrid ? 2 : 1;
    var dataSubColCount = 0;
    for (final position in source.markers.keys) {
      final subColIndex = position.col * subdivisions + position.subCol;
      dataSubColCount = math.max(dataSubColCount, subColIndex + 1);
    }

    final effectiveSubLimit = math.max(
      1,
      subColumnLimit - reservedTrailingColumns,
    );
    final firstVisibleSubCol = math.max(0, dataSubColCount - effectiveSubLimit);
    final visibleMarkers = <RoadmapPosition, RoadmapMarker>{};
    for (final entry in source.markers.entries) {
      final subColIndex = entry.key.col * subdivisions + entry.key.subCol;
      if (subColIndex < firstVisibleSubCol ||
          subColIndex >= firstVisibleSubCol + effectiveSubLimit) {
        continue;
      }
      final shifted = subColIndex - firstVisibleSubCol;
      visibleMarkers[RoadmapPosition(
            col: shifted ~/ subdivisions,
            row: entry.key.row,
            subCol: shifted % subdivisions,
          )] =
          entry.value;
    }

    return RoadmapGrid(
      type: source.type,
      rowCount: source.rowCount,
      columnCount: (subColumnLimit + subdivisions - 1) ~/ subdivisions,
      markers: visibleMarkers,
    );
  }

  RoadmapGrid _slidingWindowGrid(RoadmapGrid source, int columnLimit) {
    var dataColumnCount = 0;
    for (final position in source.markers.keys) {
      dataColumnCount = math.max(dataColumnCount, position.col + 1);
    }

    final effectiveLimit = math.max(1, columnLimit - reservedTrailingColumns);
    final firstVisibleColumn = math.max(0, dataColumnCount - effectiveLimit);
    final visibleMarkers = <RoadmapPosition, RoadmapMarker>{};
    for (final entry in source.markers.entries) {
      if (entry.key.col < firstVisibleColumn ||
          entry.key.col >= firstVisibleColumn + effectiveLimit) {
        continue;
      }
      visibleMarkers[RoadmapPosition(
            col: entry.key.col - firstVisibleColumn,
            row: entry.key.row,
            subCol: entry.key.subCol,
          )] =
          entry.value;
    }

    return RoadmapGrid(
      type: source.type,
      rowCount: source.rowCount,
      columnCount: columnLimit,
      markers: visibleMarkers,
    );
  }

  Widget _gridPaint(
    double width, {
    RoadmapGrid? displayGrid,
    int? visualRows,
    double? height,
    double? paintCellHeight,
    double? paintWidth,
  }) {
    final gridPainter = RoadmapGridPainter(
      grid: displayGrid ?? grid,
      cellWidth: width,
      cellHeight: paintCellHeight ?? cellHeight,
      visualRows: visualRows ?? _visualRows,
      boardColor: boardColor,
      gridLineColor: gridLineColor,
      gridLineWidth: gridLineWidth,
      referenceMarkers: referenceMarkers,
      markerScale: markerScale,
      ovalMarkers: ovalMarkers,
      subcellGrid: subcellGrid,
      visibleSubColumns: visibleSubColumns,
      ungriddedTrailingSubColumns: ungriddedTrailingSubColumns,
      guessPulse: guessPulse,
    );
    if (displayGrid == null) {
      return CustomPaint(
        painter: gridPainter,
        isComplex: true,
        willChange: false,
      );
    }
    return CustomPaint(
      size: Size(paintWidth ?? width * displayGrid.columnCount, height!),
      painter: gridPainter,
      isComplex: true,
      willChange: false,
    );
  }
}

class RoadmapGridPainter extends CustomPainter {
  const RoadmapGridPainter({
    required this.grid,
    required this.cellWidth,
    required this.cellHeight,
    required this.visualRows,
    this.boardColor = const Color(0xFFFFFFFF),
    this.gridLineColor = const Color(0xFF858585),
    this.gridLineWidth = 0.65,
    this.referenceMarkers = false,
    this.markerScale = 1,
    this.ovalMarkers = false,
    this.subcellGrid = false,
    this.visibleSubColumns,
    this.ungriddedTrailingSubColumns = 0,
    this.guessPulse = 0,
  });

  final RoadmapGrid grid;
  final double cellWidth;
  final double cellHeight;
  final int visualRows;
  final Color boardColor;
  final Color gridLineColor;
  final double gridLineWidth;
  final bool referenceMarkers;
  final double markerScale;
  final bool ovalMarkers;
  final bool subcellGrid;
  final int? visibleSubColumns;
  final int? ungriddedTrailingSubColumns;
  final double guessPulse;

  @override
  void paint(Canvas canvas, Size size) {
    final boardRect = Offset.zero & size;
    canvas.save();
    canvas.clipRect(boardRect);

    canvas.drawRect(boardRect, Paint()..color = boardColor);
    _drawGridLines(canvas, size);
    for (final entry in grid.markers.entries) {
      _drawMarker(canvas, entry.key, entry.value);
    }

    canvas.restore();
  }

  void _drawGridLines(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = gridLineColor
      ..strokeWidth = gridLineWidth;
    final subdivisions = subcellGrid ? 2 : 1;
    final trailingSubColumns = ungriddedTrailingSubColumns ?? 0;
    final columnLines = visibleSubColumns ?? grid.columnCount * subdivisions;
    final drawnColumnLines = math.max(
      0,
      columnLines - trailingSubColumns,
    );
    final rowLines = visualRows * subdivisions;
    final columnStep = cellWidth / subdivisions;
    final rowStep = cellHeight / subdivisions;

    final halfStroke = gridLineWidth / 2;
    final gridRight = trailingSubColumns > 0
        ? (drawnColumnLines * columnStep).clamp(halfStroke, size.width)
        : size.width;
    for (var col = 0; col <= drawnColumnLines; col++) {
      final x = (col * columnStep).clamp(halfStroke, size.width - halfStroke);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
    }
    for (var row = 0; row <= rowLines; row++) {
      final y = (row * rowStep).clamp(halfStroke, size.height - halfStroke);
      canvas.drawLine(Offset(0, y), Offset(gridRight, y), linePaint);
    }
  }

  void _drawMarker(
    Canvas canvas,
    RoadmapPosition position,
    RoadmapMarker marker,
  ) {
    if (grid.type == RoadmapType.noLShapeBase) return;

    final isDerived =
        grid.type == RoadmapType.bigEye ||
        grid.type == RoadmapType.small ||
        grid.type == RoadmapType.cockroach;
    final center = isDerived
        ? Offset(
            position.col * cellWidth + (position.subCol + 0.5) * cellWidth / 2,
            (position.row ~/ 2) * cellHeight +
                (position.row % 2 + 0.5) * cellHeight / 2,
          )
        : Offset(
            position.col * cellWidth + cellWidth / 2,
            position.row * cellHeight + cellHeight / 2,
          );
    final cellWidthForMarker = isDerived ? cellWidth / 2 : cellWidth;
    final cellHeightForMarker = isDerived ? cellHeight / 2 : cellHeight;
    final color = _colorFor(marker.color) ?? const Color(0xFF2467D1);
    if (marker.isGuess && guessPulse > 0) {
      final scale = 1 + guessPulse.clamp(0.0, 1.0).toDouble() * 0.2;
      canvas
        ..save()
        ..translate(center.dx, center.dy)
        ..scale(scale)
        ..translate(-center.dx, -center.dy);
    }

    final ringFactor = referenceMarkers
        ? marker.isGuess
              ? 0.40
              : switch (grid.type) {
                  RoadmapType.bigEye => 0.36,
                  RoadmapType.marker => beadPlateMarkerDiameterOverCell / 2,
                  RoadmapType.big || RoadmapType.secondBig => 0.44,
                  _ => 0.42,
                }
        : switch (grid.type) {
            RoadmapType.bigEye => 0.40,
            RoadmapType.marker ||
            RoadmapType.big ||
            RoadmapType.secondBig => 0.42,
            _ => 0.38,
          };
    final shortSide = math.min(cellWidthForMarker, cellHeightForMarker);
    final spanX = (ovalMarkers ? cellWidthForMarker : shortSide) * markerScale;
    final spanY = (ovalMarkers ? cellHeightForMarker : shortSide) * markerScale;
    // Detail reference markers fill more of the tall cell than the circular
    // lobby factors. Width and height are scaled separately so the oval
    // matches the expected screenshot rather than the cell aspect alone.
    final ovalRingBoostX = !ovalMarkers
        ? 1.0
        : switch (grid.type) {
            RoadmapType.bigEye => 1.12,
            RoadmapType.marker => 1.0,
            RoadmapType.big || RoadmapType.secondBig => 1.0,
            _ => 1.06,
          };
    final ovalRingBoostY = !ovalMarkers
        ? 1.0
        : switch (grid.type) {
            RoadmapType.bigEye => 1.20,
            RoadmapType.marker => 1.05,
            RoadmapType.big || RoadmapType.secondBig => 1.06,
            _ => 1.12,
          };

    switch (marker.shape) {
      case RoadmapMarkerShape.ring:
        // Reference rings keep the previous diameter factors. Detail cells
        // that are taller than they are wide draw the same factors as ovals.
        final radiusX =
            spanX * ringFactor * ovalRingBoostX -
            (ovalMarkers ? cellWidthForMarker : shortSide) *
                roadmapMarkerInsetOverCell;
        final radiusY =
            spanY * ringFactor * ovalRingBoostY -
            (ovalMarkers ? cellHeightForMarker : shortSide) *
                roadmapMarkerInsetOverCell;
        final radius = math.min(radiusX, radiusY);
        final span = math.min(spanX, spanY);
        final strokeWidth = referenceMarkers
            ? marker.isGuess
                  ? math.max(1.0, span * 0.08)
                  : math.max(1.0, radius * 0.16)
            : (grid.type == RoadmapType.marker ? 1.8 : 1.45);
        if (marker.color != null) {
          final ringPaint = Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth;
          if (ovalMarkers) {
            canvas.drawOval(
              Rect.fromCenter(
                center: center,
                width: radiusX * 2,
                height: radiusY * 2,
              ),
              ringPaint,
            );
          } else {
            canvas.drawCircle(center, radius, ringPaint);
          }
        }
        if (marker.label != null && marker.label!.isNotEmpty) {
          final fontSize = referenceMarkers
              ? math.max(8.0, radius * 1.35)
              : math.max(6.0, math.min(13.0, radius * 1.05));
          _drawText(canvas, marker.label!, center, color, fontSize, bold: true);
        }
        if (marker.isBankerPair) {
          _drawPairDot(
            canvas,
            center,
            radiusX,
            radiusY,
            const Color(0xFFE03B3B),
            true,
          );
        }
        if (marker.isPlayerPair) {
          _drawPairDot(
            canvas,
            center,
            radiusX,
            radiusY,
            const Color(0xFF2868CF),
            false,
          );
        }
        if (marker.tieCount > 0) {
          _drawTie(canvas, center, radiusX, radiusY, marker);
        }
      case RoadmapMarkerShape.solid:
        final solidFactor = marker.isGuess && referenceMarkers
            ? 0.40
            : grid.type == RoadmapType.small
            ? 0.42
            : 0.36;
        final solidPaint = Paint()..color = color;
        if (ovalMarkers) {
          final solidBoost = grid.type == RoadmapType.small ? 1.05 : 1.0;
          canvas.drawOval(
            Rect.fromCenter(
              center: center,
              width: spanX * solidFactor * solidBoost * 2,
              height: spanY * solidFactor * solidBoost * 2,
            ),
            solidPaint,
          );
        } else {
          canvas.drawCircle(center, spanX * solidFactor, solidPaint);
        }
      case RoadmapMarkerShape.slash:
        final span = math.min(spanX, spanY);
        final slashPaint = Paint()
          ..color = color
          ..strokeWidth = math.max(
            1.2,
            span * (marker.isGuess && referenceMarkers ? 0.14 : 0.18),
          )
          ..strokeCap = StrokeCap.square;
        final halfX = spanX * (ovalMarkers ? 0.42 : 0.38);
        final halfY = spanY * (ovalMarkers ? 0.46 : 0.38);
        canvas.drawLine(
          Offset(center.dx - halfX, center.dy + halfY),
          Offset(center.dx + halfX, center.dy - halfY),
          slashPaint,
        );
    }
    if (marker.isGuess && guessPulse > 0) canvas.restore();
  }

  void _drawPairDot(
    Canvas canvas,
    Offset center,
    double radiusX,
    double radiusY,
    Color color,
    bool banker,
  ) {
    final radius = math.min(radiusX, radiusY);
    final point = banker
        ? Offset(center.dx - radiusX * 0.72, center.dy - radiusY * 0.72)
        : Offset(center.dx + radiusX * 0.72, center.dy + radiusY * 0.72);
    canvas.drawCircle(
      point,
      math.max(1.6, radius * 0.28),
      Paint()..color = color,
    );
  }

  void _drawTie(
    Canvas canvas,
    Offset center,
    double radiusX,
    double radiusY,
    RoadmapMarker marker,
  ) {
    final radius = math.min(radiusX, radiusY);
    final tiePaint = Paint()
      ..color = referenceMarkers
          ? const Color(0xFF0E7A0C)
          : const Color(0xFF13B832)
      ..strokeWidth = math.max(1.4, radius * 0.42)
      ..strokeCap = StrokeCap.square;
    final lineStart = Offset(
      center.dx - radiusX * 0.88,
      center.dy + radiusY * 0.88,
    );
    final lineEnd = Offset(
      center.dx + radiusX * 0.88,
      center.dy - radiusY * 0.18,
    );
    if (grid.type == RoadmapType.big || grid.type == RoadmapType.secondBig) {
      final clipPath = Path()
        ..addOval(
          Rect.fromCenter(
            center: center,
            width: radiusX * 2,
            height: radiusY * 2,
          ),
        );
      canvas
        ..save()
        ..clipPath(clipPath)
        ..drawLine(lineStart, lineEnd, tiePaint)
        ..restore();
    } else {
      canvas.drawLine(lineStart, lineEnd, tiePaint);
    }
    _drawText(
      canvas,
      '${marker.tieCount}',
      center,
      _colorFor(marker.tieCountColor) ?? const Color(0xFF2467D1),
      math.max(6, radius * 0.65),
      bold: true,
    );
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset center,
    Color color,
    double fontSize, {
    bool bold = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: cellWidth);
    painter.paint(
      canvas,
      Offset(center.dx - painter.width / 2, center.dy - painter.height / 2),
    );
  }

  Color? _colorFor(RoadmapMarkerColor? color) => switch (color) {
    RoadmapMarkerColor.red =>
      referenceMarkers ? const Color(0xFFC41E22) : const Color(0xFFD52F38),
    RoadmapMarkerColor.blue =>
      referenceMarkers ? const Color(0xFF1A28E8) : const Color(0xFF245ED0),
    RoadmapMarkerColor.green =>
      referenceMarkers ? const Color(0xFF0E7A0C) : const Color(0xFF168A3A),
    RoadmapMarkerColor.black => const Color(0xFF111111),
    null => null,
  };

  @override
  bool shouldRepaint(covariant RoadmapGridPainter oldDelegate) =>
      oldDelegate.grid != grid ||
      oldDelegate.cellWidth != cellWidth ||
      oldDelegate.cellHeight != cellHeight ||
      oldDelegate.visualRows != visualRows ||
      oldDelegate.boardColor != boardColor ||
      oldDelegate.gridLineColor != gridLineColor ||
      oldDelegate.gridLineWidth != gridLineWidth ||
      oldDelegate.referenceMarkers != referenceMarkers ||
      oldDelegate.markerScale != markerScale ||
      oldDelegate.ovalMarkers != ovalMarkers ||
      oldDelegate.subcellGrid != subcellGrid ||
      oldDelegate.visibleSubColumns != visibleSubColumns ||
      oldDelegate.ungriddedTrailingSubColumns != ungriddedTrailingSubColumns ||
      oldDelegate.guessPulse != guessPulse;
}
