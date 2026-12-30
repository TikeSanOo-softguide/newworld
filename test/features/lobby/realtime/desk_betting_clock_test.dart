import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/lobby/realtime/desk_betting_clock.dart';

void main() {
  test('timer is ignored unless the status is betting', () {
    const idle = DeskBettingClock();
    expect(idle.applyTimer(10), isNull);

    final dealing = idle.applyStatus('dealing');
    expect(dealing.applyTimer(10), isNull);
    expect(dealing.remainingSeconds, 0);

    final betting = idle.applyStatus('betting');
    expect(betting.applyTimer(10)?.remainingSeconds, 10);
  });

  test('a socket tick replaces the second and does not step twice', () {
    final clock = const DeskBettingClock()
        .applyStatus('betting')
        .applyTimer(10)!;
    final next = clock.applyTimer(9)!;
    expect(next.remainingSeconds, 9);
    expect(clock.remainingSeconds, 10);
  });

  test('a higher tick in the same betting round is stale', () {
    final clock = const DeskBettingClock()
        .applyStatus('betting')
        .applyTimer(19)!;
    expect(clock.applyTimer(30), isNull);
    expect(clock.remainingSeconds, 19);
  });

  test('a new betting status resets the countdown', () {
    final counted = const DeskBettingClock()
        .applyStatus('betting')
        .applyTimer(4)!
        .applyStatus('dealing');
    expect(counted.applyTimer(25), isNull);

    final restarted = counted.applyStatus('betting');
    expect(restarted.applyTimer(25)?.remainingSeconds, 25);
  });

  test('betting then 25 then 24 counts down', () {
    final clock = const DeskBettingClock()
        .applyStatus('betting')
        .applyTimer(25)!;
    expect(clock.applyTimer(24)?.remainingSeconds, 24);
  });

  test('HTTP betting accepts one higher tick and then rejects a later one', () {
    final http = const DeskBettingClock().applyHttp(
      status: 'betting',
      remainingSeconds: 18,
    );
    final once = http.applyTimer(19);
    expect(once?.remainingSeconds, 19);
    expect(once?.applyTimer(30), isNull);
    expect(once?.applyTimer(17)?.remainingSeconds, 17);

    final closed = http.applyHttp(status: 'active', remainingSeconds: 12);
    expect(closed.remainingSeconds, 0);
    expect(closed.applyTimer(12), isNull);
  });

  test('dealing ignores a timer until a new betting status', () {
    final dealing = const DeskBettingClock().applyStatus('dealing');
    expect(dealing.applyTimer(25), isNull);
    expect(dealing.remainingSeconds, 0);
  });

  test('buffered betting and 25 reconcile an old HTTP betting clock', () {
    final http = const DeskBettingClock().applyHttp(
      status: 'betting',
      remainingSeconds: 2,
    );
    final clock = replayBufferedClock(
      httpClock: http,
      signals: const [
        BufferedClockSignal.status('betting'),
        BufferedClockSignal.timer(25),
      ],
    );
    expect(clock.isBetting, isTrue);
    expect(clock.remainingSeconds, 25);
  });

  test('HTTP dealing is not reopened by a stale buffered betting event', () {
    final http = const DeskBettingClock().applyHttp(
      status: 'dealing',
      remainingSeconds: 20,
    );
    final clock = replayBufferedClock(
      httpClock: http,
      signals: const [
        BufferedClockSignal.status('betting'),
        BufferedClockSignal.timer(25),
      ],
    );
    expect(clock.status, 'dealing');
    expect(clock.remainingSeconds, 0);
    expect(clock.applyTimer(4), isNull);
  });

  test('timer zero then dealing clears the clock and ignores a later tick', () {
    final clock = const DeskBettingClock()
        .applyStatus('betting')
        .applyTimer(5)!
        .applyTimer(0)!
        .applyStatus('dealing');
    expect(clock.remainingSeconds, 0);
    expect(clock.isBetting, isFalse);
    expect(clock.applyTimer(4), isNull);
  });

  test('monotonic countdown decreases from the original betting duration', () {
    final countdown = DeskCountdown.synchronize(
      previous: null,
      deskId: 7,
      status: 'betting',
      remainingSeconds: 8,
      synchronizedAt: const Duration(seconds: 10),
      configuredDuration: 20,
      sessionId: 2,
      roundId: 12,
    );

    expect(countdown.initialBettingDuration, 20);
    expect(countdown.remainingAt(const Duration(seconds: 10)), 8);
    expect(countdown.remainingAt(const Duration(seconds: 11)), 7);
    expect(countdown.progressAt(const Duration(seconds: 10)), 0.4);
    expect(countdown.progressAt(const Duration(seconds: 11)), 0.35);
    expect(countdown.remainingAt(const Duration(seconds: 18)), 0);
    expect(countdown.isActiveAt(const Duration(seconds: 18)), isFalse);
  });

  test('same-round timer increases cannot increase progress', () {
    final first = DeskCountdown.synchronize(
      previous: null,
      deskId: 7,
      status: 'betting',
      remainingSeconds: 12,
      synchronizedAt: const Duration(seconds: 3),
      configuredDuration: 20,
      sessionId: 2,
      roundId: 12,
    );
    final corrected = DeskCountdown.synchronize(
      previous: first,
      deskId: 7,
      status: 'betting',
      remainingSeconds: 16,
      synchronizedAt: const Duration(seconds: 6),
      configuredDuration: 30,
      sessionId: 2,
      roundId: 12,
    );

    expect(corrected.initialBettingDuration, 20);
    expect(corrected.remainingAt(const Duration(seconds: 6)), 9);
    expect(corrected.progressAt(const Duration(seconds: 6)), 0.45);
    expect(corrected.remainingAt(const Duration(seconds: 7)), 8);
    final increased = DeskCountdown.synchronize(
      previous: corrected,
      deskId: 7,
      status: 'betting',
      remainingSeconds: 25,
      synchronizedAt: const Duration(seconds: 8),
      configuredDuration: 30,
      sessionId: 2,
      roundId: 12,
    );
    expect(increased.initialBettingDuration, 20);
    expect(increased.remainingAt(const Duration(seconds: 8)), 7);
    expect(increased.progressAt(const Duration(seconds: 8)), 0.35);

    final decreased = DeskCountdown.synchronize(
      previous: increased,
      deskId: 7,
      status: 'betting',
      remainingSeconds: 5,
      synchronizedAt: const Duration(seconds: 9),
      configuredDuration: 30,
      sessionId: 2,
      roundId: 12,
    );
    expect(decreased.progressAt(const Duration(seconds: 9)), 0.25);

    final zero = DeskCountdown.synchronize(
      previous: decreased,
      deskId: 7,
      status: 'betting',
      remainingSeconds: 0,
      synchronizedAt: const Duration(seconds: 10),
      configuredDuration: 30,
      sessionId: 2,
      roundId: 12,
    );
    final staleIncrease = DeskCountdown.synchronize(
      previous: zero,
      deskId: 7,
      status: 'betting',
      remainingSeconds: 25,
      synchronizedAt: const Duration(seconds: 11),
      configuredDuration: 30,
      sessionId: 2,
      roundId: 12,
    );
    expect(staleIncrease.progressAt(const Duration(seconds: 11)), 0);

    final nextRound = DeskCountdown.synchronize(
      previous: staleIncrease,
      deskId: 7,
      status: 'betting',
      remainingSeconds: 25,
      synchronizedAt: const Duration(seconds: 12),
      configuredDuration: 30,
      sessionId: 2,
      roundId: 13,
    );
    expect(nextRound.initialBettingDuration, 30);
    expect(nextRound.progressAt(const Duration(seconds: 12)), 25 / 30);
    expect(
      const DeskBettingClock(
        status: 'betting',
        remainingSeconds: 12,
      ).applyTimer(16, allowIncrease: true)?.remainingSeconds,
      16,
    );
  });

  test('a betting transition waits for its first timer before resetting', () {
    final previous = DeskCountdown.synchronize(
      previous: null,
      deskId: 7,
      status: 'dealing',
      remainingSeconds: 0,
      synchronizedAt: Duration.zero,
      configuredDuration: 30,
      sessionId: 2,
      roundId: 12,
    );
    final waiting = DeskCountdown.synchronize(
      previous: previous,
      deskId: 7,
      status: 'betting',
      remainingSeconds: 0,
      synchronizedAt: const Duration(seconds: 1),
      configuredDuration: 30,
      sessionId: 2,
      roundId: 12,
      bettingStarted: true,
    );
    expect(waiting.awaitingRoundTimer, isTrue);
    final started = DeskCountdown.synchronize(
      previous: waiting,
      deskId: 7,
      status: 'betting',
      remainingSeconds: 25,
      synchronizedAt: const Duration(seconds: 2),
      configuredDuration: 30,
      sessionId: 2,
      roundId: 12,
    );
    expect(started.awaitingRoundTimer, isFalse);
    expect(started.progressAt(const Duration(seconds: 2)), 25 / 30);
  });

  test(
    'mid-round load, new round, and desk switch keep independent clocks',
    () {
      final deskOne = DeskCountdown.synchronize(
        previous: null,
        deskId: 7,
        status: 'betting',
        remainingSeconds: 8,
        synchronizedAt: Duration.zero,
        configuredDuration: 20,
        sessionId: 2,
        roundId: 12,
      );
      final deskTwo = DeskCountdown.synchronize(
        previous: null,
        deskId: 8,
        status: 'betting',
        remainingSeconds: 25,
        synchronizedAt: const Duration(seconds: 1),
        configuredDuration: 30,
        sessionId: 2,
        roundId: 31,
      );
      final nextRound = DeskCountdown.synchronize(
        previous: deskOne,
        deskId: 7,
        status: 'betting',
        remainingSeconds: 25,
        synchronizedAt: const Duration(seconds: 2),
        configuredDuration: 30,
        sessionId: 2,
        roundId: 13,
      );

      expect(deskOne.progressAt(Duration.zero), 0.4);
      expect(deskTwo.remainingAt(const Duration(seconds: 2)), 24);
      expect(nextRound.initialBettingDuration, 30);
      expect(nextRound.progressAt(const Duration(seconds: 2)), 25 / 30);
    },
  );

  testWidgets('countdown ticker stops and does not tick after disposal', (
    tester,
  ) async {
    var ticks = 0;
    final ticker = DeskCountdownTicker(onTick: () => ticks++);
    ticker.start();
    ticker.start();
    await tester.pump(const Duration(seconds: 1));
    expect(ticks, 1);
    expect(ticker.isRunning, isTrue);

    ticker.dispose();
    await tester.pump(const Duration(seconds: 2));
    expect(ticks, 1);
    expect(ticker.isRunning, isFalse);
  });
}
