import 'package:flutter/material.dart';

class _HistoryNotificationDot extends StatefulWidget {
  const _HistoryNotificationDot({required this.size});

  final double size;

  @override
  State<_HistoryNotificationDot> createState() =>
      _HistoryNotificationDotState();
}

class _HistoryNotificationDotState extends State<_HistoryNotificationDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Color?> _color;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);
    _color = ColorTween(
      begin: const Color(0xFF49B4F5),
      end: const Color(0xFFF2172D),
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _color,
      builder: (context, _) => DecoratedBox(
        key: const ValueKey('history-notification-dot'),
        decoration: BoxDecoration(color: _color.value, shape: BoxShape.circle),
        child: SizedBox(width: widget.size, height: widget.size),
      ),
    );
  }
}

class BettingActionIconButton extends StatelessWidget {
  const BettingActionIconButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.compact,
    this.showDot = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool compact;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 5 : 8,
          vertical: compact ? 5 : 6,
        ),
        backgroundColor: const Color(0xFF1669A6),
        foregroundColor: Colors.white,
        minimumSize: Size(0, compact ? 30 : 44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(compact ? 15 : 16),
          side: const BorderSide(color: Color(0xFF3FA7ED), width: 1),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.max,
        children: [
          if (showDot) ...[
            _HistoryNotificationDot(size: compact ? 6 : 8),
            SizedBox(width: compact ? 3 : 4),
          ],
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: compact ? 14 : 18, height: 1),
            ),
          ),
        ],
      ),
    );
  }
}
