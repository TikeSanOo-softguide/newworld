import 'package:flutter/material.dart';

import 'betting_stage_button.dart';

class BettingZoneStageActions extends StatelessWidget {
  const BettingZoneStageActions({
    super.key,
    required this.compact,
    required this.resultId,
    required this.submitting,
    required this.canConfirm,
    required this.onConfirm,
    required this.onCancel,
  });

  final bool compact;
  final int? resultId;
  final bool submitting;
  final bool canConfirm;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          BettingStageButton(
            key: ValueKey('zone-confirm-$resultId'),
            label: '确定',
            compact: compact,
            color: const Color(0xFF009900),
            borderColor: const Color(0xFFD0D0D0),
            enabled: canConfirm,
            loading: submitting,
            onPressed: onConfirm,
          ),
          SizedBox(width: compact ? 6 : 31),
          BettingStageButton(
            key: ValueKey('zone-cancel-$resultId'),
            label: '取消',
            compact: compact,
            color: const Color(0xFFFE0000),
            enabled: !submitting,
            loading: false,
            onPressed: onCancel,
          ),
        ],
      ),
    );
  }
}
