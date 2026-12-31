import '../lobby/realtime/desk_betting_clock.dart';

/// Page-scoped storage for the active desk policy clock and per-desk countdowns.
///
/// [DeskBettingClock] and [DeskCountdown] stay distinct. Callers supply
/// monotonic [Duration] values. This book does not own a ticker, HTTP,
/// sockets, widgets, or Riverpod lifecycle.
class DetailDeskClockBook {
  DeskBettingClock _activePolicy = const DeskBettingClock();
  final Map<int, DeskCountdown> _countdowns = <int, DeskCountdown>{};
  final Map<int, int> _revisions = <int, int>{};

  DeskBettingClock get activePolicy => _activePolicy;

  DeskCountdown? countdown(int deskId) => _countdowns[deskId];

  bool hasCountdown(int deskId) => _countdowns.containsKey(deskId);

  int revision(int deskId) => _revisions[deskId] ?? 0;

  bool revisionUnchanged(int deskId, int expected) =>
      revision(deskId) == expected;

  int remainingAt(int deskId, Duration now) =>
      _countdowns[deskId]?.remainingAt(now) ?? 0;

  double progressAt(int deskId, Duration now) =>
      _countdowns[deskId]?.progressAt(now) ?? 0;

  double progressFractionAt(int deskId, Duration now) =>
      _countdowns[deskId]?.progressFractionAt(now) ?? 0;

  bool isDeskActiveAt(int deskId, Duration now) =>
      _countdowns[deskId]?.isActiveAt(now) == true;

  bool anyDeskActiveAt(Duration now) =>
      _countdowns.values.any((clock) => clock.isActiveAt(now));

  bool hasBettingCountdown(int deskId) {
    final clock = _countdowns[deskId];
    return clock != null &&
        clock.status == 'betting' &&
        clock.synchronizedRemaining > 0;
  }

  bool anyDeskHasBettingCountdown() => _countdowns.values.any(
    (clock) => clock.status == 'betting' && clock.synchronizedRemaining > 0,
  );

  /// Applies HTTP to the active policy clock, then synchronizes that desk.
  ///
  /// Active policy remaining is the last accepted snapshot. Displayed
  /// remaining still comes from [DeskCountdown.remainingAt].
  DeskCountdown applyActiveHttp({
    required int deskId,
    required String status,
    required int remainingSeconds,
    required Duration now,
    required int configuredDuration,
    required int? sessionId,
    required int? roundId,
  }) {
    final previous = _countdowns[deskId];
    _activePolicy = _activePolicy.applyHttp(
      status: status,
      remainingSeconds: remainingSeconds,
    );
    return synchronizeDesk(
      deskId: deskId,
      status: _activePolicy.status ?? status,
      remainingSeconds: _activePolicy.remainingSeconds,
      now: now,
      configuredDuration: configuredDuration,
      sessionId: sessionId,
      roundId: roundId,
      bettingStarted:
          previous?.status != null &&
          previous?.status != 'betting' &&
          status == 'betting',
    );
  }

  /// Accepts or rejects an active-desk timer using [DeskBettingClock.applyTimer].
  ///
  /// Returns the accepted policy, or null when the timer must not change it.
  DeskBettingClock? applyActiveTimer({
    required int deskId,
    required int remainingSeconds,
    required bool allowIncrease,
    required Duration now,
    required int configuredDuration,
    required int? sessionId,
    required int? roundId,
  }) {
    final next = _activePolicy.applyTimer(
      remainingSeconds,
      allowIncrease: allowIncrease,
    );
    if (next == null) return null;
    _activePolicy = next;
    synchronizeDesk(
      deskId: deskId,
      status: next.status ?? 'betting',
      remainingSeconds: next.remainingSeconds,
      now: now,
      configuredDuration: configuredDuration,
      sessionId: sessionId,
      roundId: roundId,
    );
    return next;
  }

  DeskBettingClock applyActiveStatus({
    required int deskId,
    required String status,
    required bool bettingStarted,
    required Duration now,
    required int configuredDuration,
    required int? sessionId,
    required int? roundId,
  }) {
    final next = _activePolicy.applyStatus(status);
    _activePolicy = next;
    synchronizeDesk(
      deskId: deskId,
      status: next.status ?? status,
      remainingSeconds: next.remainingSeconds,
      now: now,
      configuredDuration: configuredDuration,
      sessionId: sessionId,
      roundId: roundId,
      bettingStarted: bettingStarted,
    );
    return next;
  }

  /// Synchronizes one desk countdown without changing the active policy clock.
  DeskCountdown synchronizeDesk({
    required int deskId,
    required String? status,
    required int remainingSeconds,
    required Duration now,
    required int configuredDuration,
    required int? sessionId,
    required int? roundId,
    bool bettingStarted = false,
  }) {
    final next = DeskCountdown.synchronize(
      previous: _countdowns[deskId],
      deskId: deskId,
      status: status,
      remainingSeconds: remainingSeconds,
      synchronizedAt: now,
      configuredDuration: configuredDuration,
      sessionId: sessionId,
      roundId: roundId,
      bettingStarted: bettingStarted,
    );
    _countdowns[deskId] = next;
    _revisions[deskId] = revision(deskId) + 1;
    return next;
  }
}
