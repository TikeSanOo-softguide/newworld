import 'package:flutter/material.dart';

import '../desk_result_indicators.dart';

const crossDeskDeskInk = Color(0xFF3DDC6A);
const crossDeskWinInk = Color(0xFF3DDC6A);
const crossDeskLossInk = Color(0xFFFF2020);
const crossDeskZeroInk = Color(0xFFFFFFFF);

const crossDeskBarDecoration = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    stops: [0.0, 0.22, 0.50, 0.78, 1.0],
    colors: [
      Color(0x26262626),
      Color(0x991E1E1E),
      Color(0xB31A1A1A),
      Color(0x991E1E1E),
      Color(0x26262626),
    ],
  ),
  borderRadius: BorderRadius.all(Radius.circular(6)),
);

/// Bar across the top of the betting board.
///
/// The complete notice is centered on one line and colored by its result. The
/// bar does not take hits.
class CrossDeskResultBar extends StatelessWidget {
  const CrossDeskResultBar({super.key, required this.content});

  final CrossDeskBarContent content;

  @override
  Widget build(BuildContext context) {
    final message = content.verdict == null
        ? '${content.deskLabel} ${content.amount}'
        : '${content.deskLabel} ${content.verdict} ${content.amount}';
    final ink = _barInk(content.amountTone);
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final fontSize = (constraints.maxWidth / message.length * 0.72).clamp(
            14.0,
            28.0,
          );
          final style = TextStyle(
            color: ink,
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            height: 1.05,
          );
          return DecoratedBox(
            key: const ValueKey('cross-desk-announcement'),
            decoration: crossDeskBarDecoration,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: fontSize * 0.35,
                vertical: fontSize * 0.22,
              ),
              child: Center(child: _barText(message, style)),
            ),
          );
        },
      ),
    );
  }
}

Widget _barText(String text, TextStyle style) {
  return FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      text,
      maxLines: 1,
      softWrap: false,
      textAlign: TextAlign.center,
      style: style,
    ),
  );
}

Color _barInk(String tone) {
  if (tone == 'loss') return crossDeskLossInk;
  if (tone == 'zero') return crossDeskZeroInk;
  return crossDeskWinInk;
}

/// Yellow circle and red ¥ shown beside a desk that has a confirmed stake.
class DeskConfirmedBetMark extends StatelessWidget {
  const DeskConfirmedBetMark({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: Color(0xFFFACC15),
        shape: BoxShape.circle,
      ),
      child: Text(
        '¥',
        style: TextStyle(
          color: const Color(0xFFDC2626),
          fontSize: size * 0.72,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
    );
  }
}
