import 'package:flutter/material.dart';

class BettingBoardGridPainter extends CustomPainter {
  const BettingBoardGridPainter({required this.longhu});

  final bool longhu;

  @override
  void paint(Canvas canvas, Size size) {
    final shadowPaint = Paint()
      ..color = const Color(0xFF05273F)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.butt
      ..isAntiAlias = false
      ..style = PaintingStyle.stroke;

    final highlightPaint = Paint()
      ..color = const Color(0xFF306488)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.butt
      ..isAntiAlias = false
      ..style = PaintingStyle.stroke;

    void drawVerticalGroove(double x, double top, double bottom) {
      canvas.drawLine(
        Offset(x - 0.5, top),
        Offset(x - 0.5, bottom),
        highlightPaint,
      );
      canvas.drawLine(
        Offset(x + 0.5, top),
        Offset(x + 0.5, bottom),
        shadowPaint,
      );
    }

    void drawHorizontalGroove(double y, double left, double right) {
      canvas.drawLine(
        Offset(left, y - 0.5),
        Offset(right, y - 0.5),
        shadowPaint,
      );
      canvas.drawLine(
        Offset(left, y + 0.5),
        Offset(right, y + 0.5),
        highlightPaint,
      );
    }

    if (longhu) {
      const outerBorderWidth = 2.0;
      final topHeight = size.height * 0.50;
      final innerWidth = size.width - outerBorderWidth * 2;
      drawHorizontalGroove(topHeight, 0, size.width);
      drawVerticalGroove(
        outerBorderWidth + innerWidth / 3,
        topHeight + 1.0,
        size.height - outerBorderWidth,
      );
      drawVerticalGroove(
        outerBorderWidth + innerWidth * 2 / 3,
        topHeight + 1.0,
        size.height - outerBorderWidth,
      );
      return;
    }

    final left = size.width * 0.29;
    final center = size.width * 0.5;
    final right = size.width * 0.71;
    final topLevel = size.height / 3;
    final middleLevel = size.height * 2 / 3;

    // Draw horizontal grooves first so vertical seams stay continuous and
    // horizontal dividers butt cleanly against them with no rounded corners.
    drawHorizontalGroove(topLevel, 0, size.width);
    drawHorizontalGroove(middleLevel, left + 1.0, right - 1.0);

    drawVerticalGroove(left, 0, size.height);
    drawVerticalGroove(right, 0, size.height);
    drawVerticalGroove(center, 0, middleLevel - 1.0);
  }

  @override
  bool shouldRepaint(BettingBoardGridPainter oldDelegate) =>
      oldDelegate.longhu != longhu;
}
