import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game_detail/detail_portrait_layout.dart';
import '../game_detail/detail_status_notice.dart';
import '../game_detail/widgets/baccarat_roadmap_panel.dart'
    show detailRoadFooterTotalHeight, detailRoadStatusNoticeMetrics;

class NetworkOfflineOverlay extends StatelessWidget {
  const NetworkOfflineOverlay({
    super.key,
    this.additionalMessage,
    this.showBanner = true,
  });

  final String? additionalMessage;
  final bool showBanner;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ModalBarrier(color: Colors.transparent, dismissible: false),
          if (showBanner)
            _networkErrorBanner(
              context,
              text: detailNetworkOfflineNoticeText,
              additionalMessage: additionalMessage,
            ),
        ],
      ),
    );
  }
}

class NoBetOfflinePendingOverlay extends StatelessWidget {
  const NoBetOfflinePendingOverlay({
    required this.onConfirm,
    this.showNetworkMessage = false,
    super.key,
  });

  final VoidCallback onConfirm;
  final bool showNetworkMessage;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0x99000000)),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '无下注结果',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFFFF3B30),
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: onConfirm,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFF49A00),
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('确认'),
                  ),
                ],
              ),
            ),
          ),
          if (showNetworkMessage)
            _networkErrorBanner(context, text: detailNetworkOfflineNoticeText),
        ],
      ),
    );
  }
}

Widget _networkErrorBanner(
  BuildContext context, {
  required String text,
  String? additionalMessage,
}) {
  final size = MediaQuery.sizeOf(context);
  if (size.width > size.height) {
    final metrics = detailRoadStatusNoticeMetrics(size.shortestSide);
    return Align(
      alignment: const Alignment(0, 0.72),
      child: _noticeColumn(text, metrics, additionalMessage: additionalMessage),
    );
  }

  final padding = MediaQuery.paddingOf(context);
  final safeWidth = math.max(0.0, size.width - padding.left - padding.right);
  final safeHeight = math.max(0.0, size.height - padding.top - padding.bottom);
  final layout = detailPortraitLayout(
    width: safeWidth,
    availableHeight: safeHeight,
  );
  final footerHeight = detailRoadFooterTotalHeight(safeWidth);
  final boardHeight = math.max(0.0, layout.roadmapHeight - footerHeight);
  final metrics = detailRoadStatusNoticeMetrics(safeWidth);

  return Positioned(
    left: padding.left,
    right: padding.right,
    bottom: padding.bottom + footerHeight,
    height: boardHeight,
    child: Center(
      child: _noticeColumn(
        text,
        metrics,
        useMetricsBox: true,
        additionalMessage: additionalMessage,
      ),
    ),
  );
}

Widget _noticeColumn(
  String text,
  DetailStatusNoticeMetrics metrics, {
  bool useMetricsBox = false,
  String? additionalMessage,
}) {
  Widget notice(String value) => DetailStatusNoticeBand(
    text: value,
    metrics: useMetricsBox ? metrics : null,
    fontSize: metrics.fontSize,
    horizontalPadding: metrics.horizontalPadding,
    verticalPadding: metrics.verticalPadding,
  );

  return Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      notice(text),
      if (additionalMessage != null) ...[
        const SizedBox(height: 16),
        notice(additionalMessage),
      ],
    ],
  );
}
