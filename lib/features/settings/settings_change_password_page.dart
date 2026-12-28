import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/widgets/app_dialog.dart';
import '../auth/auth_service.dart';
import '../auth/authenticated_session_host.dart';
import '../auth/password_validation.dart';

class SettingsChangePasswordPage extends ConsumerStatefulWidget {
  const SettingsChangePasswordPage({super.key});

  @override
  ConsumerState<SettingsChangePasswordPage> createState() =>
      _SettingsChangePasswordPageState();
}

class _SettingsChangePasswordPageState
    extends ConsumerState<SettingsChangePasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _oldPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _submitting = false;
  AutovalidateMode _autovalidateMode = AutovalidateMode.disabled;

  @override
  void dispose() {
    _oldPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _autovalidateMode = AutovalidateMode.onUserInteraction);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _submitting = true);
    String? failure;
    var sessionExpired = false;
    try {
      await ref
          .read(authServiceProvider)
          .changeMemberPassword(
            oldPassword: _oldPasswordController.text,
            newPassword: _newPasswordController.text,
            confirmPassword: _confirmPasswordController.text,
          );
    } on AuthException catch (error) {
      failure = error.message;
      sessionExpired = error.sessionExpired;
    } finally {
      if (mounted) setState(() => _submitting = false);
    }

    if (!mounted) return;
    if (failure != null) {
      await showGoldDialog(
        context: context,
        kind: GoldDialogKind.error,
        title: '提示',
        message: failure,
      );
      if (!mounted || !sessionExpired) return;
      await AuthenticatedSessionHost.requestExit(
        context,
        reason: SessionExitReason.authenticationExpired,
        sessionGeneration: ref.read(authServiceProvider).sessionGeneration,
      );
      if (mounted &&
          GoRouter.maybeOf(context) != null &&
          GoRouterState.of(context).uri.path != AppRoutes.login) {
        context.go(AppRoutes.login);
      }
      return;
    }

    _oldPasswordController.clear();
    _newPasswordController.clear();
    _confirmPasswordController.clear();
    await showGoldDialog(
      context: context,
      kind: GoldDialogKind.success,
      title: '成功',
      message: '密码修改成功',
    );
    if (mounted) context.go(AppRoutes.settings);
  }

  void _returnToSettings() {
    context.go(AppRoutes.settings);
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.white,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.black,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFF111111),
        resizeToAvoidBottomInset: true,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset('assets/images/ui_select_bg.jpg', fit: BoxFit.cover),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight - 36,
                      ),
                      child: Align(
                        alignment: constraints.maxHeight > 900
                            ? Alignment.center
                            : Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 900),
                          child: Form(
                            key: _formKey,
                            autovalidateMode: _autovalidateMode,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.start,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  '修改密码',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 24,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                                const SizedBox(height: 41),
                                FractionallySizedBox(
                                  widthFactor: 0.82,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _buildPasswordField(
                                        key: const ValueKey(
                                          'settings-old-password',
                                        ),
                                        label: '旧密码',
                                        controller: _oldPasswordController,
                                        textInputAction: TextInputAction.next,
                                        validator: (value) =>
                                            validateSettingsOldPassword(
                                              value ?? '',
                                            ),
                                      ),
                                      const SizedBox(height: 20),
                                      _buildPasswordField(
                                        key: const ValueKey(
                                          'settings-new-password',
                                        ),
                                        label: '新密码',
                                        controller: _newPasswordController,
                                        textInputAction: TextInputAction.next,
                                        validator: _validateNewPassword,
                                        onChanged: (_) {
                                          if (_autovalidateMode !=
                                              AutovalidateMode.disabled) {
                                            _formKey.currentState?.validate();
                                          }
                                        },
                                      ),
                                      const SizedBox(height: 34),
                                      _buildPasswordField(
                                        key: const ValueKey(
                                          'settings-confirm-password',
                                        ),
                                        label: '确认新密码',
                                        controller: _confirmPasswordController,
                                        textInputAction: TextInputAction.done,
                                        validator: (value) =>
                                            validateSettingsPasswordConfirmation(
                                              value ?? '',
                                              _newPasswordController.text,
                                            ),
                                        onFieldSubmitted: (_) => _submit(),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 50),
                                const Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _PasswordRule(text: '密码长度需为8-30个字符'),
                                    SizedBox(height: 22),
                                    _PasswordRule(text: '密码必须包含字母和数字'),
                                  ],
                                ),
                                const SizedBox(height: 42),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _PasswordActionButton(
                                        label: '提交',
                                        loading: _submitting,
                                        onPressed: _submitting ? null : _submit,
                                      ),
                                    ),
                                    const SizedBox(width: 28),
                                    Expanded(
                                      child: _PasswordActionButton(
                                        label: '返回',
                                        onPressed: _submitting
                                            ? null
                                            : _returnToSettings,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  String? _validateNewPassword(String? value) {
    final password = value ?? '';
    return validateSettingsNewPassword(password) ??
        validateSettingsPasswordsDiffer(_oldPasswordController.text, password);
  }

  Widget _buildPasswordField({
    required Key key,
    required String label,
    required TextEditingController controller,
    required TextInputAction textInputAction,
    required String? Function(String?) validator,
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onFieldSubmitted,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
        SizedBox(
          height: 52,
          child: TextFormField(
            key: key,
            controller: controller,
            obscureText: true,
            enabled: !_submitting,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.visiblePassword,
            textInputAction: textInputAction,
            onChanged: onChanged,
            onFieldSubmitted: onFieldSubmitted,
            validator: validator,
            style: const TextStyle(color: Colors.white, fontSize: 18),
            decoration: InputDecoration(
              filled: true,
              fillColor: const Color(0x80111111),
              prefixIcon: const Icon(
                Icons.lock_open_outlined,
                size: 30,
                color: Color(0xFFE0E0E0),
              ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 64,
                minHeight: 52,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: const BorderSide(
                  color: Color(0xFF777777),
                  width: 1,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: const BorderSide(
                  color: Color(0xFFDDDDDD),
                  width: 1,
                ),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: const BorderSide(
                  color: Color(0xFFE57373),
                  width: 1,
                ),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: const BorderSide(
                  color: Color(0xFFE57373),
                  width: 1,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PasswordRule extends StatelessWidget {
  const _PasswordRule({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 7),
          child: Icon(Icons.circle, size: 16, color: Colors.white),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              height: 1.3,
            ),
          ),
        ),
      ],
    );
  }
}

class _PasswordActionButton extends StatelessWidget {
  const _PasswordActionButton({
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF286E1B),
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFF286E1B),
          disabledForegroundColor: Colors.white70,
          elevation: 0,
          side: const BorderSide(color: Color(0xFFB7C7B0), width: 1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          textStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.w400),
        ),
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Text(label),
      ),
    );
  }
}
