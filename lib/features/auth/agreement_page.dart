import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import 'agreement_repository.dart';
import 'auth_service.dart';
import 'authenticated_session_host.dart';
import 'no_bet_auto_logout_watcher.dart';

/// Member site agreement shown after a successful returning login.
class AgreementPage extends ConsumerStatefulWidget {
  const AgreementPage({super.key});

  @override
  ConsumerState<AgreementPage> createState() => _AgreementPageState();
}

class _AgreementPageState extends ConsumerState<AgreementPage> {
  static const String _headerAsset = 'assets/images/agreement_header.png';
  static const String _backgroundAsset = 'assets/images/loading_bg.png';

  final ScrollController _scrollController = ScrollController();
  bool _rejecting = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _reject() async {
    if (_rejecting) return;
    final sessionGeneration = ref.read(authServiceProvider).sessionGeneration;
    setState(() => _rejecting = true);
    try {
      await AuthenticatedSessionHost.requestExit(
        context,
        reason: SessionExitReason.manual,
        sessionGeneration: sessionGeneration,
        waitForRemote: true,
      );
    } finally {
      final auth = ref.read(authServiceProvider);
      final sessionActive = ref
          .read(noBetAutoLogoutWatcherProvider)
          .sessionActive;
      if (mounted &&
          !sessionActive &&
          !auth.isCurrentSession(sessionGeneration) &&
          GoRouter.maybeOf(context) != null &&
          GoRouterState.of(context).uri.path != AppRoutes.login) {
        context.go(AppRoutes.login);
      }
    }
  }

  void _agree() {
    if (_rejecting) return;
    context.go('${AppRoutes.lobby}?notice=1');
  }

  @override
  Widget build(BuildContext context) {
    final agreementAsync = ref.watch(agreementContentProvider);
    final title = agreementAsync.maybeWhen(
      data: (content) => content.title,
      orElse: () => AgreementContent.defaultTitle,
    );
    final canAgree = agreementAsync.maybeWhen(
      data: (content) => !content.isEmpty,
      orElse: () => false,
    );

    final screenSize = MediaQuery.sizeOf(context);
    final screenWidth = screenSize.width;
    final screenHeight = screenSize.height;
    final isTablet = screenWidth >= 600;
    final headerWidth = (screenWidth * 0.85).clamp(240.0, 680.0);
    final textBoxWidth = (screenWidth * 0.76).clamp(210.0, 608.0);
    final buttonWidth = (screenWidth * 0.20).clamp(72.0, 160.0);
    final buttonHeight = (screenHeight * 0.05).clamp(36.0, 52.0);
    final buttonGap = (screenWidth * 0.09).clamp(20.0, 64.0);
    final buttonTopGap = (screenHeight * 0.046).clamp(16.0, 40.0);

    return PopScope(
      canPop: false,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: Color(0xFF0A0A0A),
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        child: Scaffold(
          backgroundColor: const Color(0xFF0A0A0A),
          body: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                _backgroundAsset,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    const ColoredBox(color: Color(0xFF0B0B0B)),
              ),
              SafeArea(
                child: LayoutBuilder(
                  builder: (context, safeConstraints) {
                    final modalHeight = (screenHeight * 0.80).clamp(
                      0.0,
                      safeConstraints.maxHeight,
                    );
                    // agreement_header.png is 2172x724 (3:1) with
                    // transparent margins above/below the banner.
                    final headerHeight = headerWidth / 3;
                    final cardTopOffset = headerHeight * 0.46;
                    final cardTopContentPadding =
                        (headerHeight * 0.10).clamp(12.0, 22.0);

                    return Center(
                      child: SizedBox(
                        width: headerWidth,
                        height: modalHeight,
                        child: Column(
                          children: [
                            Expanded(
                              child: Stack(
                                clipBehavior: Clip.none,
                                alignment: Alignment.topCenter,
                                children: [
                                  Positioned(
                                    top: cardTopOffset,
                                    bottom: 0,
                                    width: textBoxWidth,
                                    child: _AgreementPanel(
                                      agreementAsync: agreementAsync,
                                      scrollController: _scrollController,
                                      isTablet: isTablet,
                                      topContentPadding: cardTopContentPadding,
                                      onRetry: () => ref.invalidate(
                                        agreementContentProvider,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: 0,
                                    width: headerWidth,
                                    height: headerHeight,
                                    child: IgnorePointer(
                                      child: Semantics(
                                        label: title,
                                        image: true,
                                        child: Image.asset(
                                          _headerAsset,
                                          fit: BoxFit.fitWidth,
                                          alignment: Alignment.topCenter,
                                          errorBuilder: (_, _, _) => Center(
                                            child: Text(
                                              title,
                                              style: TextStyle(
                                                color: const Color(0xFFF6E2A0),
                                                fontSize: isTablet ? 22 : 18,
                                                fontWeight: FontWeight.w700,
                                                letterSpacing: 2,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: buttonTopGap),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _AgreementActionButton(
                                  label: '同意',
                                  gradientColors: const [
                                    Color(0xFFEF5350),
                                    Color(0xFFD32F2F),
                                    Color(0xFFB71C1C),
                                    Color(0xFF8E1111),
                                  ],
                                  borderColor: const Color(0x88FF8A80),
                                  shadowColor: const Color(0x99000000),
                                  enabled: canAgree && !_rejecting,
                                  isTablet: isTablet,
                                  width: buttonWidth,
                                  height: buttonHeight,
                                  onPressed: _agree,
                                ),
                                SizedBox(width: buttonGap),
                                _AgreementActionButton(
                                  label: '拒绝',
                                  gradientColors: const [
                                    Color(0xFFE0E0E0),
                                    Color(0xFFB4B4B4),
                                    Color(0xFF8A8A8A),
                                    Color(0xFF6B6B6B),
                                  ],
                                  borderColor: const Color(0x88EEEEEE),
                                  shadowColor: const Color(0x99000000),
                                  enabled: !_rejecting,
                                  isTablet: isTablet,
                                  width: buttonWidth,
                                  height: buttonHeight,
                                  onPressed: _reject,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AgreementPanel extends StatelessWidget {
  const _AgreementPanel({
    required this.agreementAsync,
    required this.scrollController,
    required this.isTablet,
    required this.topContentPadding,
    required this.onRetry,
  });

  final AsyncValue<AgreementContent> agreementAsync;
  final ScrollController scrollController;
  final bool isTablet;
  final double topContentPadding;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0x78323232),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(
          color: const Color(0x26FFFFFF),
          width: 0.8,
        ),
      ),
      child: agreementAsync.when(
        loading: () => Padding(
          padding: EdgeInsets.only(top: topContentPadding),
          child: const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: CasinoColors.gold),
                SizedBox(height: 12),
                Text(
                  '正在加载协议条款...',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ),
          ),
        ),
        error: (_, _) => Padding(
          padding: EdgeInsets.only(top: topContentPadding),
          child: _AgreementStatusMessage(
            message: '协议内容加载失败，请检查网络后重试',
            onRetry: onRetry,
          ),
        ),
        data: (content) {
          if (content.isEmpty) {
            return Padding(
              padding: EdgeInsets.only(top: topContentPadding),
              child: _AgreementStatusMessage(
                message: '暂无协议条款内容',
                onRetry: onRetry,
              ),
            );
          }
          final textSize = isTablet ? 16.0 : 14.0;
          final horizontalPadding = isTablet ? 24.0 : 16.0;

          return Scrollbar(
            controller: scrollController,
            thumbVisibility: true,
            child: ListView.separated(
              controller: scrollController,
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                topContentPadding,
                horizontalPadding,
                isTablet ? 20.0 : 14.0,
              ),
              itemCount: content.clauses.length,
              separatorBuilder: (_, _) => SizedBox(height: isTablet ? 8 : 6),
              itemBuilder: (context, index) {
                final clause = content.clauses[index];
                return Text(
                  clause.text,
                  textAlign: TextAlign.left,
                  style: TextStyle(
                    color: const Color(0xFFE6E6E6),
                    fontSize: textSize,
                    height: 1.48,
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _AgreementStatusMessage extends StatelessWidget {
  const _AgreementStatusMessage({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFE6E6E6), fontSize: 15),
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: onRetry,
              style: OutlinedButton.styleFrom(
                foregroundColor: CasinoColors.gold,
                side: const BorderSide(color: CasinoColors.gold),
              ),
              child: const Text('重新加载'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AgreementActionButton extends StatelessWidget {
  const _AgreementActionButton({
    required this.label,
    required this.gradientColors,
    required this.borderColor,
    required this.shadowColor,
    required this.enabled,
    required this.isTablet,
    required this.width,
    required this.height,
    required this.onPressed,
  });

  final String label;
  final List<Color> gradientColors;
  final Color borderColor;
  final Color shadowColor;
  final bool enabled;
  final bool isTablet;
  final double width;
  final double height;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: borderColor, width: 0.9),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: gradientColors,
          ),
          boxShadow: [
            BoxShadow(
              color: shadowColor,
              offset: const Offset(0, 2),
              blurRadius: 6,
            ),
          ],
        ),
        child: SizedBox(
          width: width,
          height: height,
          child: TextButton(
            onPressed: enabled ? onPressed : null,
            style: TextButton.styleFrom(
              minimumSize: Size(width, height),
              padding: EdgeInsets.zero,
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: Colors.white,
                fontSize: isTablet ? 19 : 17,
                fontWeight: FontWeight.w700,
                letterSpacing: 3,
                shadows: const [
                  Shadow(
                    color: Color(0x88000000),
                    offset: Offset(0, 1),
                    blurRadius: 2,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
