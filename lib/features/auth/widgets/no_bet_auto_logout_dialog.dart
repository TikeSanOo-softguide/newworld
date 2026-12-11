import 'dart:math' as math;

import 'package:flutter/material.dart';

class NoBetAutoLogoutDialog extends StatefulWidget {
  const NoBetAutoLogoutDialog({super.key, required this.onConfirm});

  final Future<void> Function() onConfirm;

  @override
  State<NoBetAutoLogoutDialog> createState() => _NoBetAutoLogoutDialogState();
}

class _NoBetAutoLogoutDialogState extends State<NoBetAutoLogoutDialog> {
  bool _confirming = false;

  Future<void> _confirm() async {
    if (_confirming) return;
    setState(() => _confirming = true);
    await widget.onConfirm();
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final width = math.min(
      math.min(screenSize.width - 32, (screenSize.height - 32) / 0.737),
      math.min(520.0, math.max(280.0, screenSize.width * 0.682)),
    );
    final height = width * 0.737;
    final radius = width * 0.045;
    final buttonWidth = width * 0.366;
    final buttonHeight = math.max(44.0, height * 0.135);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: Material(
        color: const Color(0xCC000000),
        child: SafeArea(
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF666666),
                border: Border.all(color: Colors.white, width: 1.5),
                borderRadius: BorderRadius.circular(radius),
              ),
              child: SizedBox(
                width: width,
                height: height,
                child: Column(
                  children: [
                    SizedBox(height: height * 0.30),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: width * 0.035),
                      child: Text(
                        '您的账号已经被踢出',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: width * 0.061,
                          height: 1.2,
                        ),
                      ),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: buttonWidth,
                      height: buttonHeight,
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(radius * 0.32),
                        child: Ink(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0xFFFFB900), Color(0xFFF49A00)],
                            ),
                            borderRadius: BorderRadius.circular(radius * 0.32),
                          ),
                          child: InkWell(
                            onTap: _confirming ? null : _confirm,
                            borderRadius: BorderRadius.circular(radius * 0.32),
                            child: Center(
                              child: Text(
                                '确认',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: width * 0.052,
                                  height: 1,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: height * 0.10),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
