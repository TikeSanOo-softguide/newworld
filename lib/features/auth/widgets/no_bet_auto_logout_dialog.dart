import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

const noBetAutoLogoutDialogDuration = Duration(seconds: 3);

class NoBetAutoLogoutDialog extends StatefulWidget {
  const NoBetAutoLogoutDialog({
    super.key,
    required this.onConfirm,
    this.onAutoConfirm,
  });

  final Future<void> Function() onConfirm;
  final Future<void> Function()? onAutoConfirm;

  @override
  State<NoBetAutoLogoutDialog> createState() => _NoBetAutoLogoutDialogState();
}

class _NoBetAutoLogoutDialogState extends State<NoBetAutoLogoutDialog> {
  bool _confirming = false;
  late final Timer _autoLogoutTimer;

  @override
  void initState() {
    super.initState();
    _autoLogoutTimer = Timer(noBetAutoLogoutDialogDuration, () {
      unawaited(_confirm(automatic: true));
    });
  }

  Future<void> _confirm({bool automatic = false}) async {
    if (_confirming) return;
    setState(() => _confirming = true);
    _autoLogoutTimer.cancel();
    if (automatic) {
      await (widget.onAutoConfirm ?? widget.onConfirm)();
    } else {
      await widget.onConfirm();
    }
  }

  @override
  void dispose() {
    _autoLogoutTimer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: Material(
        color: const Color(0xCC000000),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final panel = _panelSize(constraints.biggest);
              final width = panel.width;
              final height = panel.height;
              final radius = (width * 0.045).clamp(8.0, 18.0);
              final messageSize = (width * 0.058).clamp(16.0, 24.0);
              final buttonWidth = (width * 0.38).clamp(96.0, 180.0);
              final buttonHeight = math.min(
                (height * 0.18).clamp(40.0, 52.0),
                height * 0.28,
              );
              final buttonTextSize = (width * 0.048).clamp(14.0, 20.0);

              return Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF666666),
                    border: Border.all(color: Colors.white, width: 1.5),
                    borderRadius: BorderRadius.circular(radius),
                  ),
                  child: SizedBox(
                    width: width,
                    height: height,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        width * 0.06,
                        height * 0.12,
                        width * 0.06,
                        height * 0.10,
                      ),
                      child: Column(
                        children: [
                          Expanded(
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '您的账号已经被踢出',
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: messageSize,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            width: math.min(buttonWidth, width * 0.72),
                            height: buttonHeight,
                            child: Material(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(
                                radius * 0.32,
                              ),
                              child: Ink(
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Color(0xFFFFB900),
                                      Color(0xFFF49A00),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    radius * 0.32,
                                  ),
                                ),
                                child: InkWell(
                                  onTap: _confirming ? null : () => _confirm(),
                                  borderRadius: BorderRadius.circular(
                                    radius * 0.32,
                                  ),
                                  child: Center(
                                    child: Text(
                                      '确认',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: buttonTextSize,
                                        height: 1,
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
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Phone width follows the screen. A short or landscape viewport keeps the
/// same panel inside the visible area, and a tablet stops growing at 440.
Size _panelSize(Size space) {
  const gutter = 20.0;
  final widthBudget = math.max(0.0, space.width - gutter * 2);
  final heightBudget = math.max(0.0, space.height - gutter * 2);
  final width = math.min(widthBudget, math.min(440.0, space.width * 0.86));
  final height = math.min(
    heightBudget,
    math.min(width * 0.72, space.height * 0.46),
  );
  return Size(width, height);
}
