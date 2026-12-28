import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/app_dialog.dart';
import 'auth_service.dart';
import 'no_bet_auto_logout_watcher.dart';

const firstLoginSuccessDialogRouteName = 'first-login-success';

/// Shows the first-login success dialog on an owned root-navigator route.
///
/// The dialog stays visible after the exited generation is no longer current.
/// It closes only when the user confirms it, when Host recovery replaces the
/// owning shell, or when a newer authenticated session makes this generation
/// obsolete.
Future<bool> showFirstLoginSuccessDialog({
  required BuildContext context,
  required int sessionGeneration,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  final route = DialogRoute<bool>(
    context: navigator.context,
    builder: (dialogContext) {
      return FirstLoginSuccessDialog(sessionGeneration: sessionGeneration);
    },
    barrierColor: const Color(0xC4060504),
    barrierDismissible: true,
    themes: themes,
    settings: const RouteSettings(name: firstLoginSuccessDialogRouteName),
  );
  final accepted = await navigator.push<bool>(route);
  return accepted == true;
}

class FirstLoginSuccessDialog extends ConsumerStatefulWidget {
  const FirstLoginSuccessDialog({required this.sessionGeneration, super.key});

  final int sessionGeneration;

  @override
  ConsumerState<FirstLoginSuccessDialog> createState() =>
      _FirstLoginSuccessDialogState();
}

class _FirstLoginSuccessDialogState
    extends ConsumerState<FirstLoginSuccessDialog> {
  bool _dismissScheduled = false;

  @override
  Widget build(BuildContext context) {
    ref.listen(noBetAutoLogoutWatcherProvider, (previous, next) {
      if (next.sessionActive) {
        _scheduleObsoleteDismiss();
      }
    });
    if (ref.watch(noBetAutoLogoutWatcherProvider).sessionActive) {
      _scheduleObsoleteDismiss();
    }

    return GoldDialog(
      title: '成功',
      message: '密码已修改，请重新登录',
      kind: GoldDialogKind.success,
      confirmLabel: '确定',
      cancelLabel: null,
    );
  }

  void _scheduleObsoleteDismiss() {
    if (_dismissScheduled) return;
    _dismissScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _dismissScheduled = false;
      _dismissIfObsolete();
    });
  }

  void _dismissIfObsolete() {
    if (!mounted) return;
    final sessionActive = ref
        .read(noBetAutoLogoutWatcherProvider)
        .sessionActive;
    final auth = ref.read(authServiceProvider);
    if (!sessionActive || auth.isCurrentSession(widget.sessionGeneration)) {
      return;
    }

    final route = ModalRoute.of(context);
    if (route == null ||
        !route.isActive ||
        route.settings.name != firstLoginSuccessDialogRouteName) {
      return;
    }
    route.navigator?.removeRoute(route);
  }
}
