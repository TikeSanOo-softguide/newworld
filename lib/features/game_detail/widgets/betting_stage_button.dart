import 'package:flutter/material.dart';

class BettingStageButton extends StatelessWidget {
  const BettingStageButton({
    super.key,
    required this.label,
    required this.compact,
    required this.color,
    required this.enabled,
    required this.loading,
    required this.onPressed,
    this.borderColor,
  });

  final String label;
  final bool compact;
  final Color color;
  final Color? borderColor;
  final bool enabled;
  final bool loading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final fill = enabled ? color : color.withValues(alpha: 0.45);
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: SizedBox(
        width: compact ? 48 : 68,
        height: compact ? 38 : 47,
        child: Material(
          color: fill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4),
            side: BorderSide(
              color: borderColor ?? Colors.transparent,
              width: borderColor == null ? 0 : 1.5,
            ),
          ),
          child: InkWell(
            onTap: enabled ? onPressed : null,
            customBorder: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
            child: Center(
              child: loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      label,
                      style:
                          const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            height: 1,
                            letterSpacing: 8,
                          ).copyWith(
                            fontSize: compact ? 14 : 18,
                            letterSpacing: compact ? 2 : 8,
                          ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
