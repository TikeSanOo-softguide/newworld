import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/game_detail/detail_portrait_layout.dart';
import '../../features/game_detail/detail_status_notice.dart';
import '../../features/game_detail/widgets/baccarat_roadmap_panel.dart'
    show detailRoadFooterTotalHeight, detailRoadStatusNoticeMetrics;
import 'network_connectivity.dart';

class NetworkStatusLayer extends StatefulWidget {
  const NetworkStatusLayer({
    required this.router,
    required this.connectivity,
    required this.child,
    super.key,
  });

  final GoRouter router;
  final NetworkConnectivityState connectivity;
  final Widget child;

  @override
  State<NetworkStatusLayer> createState() => _NetworkStatusLayerState();
}

class _NetworkStatusLayerState extends State<NetworkStatusLayer> {
  bool _dialogOpen = false;
  int _lastDialogTransition = -1;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.router.routeInformationProvider,
      builder: (context, _) {
        final path = widget.router.routeInformationProvider.value.uri.path;
        if (widget.connectivity.isOffline &&
            _isModalRoute(path) &&
            _lastDialogTransition != widget.connectivity.transitionId) {
          _scheduleNetworkDialog(widget.connectivity.transitionId);
        }
        return widget.child;
      },
    );
  }

  bool _isModalRoute(String path) => path == '/' || path == '/login';

  void _scheduleNetworkDialog(int transitionId) {
    if (_dialogOpen) return;
    _dialogOpen = true;
    _lastDialogTransition = transitionId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        _dialogOpen = false;
        return;
      }
      final navigatorContext =
          widget.router.routerDelegate.navigatorKey.currentContext;
      if (navigatorContext == null) {
        _dialogOpen = false;
        return;
      }
      showDialog<void>(
        context: navigatorContext,
        barrierDismissible: false,
        barrierColor: const Color(0x99000000),
        builder: (dialogContext) => _NetworkRequestErrorDialog(
          onConfirm: () => Navigator.of(dialogContext).pop(),
        ),
      ).whenComplete(() {
        _dialogOpen = false;
      });
    });
  }
}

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
          // if (showNetworkMessage)
          //   _networkErrorBanner(context, text: detailNetworkOfflineNoticeText),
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
      child: _noticeColumn(
        text,
        metrics,
        additionalMessage: additionalMessage,
      ),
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

class _NetworkRequestErrorDialog extends StatelessWidget {
  const _NetworkRequestErrorDialog({required this.onConfirm});

  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final maxWidth = math.min(340.0, size.width * 0.80);

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: EdgeInsets.symmetric(
        horizontal: size.width * 0.10,
        vertical: 20,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(10, 34, 10, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFD0D4DA), width: 1.2),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF474E5A), Color(0xFF282D35)],
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  '网络请求异常',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFFF5F7FA),
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(height: 34),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onConfirm,
                  borderRadius: BorderRadius.circular(6),
                  child: Ink(
                    height: 40,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: const Color(0xFF4AB0FF),
                        width: 0.8,
                      ),
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF2497F3), Color(0xFF0A66C2)],
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x40000000),
                          blurRadius: 3,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Text(
                        '确定',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
