import 'dart:async';
import 'dart:math' as math;

/// One countdown for a desk.
///
/// Socket ticks and HTTP resynchronization update the clock while a round is
/// betting. The UI derives elapsed time monotonically between corrections.
class DeskBettingClock {
  const DeskBettingClock({
    this.status,
    this.remainingSeconds = 0,
    this.acceptNextTimer = false,
  });

  final String? status;
  final int remainingSeconds;

  /// The next timer after a `betting` status is the new round's countdown.
  final bool acceptNextTimer;

  bool get isBetting => status == 'betting';

  /// [status] `betting` arms the following timer as a round reset.
  /// Any other status clears the countdown.
  DeskBettingClock applyStatus(String status) {
    final betting = status == 'betting';
    return DeskBettingClock(
      status: status,
      remainingSeconds: betting ? remainingSeconds : 0,
      acceptNextTimer: betting,
    );
  }

  /// Returns null when [seconds] must not change the clock.
  ///
  /// Timers are ignored unless the status is `betting`. After the round
  /// reset, a higher buffered value is stale. Live socket corrections may
  /// explicitly allow an increase.
  DeskBettingClock? applyTimer(int seconds, {bool allowIncrease = false}) {
    if (!isBetting) return null;
    final nextSeconds = seconds.clamp(0, 3600);
    if (acceptNextTimer || allowIncrease || nextSeconds <= remainingSeconds) {
      return DeskBettingClock(
        status: status,
        remainingSeconds: nextSeconds,
        acceptNextTimer: false,
      );
    }
    return null;
  }

  /// HTTP is the clock after load and reconnect.
  ///
  /// A betting response allows one later upward tick. That covers the
  /// server subtracting elapsed time from the stored countdown. The
  /// following tick is protected by [applyTimer] again.
  DeskBettingClock applyHttp({
    required String status,
    required int remainingSeconds,
  }) {
    final betting = status == 'betting';
    return DeskBettingClock(
      status: status,
      remainingSeconds: betting ? remainingSeconds.clamp(0, 3600) : 0,
      acceptNextTimer: betting,
    );
  }
}

class DeskCountdown {
  const DeskCountdown({
    required this.deskId,
    required this.status,
    required this.initialBettingDuration,
    required this.synchronizedRemaining,
    required this.synchronizedAt,
    this.awaitingRoundTimer = false,
    this.sessionId,
    this.roundId,
  });

  final int deskId;
  final String? status;
  final int initialBettingDuration;
  final int synchronizedRemaining;
  final Duration synchronizedAt;
  final bool awaitingRoundTimer;
  final int? sessionId;
  final int? roundId;

  int remainingAt(Duration now) {
    if (status != 'betting') return 0;
    final elapsed = now - synchronizedAt;
    final elapsedSeconds = elapsed.isNegative ? 0 : elapsed.inSeconds;
    return math.max(0, synchronizedRemaining - elapsedSeconds);
  }

  double progressAt(Duration now) => countdownProgress(
    remainingSeconds: remainingAt(now),
    bettingDuration: initialBettingDuration,
  );

  /// Fractional remaining seconds from elapsed monotonic time.
  ///
  /// [remainingAt] stays integer-based. This reader is for continuous visuals.
  double remainingFractionAt(Duration now) {
    if (status != 'betting') return 0;
    final elapsed = now - synchronizedAt;
    final elapsedMs = elapsed.isNegative ? 0 : elapsed.inMilliseconds;
    final remainingMs = synchronizedRemaining * 1000 - elapsedMs;
    return math.max(0, remainingMs) / 1000.0;
  }

  double progressFractionAt(Duration now) {
    if (initialBettingDuration <= 0) return 0;
    return (remainingFractionAt(now) / initialBettingDuration)
        .clamp(0.0, 1.0)
        .toDouble();
  }

  bool isActiveAt(Duration now) => status == 'betting' && remainingAt(now) > 0;

  factory DeskCountdown.synchronize({
    required DeskCountdown? previous,
    required int deskId,
    required String? status,
    required int remainingSeconds,
    required Duration synchronizedAt,
    required int configuredDuration,
    required int? sessionId,
    required int? roundId,
    bool bettingStarted = false,
  }) {
    final betting = status == 'betting';
    final remaining = betting ? remainingSeconds.clamp(0, 3600).toInt() : 0;
    if (!betting) {
      return DeskCountdown(
        deskId: deskId,
        status: status,
        initialBettingDuration: 0,
        synchronizedRemaining: 0,
        synchronizedAt: synchronizedAt,
        sessionId: sessionId,
        roundId: roundId,
      );
    }

    final previousClock = previous;
    final roundChanged =
        previousClock != null &&
        previousClock.deskId == deskId &&
        ((previousClock.sessionId != null &&
                sessionId != null &&
                previousClock.sessionId != sessionId) ||
            (previousClock.roundId != null &&
                roundId != null &&
                previousClock.roundId != roundId));
    final newRound = roundChanged || bettingStarted;
    final sameRound =
        previousClock != null &&
        previousClock.deskId == deskId &&
        previousClock.status == 'betting' &&
        !newRound;
    final duration = sameRound && previousClock.initialBettingDuration > 0
        ? previousClock.initialBettingDuration
        : configuredDuration > 0
        ? configuredDuration
        : remaining;
    final synchronizedRemaining = sameRound && !previousClock.awaitingRoundTimer
        ? math.min(previousClock.remainingAt(synchronizedAt), remaining)
        : remaining;
    final awaitingRoundTimer = newRound
        ? remaining == 0
        : sameRound && previousClock.awaitingRoundTimer && remaining == 0;
    return DeskCountdown(
      deskId: deskId,
      status: status,
      initialBettingDuration: duration,
      synchronizedRemaining: synchronizedRemaining,
      synchronizedAt: synchronizedAt,
      awaitingRoundTimer: awaitingRoundTimer,
      sessionId: sessionId,
      roundId: roundId,
    );
  }
}

double countdownProgress({
  required int remainingSeconds,
  required int bettingDuration,
}) {
  if (remainingSeconds <= 0 || bettingDuration <= 0) return 0;
  return (remainingSeconds / bettingDuration).clamp(0.0, 1.0).toDouble();
}

class DeskCountdownTicker {
  DeskCountdownTicker({required this.onTick});

  final void Function() onTick;
  Timer? _timer;

  bool get isRunning => _timer?.isActive ?? false;

  void start() {
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => onTick());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() => stop();
}

/// One buffered status or timer, in arrival order.
class BufferedClockSignal {
  const BufferedClockSignal.status(this.status) : seconds = null;

  const BufferedClockSignal.timer(this.seconds) : status = null;

  final String? status;
  final int? seconds;
}

/// HTTP `dealing` or `finished` must not be reopened by a buffered `betting`.
bool blocksBufferedBettingRestart(String? status) =>
    status == 'dealing' || status == 'finished';

/// Replays buffered signals onto the HTTP clock.
///
/// A `betting` signal is not applied when [httpClock] is already `dealing`
/// or `finished`. That keeps a stale betting event from reopening the round.
DeskBettingClock replayBufferedClock({
  required DeskBettingClock httpClock,
  required List<BufferedClockSignal> signals,
}) {
  final blockBettingRestart = blocksBufferedBettingRestart(httpClock.status);
  var clock = httpClock;
  for (final signal in signals) {
    final status = signal.status;
    if (status != null) {
      if (status == 'betting' && blockBettingRestart) continue;
      clock = clock.applyStatus(status);
      continue;
    }
    final seconds = signal.seconds;
    if (seconds == null) continue;
    final next = clock.applyTimer(seconds);
    if (next != null) clock = next;
  }
  return clock;
}
