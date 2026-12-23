import 'package:flutter/material.dart';

class RoadmapTitleWatermark extends StatelessWidget {
  const RoadmapTitleWatermark({
    super.key,
    required this.label,
    required this.size,
    this.emphasized = false,
    this.color,
    this.fontWeight,
    this.letterSpacing,
  });

  final String label;
  final double size;

  /// Detail Page 2 titles use a readable fill and a darker stroke.
  final bool emphasized;
  final Color? color;
  final FontWeight? fontWeight;
  final double? letterSpacing;

  @override
  Widget build(BuildContext context) {
    if (emphasized) {
      final stroke = (size * 0.028).clamp(0.6, 1.3);
      return Stack(
        alignment: Alignment.center,
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: size,
              fontWeight: FontWeight.w500,
              height: 1,
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = stroke
                ..color = const Color(0xFF6E6E6E),
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: const Color(0xFF9B9B9B),
              fontSize: size,
              fontWeight: FontWeight.w500,
              height: 1,
            ),
          ),
        ],
      );
    }
    final spacing = letterSpacing ?? size * 0.42;
    return Padding(
      padding: EdgeInsets.only(left: spacing * 0.35),
      child: Text(
        label,
        style: TextStyle(
          // Slightly stronger than before so 珠盘路 / 大路 read on dense grids.
          color: color ?? const Color(0x4D9A9A9A),
          fontSize: size,
          fontWeight: fontWeight ?? FontWeight.w500,
          letterSpacing: spacing,
        ),
      ),
    );
  }
}
