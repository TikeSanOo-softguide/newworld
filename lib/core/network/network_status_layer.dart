import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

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
