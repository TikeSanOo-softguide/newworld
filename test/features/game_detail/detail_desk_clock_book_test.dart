import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/detail_desk_clock_book.dart';
import 'package:newsworld/features/lobby/realtime/desk_betting_clock.dart';

void main() {
  const deskA1 = 4;
  const deskA2 = 5;
  const deskA3 = 7;

  DetailDeskClockBook bookWithThreeDesks() {
    final book = DetailDeskClockBook();
    book.applyActiveHttp(
      deskId: deskA1,
      status: 'betting',
      remainingSeconds: 15,
      now: Duration.zero,
      configuredDuration: 20,
      sessionId: 90,
      roundId: 2,
    );
    book.synchronizeDesk(
      deskId: deskA2,
      status: 'betting',
      remainingSeconds: 10,
      now: Duration.zero,
      configuredDuration: 20,
      sessionId: 91,
      roundId: 8,
    );
    book.synchronizeDesk(
      deskId: deskA3,
      status: 'betting',
      remainingSeconds: 6,
      now: Duration.zero,
      configuredDuration: 20,
      sessionId: 93,
      roundId: 4,
    );
    return book;
  }

  test('active HTTP applies DeskBettingClock policy', () {
    final book = DetailDeskClockBook();
    book.applyActiveHttp(
      deskId: deskA1,
      status: 'betting',
      remainingSeconds: 15,
      now: Duration.zero,
      configuredDuration: 20,
      sessionId: 90,
      roundId: 2,
    );

    expect(book.activePolicy.status, 'betting');
    expect(book.activePolicy.remainingSeconds, 15);
    expect(book.activePolicy.acceptNextTimer, isTrue);
    expect(book.countdown(deskA1)?.remainingAt(Duration.zero), 15);
    expect(book.remainingAt(deskA1, Duration.zero), 15);
  });

  test('accepted active timer updates the policy', () {
    final book = bookWithThreeDesks();
    final accepted = book.applyActiveTimer(
      deskId: deskA1,
      remainingSeconds: 14,
      allowIncrease: true,
      now: const Duration(seconds: 1),
      configuredDuration: 20,
      sessionId: 90,
      roundId: 2,
    );

    expect(accepted?.remainingSeconds, 14);
    expect(book.activePolicy.remainingSeconds, 14);
    expect(book.activePolicy.acceptNextTimer, isFalse);
    expect(book.countdown(deskA1)?.synchronizedRemaining, 14);
  });

  test('rejected active timer does not mutate the policy', () {
    final book = bookWithThreeDesks();
    book.applyActiveTimer(
      deskId: deskA1,
      remainingSeconds: 14,
      allowIncrease: true,
      now: const Duration(seconds: 1),
      configuredDuration: 20,
      sessionId: 90,
      roundId: 2,
    );
    final before = book.activePolicy;
    final rejected = book.applyActiveTimer(
      deskId: deskA1,
      remainingSeconds: 20,
      allowIncrease: false,
      now: const Duration(seconds: 2),
      configuredDuration: 20,
      sessionId: 90,
      roundId: 2,
    );

    expect(rejected, isNull);
    expect(book.activePolicy.remainingSeconds, before.remainingSeconds);
    expect(book.activePolicy.acceptNextTimer, before.acceptNextTimer);
    expect(book.countdown(deskA1)?.synchronizedRemaining, 14);
  });

  test('other-desk timer does not mutate active policy', () {
    final book = bookWithThreeDesks();
    final policyBefore = book.activePolicy;
    book.synchronizeDesk(
      deskId: deskA2,
      status: 'betting',
      remainingSeconds: 6,
      now: Duration.zero,
      configuredDuration: 20,
      sessionId: 91,
      roundId: 8,
    );

    expect(book.activePolicy.status, policyBefore.status);
    expect(book.activePolicy.remainingSeconds, policyBefore.remainingSeconds);
    expect(book.activePolicy.acceptNextTimer, policyBefore.acceptNextTimer);
    expect(book.countdown(deskA2)?.remainingAt(Duration.zero), 6);
    expect(book.countdown(deskA1)?.remainingAt(Duration.zero), 15);
  });

  test('other-desk status does not mutate active policy', () {
    final book = bookWithThreeDesks();
    book.synchronizeDesk(
      deskId: deskA2,
      status: 'dealing',
      remainingSeconds: 0,
      now: Duration.zero,
      configuredDuration: 20,
      sessionId: 91,
      roundId: 8,
    );

    expect(book.activePolicy.status, 'betting');
    expect(book.activePolicy.remainingSeconds, 15);
    expect(book.countdown(deskA2)?.status, 'dealing');
    expect(book.countdown(deskA2)?.remainingAt(Duration.zero), 0);
    expect(book.countdown(deskA3)?.remainingAt(Duration.zero), 6);
  });

  test('three desks retain independent countdowns', () {
    final book = bookWithThreeDesks();
    const later = Duration(seconds: 2);

    expect(book.remainingAt(deskA1, later), 13);
    expect(book.remainingAt(deskA2, later), 8);
    expect(book.remainingAt(deskA3, later), 4);

    book.synchronizeDesk(
      deskId: deskA2,
      status: 'betting',
      remainingSeconds: 6,
      now: later,
      configuredDuration: 20,
      sessionId: 91,
      roundId: 8,
    );

    expect(book.remainingAt(deskA1, later), 13);
    expect(book.remainingAt(deskA2, later), 6);
    expect(book.remainingAt(deskA3, later), 4);
    expect(book.activePolicy.remainingSeconds, 15);
  });

  test('same-round minimum remains unchanged', () {
    final book = DetailDeskClockBook();
    book.synchronizeDesk(
      deskId: deskA2,
      status: 'betting',
      remainingSeconds: 10,
      now: Duration.zero,
      configuredDuration: 20,
      sessionId: 91,
      roundId: 8,
    );
    book.synchronizeDesk(
      deskId: deskA2,
      status: 'betting',
      remainingSeconds: 8,
      now: Duration.zero,
      configuredDuration: 20,
      sessionId: 91,
      roundId: 8,
    );
    book.synchronizeDesk(
      deskId: deskA2,
      status: 'betting',
      remainingSeconds: 10,
      now: Duration.zero,
      configuredDuration: 20,
      sessionId: 91,
      roundId: 8,
    );

    expect(book.countdown(deskA2)?.remainingAt(Duration.zero), 8);
    expect(book.countdown(deskA2)?.initialBettingDuration, 20);
  });

  test('new round or session retains existing reset behavior', () {
    final book = DetailDeskClockBook();
    book.synchronizeDesk(
      deskId: deskA1,
      status: 'betting',
      remainingSeconds: 8,
      now: Duration.zero,
      configuredDuration: 20,
      sessionId: 90,
      roundId: 2,
    );
    book.synchronizeDesk(
      deskId: deskA1,
      status: 'betting',
      remainingSeconds: 25,
      now: const Duration(seconds: 2),
      configuredDuration: 30,
      sessionId: 90,
      roundId: 3,
    );

    expect(book.countdown(deskA1)?.initialBettingDuration, 30);
    expect(book.countdown(deskA1)?.remainingAt(const Duration(seconds: 2)), 25);

    book.synchronizeDesk(
      deskId: deskA1,
      status: 'betting',
      remainingSeconds: 18,
      now: const Duration(seconds: 3),
      configuredDuration: 20,
      sessionId: 94,
      roundId: 1,
    );
    expect(book.countdown(deskA1)?.remainingAt(const Duration(seconds: 3)), 18);
    expect(book.countdown(deskA1)?.sessionId, 94);
  });

  test('remaining and progress use caller-supplied monotonic time', () {
    final book = bookWithThreeDesks();
    expect(book.remainingAt(deskA1, Duration.zero), 15);
    expect(book.progressAt(deskA1, Duration.zero), 15 / 20);
    expect(book.remainingAt(deskA1, const Duration(seconds: 2)), 13);
    expect(book.progressAt(deskA1, const Duration(seconds: 2)), 13 / 20);
    expect(book.isDeskActiveAt(deskA1, const Duration(seconds: 2)), isTrue);
    expect(book.anyDeskActiveAt(const Duration(seconds: 20)), isFalse);
  });

  test('per-desk revisions invalidate stale panel HTTP responses', () {
    final book = bookWithThreeDesks();
    final captured = book.revision(deskA2);
    expect(book.revisionUnchanged(deskA2, captured), isTrue);

    book.synchronizeDesk(
      deskId: deskA2,
      status: 'betting',
      remainingSeconds: 6,
      now: Duration.zero,
      configuredDuration: 20,
      sessionId: 91,
      roundId: 8,
    );

    expect(book.revisionUnchanged(deskA2, captured), isFalse);
    expect(book.revision(deskA1), greaterThan(0));
    expect(book.countdown(deskA2)?.remainingAt(Duration.zero), 6);

    if (book.revisionUnchanged(deskA2, captured)) {
      book.synchronizeDesk(
        deskId: deskA2,
        status: 'betting',
        remainingSeconds: 10,
        now: Duration.zero,
        configuredDuration: 20,
        sessionId: 91,
        roundId: 8,
      );
    }
    expect(book.countdown(deskA2)?.remainingAt(Duration.zero), 6);
    expect(book.activePolicy.remainingSeconds, 15);
  });

  test('no mutable map is exposed', () {
    final book = bookWithThreeDesks();
    final snapshot = book.countdown(deskA2);
    expect(snapshot, isA<DeskCountdown>());
    book.synchronizeDesk(
      deskId: deskA2,
      status: 'betting',
      remainingSeconds: 4,
      now: Duration.zero,
      configuredDuration: 20,
      sessionId: 91,
      roundId: 8,
    );
    expect(snapshot?.remainingAt(Duration.zero), 10);
    expect(book.countdown(deskA2)?.remainingAt(Duration.zero), 4);
    expect(book.activePolicy, isA<DeskBettingClock>());
  });
}
