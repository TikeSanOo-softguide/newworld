import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../lobby/realtime/live_table_events.dart';
import '../card_images.dart';

/// How long a dealt card stays face down before it turns over.
///
/// This is the member site's delay. The recording shows the back held, then
/// the turn, but the socket event is not in the video, so the hold itself
/// was not measured.
const cardRevealDelay = Duration(milliseconds: 500);

/// Y-axis turn measured on BACCARAT_detail: full back at 59.4s, edge-on at
/// 59.6s, face up at 59.8s.
const cardFlipDuration = Duration(milliseconds: 400);

/// Vertical card measured on the 1800×2880 frames: about 256×321 px.
const cardFaceAspect = 321 / 256;

/// Live cards drawn on the betting board. It only paints [snapshot].
///
/// Cards live in a bounded lower tray so they never spill into the pair /
/// lucky-6 header row. Each side (闲 / 庄) keeps its own column; a 3rd card
/// stays with that column as a landscape card above the pair.
class LiveCardOverlay extends StatelessWidget {
  const LiveCardOverlay({
    super.key,
    required this.snapshot,
    required this.longhu,
    this.revealAfter = cardRevealDelay,
  });

  final DeskCardSnapshot? snapshot;
  final bool longhu;
  final Duration revealAfter;

  @override
  Widget build(BuildContext context) {
    final hand = snapshot;
    if (hand == null || hand.kind == DeskCardKind.empty) {
      return const SizedBox.shrink();
    }
    if (longhu && hand.kind != DeskCardKind.longhu) {
      return const SizedBox.shrink();
    }
    if (!longhu && hand.kind != DeskCardKind.baccarat) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          if (!width.isFinite ||
              !height.isFinite ||
              width <= 0 ||
              height <= 0) {
            return const SizedBox.shrink();
          }
          return longhu
              ? _longhu(hand, width, height)
              : _baccarat(hand, width, height);
        },
      ),
    );
  }

  Widget _baccarat(DeskCardSnapshot hand, double width, double height) {
    // Bottom pair size/position is permanent: always fills the 闲/庄 section
    // (lower 50% of the board), whether or not a 3rd card exists.
    // 3rd card sits in the upper section (top: 0) and never changes that.
    const bottomInset = 2.5;
    const topInset = 0.0;
    const textGap = 5.0;
    final sectionHeight = height * 0.5;

    final trayPadX = width * 0.04;
    final centerGap = width * 0.06;
    final columnWidth =
        math.max(1.0, (width - trayPadX * 2 - centerGap) / 2);
    var gap = width * 0.018;

    // Permanent bottom-pair metrics from the 闲/庄 section only.
    final cardHeight = math.max(1.0, sectionHeight - bottomInset);
    var cardWidth = cardHeight / cardFaceAspect;
    if (cardWidth * 2 + gap > columnWidth) {
      cardWidth = math.max(1.0, (columnWidth - gap) / 2);
      gap = math.min(gap, math.max(0.0, columnWidth - cardWidth * 2));
    }
    final tag = cardWidth * 0.289;
    final tagHeight = tag * 0.89;

    // 3rd card uses the same face size when it fits; otherwise shrink only the
    // 3rd card so the bottom pair stays unchanged.
    var thirdWidth = cardWidth;
    var thirdHeight = cardHeight;
    var thirdSpan = thirdWidth;
    final badgeBottom = bottomInset + cardHeight + textGap;
    final badgeTopFromTop = height - badgeBottom - tagHeight;
    final maxThirdSpan = math.max(1.0, badgeTopFromTop - textGap - topInset);
    if (thirdSpan > maxThirdSpan) {
      final scale = maxThirdSpan / thirdSpan;
      thirdWidth *= scale;
      thirdHeight *= scale;
      thirdSpan = thirdWidth;
    }

    final pairWidth = cardWidth * 2 + gap;
    final playerLeft =
        trayPadX + math.max(0.0, (columnWidth - pairWidth) / 2);
    final bankerLeft = trayPadX +
        columnWidth +
        centerGap +
        math.max(0.0, (columnWidth - pairWidth) / 2);

    return Stack(
      key: const ValueKey('baccarat-card-tray'),
      clipBehavior: Clip.none,
      children: [
        _pair(
          hand: hand,
          slots: const ['p1', 'p2'],
          third: 'p3',
          label: '闲',
          labelColor: const Color(0xFF0020F8),
          left: playerLeft,
          bottomInset: bottomInset,
          topInset: topInset,
          textGap: textGap,
          cardWidth: cardWidth,
          cardHeight: cardHeight,
          thirdWidth: thirdWidth,
          thirdHeight: thirdHeight,
          tag: tag,
          gap: gap,
        ),
        _pair(
          hand: hand,
          slots: const ['b1', 'b2'],
          third: 'b3',
          label: '庄',
          labelColor: const Color(0xFFF0454A),
          left: bankerLeft,
          bottomInset: bottomInset,
          topInset: topInset,
          textGap: textGap,
          cardWidth: cardWidth,
          cardHeight: cardHeight,
          thirdWidth: thirdWidth,
          thirdHeight: thirdHeight,
          tag: tag,
          gap: gap,
        ),
      ],
    );
  }

  Widget _pair({
    required DeskCardSnapshot hand,
    required List<String> slots,
    required String third,
    required String label,
    required Color labelColor,
    required double left,
    required double bottomInset,
    required double topInset,
    required double textGap,
    required double cardWidth,
    required double cardHeight,
    required double thirdWidth,
    required double thirdHeight,
    required double tag,
    required double gap,
  }) {
    final first = hand.slots[slots[0]];
    final second = hand.slots[slots[1]];
    final extra = hand.slots[third];
    final cards = <Widget>[
      if (first != null)
        _DealtCard(
          slot: slots[0],
          code: first,
          width: cardWidth,
          height: cardHeight,
          revealAfter: revealAfter,
        ),
      if (first != null && second != null) SizedBox(width: gap),
      if (second != null)
        _DealtCard(
          slot: slots[1],
          code: second,
          width: cardWidth,
          height: cardHeight,
          revealAfter: revealAfter,
        ),
    ];
    if (cards.isEmpty && extra == null) return const SizedBox.shrink();
    final tagHeight = tag * 0.89;
    final pairWidth = cardWidth * 2 + gap;
    final thirdSpan = thirdWidth;
    final thirdLeft = left + (pairWidth - thirdHeight) / 2;
    // Badge always 5px above the permanent bottom pair.
    final badgeBottom = bottomInset + cardHeight + textGap;
    return Positioned.fill(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (cards.isNotEmpty)
            Positioned(
              left: left,
              bottom: bottomInset,
              width: pairWidth,
              height: cardHeight,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: cards,
              ),
            ),
          if (cards.isNotEmpty)
            Positioned(
              left: left + (pairWidth - tag) / 2,
              bottom: badgeBottom,
              width: tag,
              height: tagHeight,
              child: _HandTag(label: label, color: labelColor, width: tag),
            ),
          // 3rd card — top: 0 on the board wrapper; size independent of bottom.
          if (extra != null)
            Positioned(
              left: thirdLeft,
              top: topInset,
              width: thirdHeight,
              height: thirdSpan,
              child: RotatedBox(
                key: ValueKey<String>('card-$third-rotated'),
                quarterTurns: 1,
                child: SizedBox(
                  width: thirdWidth,
                  height: thirdHeight,
                  child: _DealtCard(
                    slot: third,
                    code: extra,
                    width: thirdWidth,
                    height: thirdHeight,
                    revealAfter: revealAfter,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _longhu(DeskCardSnapshot hand, double width, double height) {
    final cardWidth = math.min(width * 0.1458, height / 1.65);
    final cardHeight = cardWidth * cardFaceAspect;
    final bottom = math.max(1.0, height * 0.012);
    final tag = cardWidth * 0.289;
    // Dragon card starts at 402/1760 of the board and overlaps the center.
    final innerLeft = width * 0.2284;
    Widget? side(String slot, String label, Color color, double left) {
      final code = hand.slots[slot];
      if (code == null) return null;
      return Positioned(
        left: left,
        bottom: bottom,
        width: cardWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _HandTag(label: label, color: color, width: tag),
            SizedBox(height: cardHeight * 0.084),
            _DealtCard(
              slot: slot,
              code: code,
              width: cardWidth,
              height: cardHeight,
              revealAfter: revealAfter,
            ),
          ],
        ),
      );
    }

    return Stack(
      children: [
        ?side('dragon', '龙', const Color(0xFFFF4A4D), innerLeft),
        ?side(
          'tiger',
          '虎',
          const Color(0xFF0020F8),
          width - innerLeft - cardWidth,
        ),
      ],
    );
  }
}

class _HandTag extends StatelessWidget {
  const _HandTag({
    required this.label,
    required this.color,
    required this.width,
  });

  final String label;
  final Color color;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: width * 0.89,
      alignment: Alignment.center,
      color: Colors.white,
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: width * 0.62,
          fontWeight: FontWeight.w900,
          height: 1,
        ),
      ),
    );
  }
}

class _DealtCard extends StatefulWidget {
  const _DealtCard({
    required this.slot,
    required this.code,
    required this.width,
    required this.height,
    required this.revealAfter,
  });

  final String slot;
  final String code;
  final double width;
  final double height;
  final Duration revealAfter;

  @override
  State<_DealtCard> createState() => _DealtCardState();
}

class _DealtCardState extends State<_DealtCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turn;
  Timer? _wait;
  var _faceUp = false;

  @override
  void initState() {
    super.initState();
    _turn = AnimationController(vsync: this, duration: cardFlipDuration);
    _arm(widget.code);
  }

  @override
  void didUpdateWidget(_DealtCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.code != widget.code) _arm(widget.code);
  }

  void _arm(String code) {
    _wait?.cancel();
    _faceUp = false;
    _turn.value = 0;
    if (cardFaceAsset(code) == null) return;
    _wait = Timer(widget.revealAfter, () {
      if (!mounted) return;
      setState(() => _faceUp = true);
      _turn.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final face = cardFaceAsset(widget.code);
    return AnimatedBuilder(
      animation: _turn,
      builder: (context, child) {
        final angle = _faceUp ? _turn.value * math.pi : 0.0;
        final pastEdge = angle > math.pi / 2;
        final shown = pastEdge ? angle - math.pi : angle;
        final asset = pastEdge && face != null ? face : cardBackAsset;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateY(shown),
          child: Image.asset(
            asset,
            key: ValueKey<String>('card-${widget.slot}'),
            width: widget.width,
            height: widget.height,
            fit: BoxFit.fill,
            errorBuilder: (context, error, stackTrace) => Image.asset(
              cardBackAsset,
              key: ValueKey<String>('card-${widget.slot}-back'),
              width: widget.width,
              height: widget.height,
              fit: BoxFit.fill,
            ),
          ),
        );
      },
    );
  }
}
