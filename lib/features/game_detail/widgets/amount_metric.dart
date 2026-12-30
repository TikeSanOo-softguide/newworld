import 'package:flutter/material.dart';

class AmountMetric extends StatelessWidget {
  const AmountMetric({
    super.key,
    required this.label,
    required this.value,
    required this.compact,
  });

  final String label;
  final String value;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      alignment: Alignment.centerLeft,
      fit: BoxFit.scaleDown,
      child: RichText(
        text: TextSpan(
          text: '$label:$value',
          style: TextStyle(
            color: Colors.white,
            fontSize: compact ? 17 : 24,
            fontWeight: compact ? FontWeight.w500 : FontWeight.w600,
            height: 1,
          ),
        ),
      ),
    );
  }
}
