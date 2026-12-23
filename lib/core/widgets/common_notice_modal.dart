import 'package:flutter/material.dart';

/// Shared dark charcoal-gray notice modal with a thin yellow/gold border,
/// scrollable left-aligned body copy, and a centered amber-gold confirm button.
class CommonNoticeModal extends StatelessWidget {
  const CommonNoticeModal({
    super.key,
    this.visible = true,
    this.paragraphs = const [],
    this.message,
    this.confirmLabel = '确认',
    this.onConfirm,
  });

  final bool visible;
  final List<String> paragraphs;
  final String? message;
  final String confirmLabel;
  final VoidCallback? onConfirm;

  List<String> get _resolvedParagraphs {
    if (paragraphs.isNotEmpty) return paragraphs;
    final raw = message?.trim();
    if (raw == null || raw.isEmpty) return const [];
    return raw
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();

    final size = MediaQuery.of(context).size;
    final lines = _resolvedParagraphs;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: EdgeInsets.symmetric(
        horizontal: size.width * 0.10,
        vertical: 20,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: size.width * 0.80,
          maxHeight: size.height * 0.75,
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
          decoration: BoxDecoration(
            color: const Color(0xD9383838),
            border: Border.all(color: const Color(0xFFD9CC2E), width: 1.5),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < lines.length; i++) ...[
                        if (i > 0) const SizedBox(height: 6),
                        Text(
                          lines[i],
                          textAlign: TextAlign.left,
                          style: const TextStyle(
                            color: Color(0xFFF2F2F2),
                            fontSize: 15,
                            height: 1.6,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Center(
                child: _NoticeConfirmButton(
                  label: confirmLabel,
                  onPressed:
                      onConfirm ?? () => Navigator.of(context).maybePop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Displays [CommonNoticeModal] centered over the current route.
Future<void> showCommonNoticeModal({
  required BuildContext context,
  List<String> paragraphs = const [],
  String? message,
  String confirmLabel = '确认',
  VoidCallback? onConfirm,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.transparent,
    builder: (dialogContext) => CommonNoticeModal(
      paragraphs: paragraphs,
      message: message,
      confirmLabel: confirmLabel,
      onConfirm: onConfirm ?? () => Navigator.of(dialogContext).pop(),
    ),
  );
}

class _NoticeConfirmButton extends StatelessWidget {
  const _NoticeConfirmButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(6),
        child: Ink(
          width: 132,
          height: 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFFFE26A), width: 0.8),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFD028), Color(0xFFF49A00)],
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x40000000),
                blurRadius: 3,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Center(
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
