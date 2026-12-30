import 'package:flutter/material.dart';

import 'round_badge.dart';

class DetailWinBadge extends StatelessWidget {
  const DetailWinBadge({
    super.key,
    required this.pill,
  });

  final RoundResultPill pill;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      key: const ValueKey('current-desk-result-pill'),
      decoration: BoxDecoration(
        color: const Color(0xE6222222),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              pill.outcome,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: pill.outcomeInk,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              pill.detail,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: roundResultDetailInk(
                  detail: pill.detail,
                  detailIsNote: pill.detailIsNote,
                ),
                fontSize: 16,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
