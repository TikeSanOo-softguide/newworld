import 'package:flutter/material.dart';

class RoadmapTitleWatermark extends StatelessWidget {
  const RoadmapTitleWatermark({
    super.key,
    required this.label,
    required this.size,
  });

  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final spacing = size * 0.45;
    return Padding(
      padding: EdgeInsets.only(left: spacing),
      child: Text(
        label,
        style: TextStyle(
          color: const Color(0x45000000),
          fontSize: size,
          fontWeight: FontWeight.w500,
          letterSpacing: spacing,
        ),
      ),
    );
  }
}
