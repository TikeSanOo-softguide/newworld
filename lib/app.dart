import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/app_constants.dart';
import 'core/network/network_connectivity.dart';
import 'core/network/network_status_layer.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

class NewsworldApp extends ConsumerStatefulWidget {
  const NewsworldApp({super.key});

  @override
  ConsumerState<NewsworldApp> createState() => _NewsworldAppState();
}

class _NewsworldAppState extends ConsumerState<NewsworldApp> {
  DateTime? _lastPressedAt;
  bool _showExitPrompt = false;
  Timer? _hideTimer;

  late final _GlobalBackDispatcher _backDispatcher = _GlobalBackDispatcher(
    onBack: _handleBackButton,
  );

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  Future<bool> _handleBackButton() async {
    final now = DateTime.now();
    final isDoubleTap =
        _lastPressedAt != null &&
        now.difference(_lastPressedAt!) <= const Duration(seconds: 2);

    _hideTimer?.cancel();

    if (isDoubleTap) {
      // Second tap within 2 seconds: exit immediately
      SystemNavigator.pop();
      return true;
    } else {
      // First tap: show bottom prompt and hide it after 2 seconds
      _lastPressedAt = now;
      setState(() => _showExitPrompt = true);

      _hideTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) {
          setState(() => _showExitPrompt = false);
        }
      });
      return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final connectivity = ref.watch(networkConnectivityProvider);

    return MaterialApp.router(
      title: AppConstants.brandName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      color: const Color(0xFF080808),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routeInformationProvider: router.routeInformationProvider,
      routeInformationParser: router.routeInformationParser,
      routerDelegate: router.routerDelegate,
      backButtonDispatcher: _backDispatcher,
      builder: (context, child) {
        return Stack(
          children: [
            if (child != null)
              NetworkStatusLayer(
                router: router,
                connectivity: connectivity,
                child: child,
              ),

            // Bottom message shown only on the 1st back tap
            if (_showExitPrompt)
              Positioned(
                bottom: 32,
                left: 0,
                right: 0,
                child: Material(
                  color: Colors.transparent,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E1E1E),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: const Text(
                        '再按一次退出应用', // "Press back again to exit"
                        style: TextStyle(color: Colors.white, fontSize: 14),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _GlobalBackDispatcher extends RootBackButtonDispatcher {
  _GlobalBackDispatcher({required this.onBack});

  final Future<bool> Function() onBack;

  @override
  Future<bool> didPopRoute() => onBack();
}
