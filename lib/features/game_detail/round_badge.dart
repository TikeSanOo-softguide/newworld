import 'package:flutter/material.dart';

/// Two-line result pill for the open desk.
///
/// The first line is the round outcome. The second line is this member's
/// net when they are in `userNetAmounts`, including zero. Absence means
/// they had no bet on the round.
class RoundResultPill {
  const RoundResultPill({
    required this.outcome,
    required this.detail,
    required this.detailIsNote,
    required this.outcomeInk,
  });

  final String outcome;
  final String detail;

  /// `本局未下注` is white. A numeric net is green when it is not negative.
  final bool detailIsNote;

  /// Betting-board color for [outcome].
  final Color outcomeInk;
}

const roundOutcomePlayerInk = Color(0xFF3B91C7);
const roundOutcomeBankerInk = Color(0xFFF2172D);
const roundOutcomeTieInk = Color(0xFF32B760);
const roundOutcomeDragonInk = Color(0xFFF2172D);
const roundOutcomeTigerInk = Color(0xFF3B91C7);

const roundNetPositiveInk = Color(0xFF3DDC6A);
const roundNetNegativeInk = Color(0xFFFF2020);
const roundNoBetInk = Color(0xFFFFFFFF);

Color roundOutcomeInkFor(String token) {
  return switch (token) {
    'player' => roundOutcomePlayerInk,
    'banker' => roundOutcomeBankerInk,
    'tie' => roundOutcomeTieInk,
    'dragon' => roundOutcomeDragonInk,
    'tiger' => roundOutcomeTigerInk,
    _ => roundNetPositiveInk,
  };
}

/// Second-line ink. Zero stays with the positive green. A leading minus is a loss.
Color roundResultDetailInk({
  required String detail,
  required bool detailIsNote,
}) {
  if (detailIsNote) return roundNoBetInk;
  if (detail.startsWith('-')) return roundNetNegativeInk;
  return roundNetPositiveInk;
}

const currentRoundNoBetNote = '本局未下注';

/// Outcome from the result key, then this member's net or [currentRoundNoBetNote].
///
/// A missing member id cannot tell absence from a not-yet-loaded profile,
/// so the pill waits. A present net of zero is shown as `0`.
RoundResultPill? memberRoundBadge({
  required String resultKey,
  required int? memberId,
  required Map<int, num> netAmounts,
  required bool longhu,
}) {
  final main = _mainOutcome(resultKey, longhu: longhu);
  if (main == null || memberId == null) return null;
  final outcome = main.noun == '和' ? main.noun : '${main.noun}赢';
  final outcomeInk = roundOutcomeInkFor(main.token);
  if (!netAmounts.containsKey(memberId)) {
    return RoundResultPill(
      outcome: outcome,
      detail: currentRoundNoBetNote,
      detailIsNote: true,
      outcomeInk: outcomeInk,
    );
  }
  return RoundResultPill(
    outcome: outcome,
    detail: _amount(netAmounts[memberId]!),
    detailIsNote: false,
    outcomeInk: outcomeInk,
  );
}

typedef _MainOutcome = ({String token, String noun});

_MainOutcome? _mainOutcome(String resultKey, {required bool longhu}) {
  const baccarat = {'player': '闲', 'banker': '庄', 'tie': '和'};
  const dragon = {'dragon': '龙', 'tiger': '虎', 'tie': '和'};
  final names = longhu ? dragon : baccarat;
  for (final token in resultKey.split('|')) {
    final key = token.trim();
    final noun = names[key];
    if (noun != null) return (token: key, noun: noun);
  }
  return null;
}

String _amount(num value) {
  if (value == value.roundToDouble()) return value.toInt().toString();
  return '$value';
}
