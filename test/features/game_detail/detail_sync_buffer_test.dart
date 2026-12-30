import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/detail_sync_buffer.dart';
import 'package:newsworld/features/lobby/models/lobby_round_result.dart';
import 'package:newsworld/features/lobby/realtime/live_table_events.dart';
import 'package:newsworld/features/lobby/realtime/lobby_socket_service.dart';

void main() {
  const baccaratDeal = {
    'cards': {
      'player': {'p1': 'S1', 'p2': 'H10'},
      'banker': {'b1': 'D3'},
    },
  };

  test('one dealCard during synchronization stays on the same round', () {
    final buffer = DetailSyncBuffer()..gating = true;
    buffer.addCards(DeskCardSnapshot.fromDeal(4, baccaratDeal));
    final hands = _replayedCards(buffer, keepCards: true);
    expect(hands.single.slots['p1'], 'S1');
    expect(hands.single.slots['b1'], 'D3');
    expect(_replayedCards(buffer, keepCards: true), isEmpty);
  });

  test('an old-round card is not shown when HTTP has a new round', () {
    expect(
      cardsBelongToDisplayedRound(
        hasDisplayedRound: true,
        displayedSessionId: 1,
        displayedRoundId: 2,
        httpSessionId: 1,
        httpRoundId: 8,
      ),
      isFalse,
    );
    expect(keepDisplayedCards(httpCommitted: true, sameRound: false), isFalse);
    final buffer = DetailSyncBuffer()..gating = true;
    buffer.addCards(DeskCardSnapshot.fromDeal(4, baccaratDeal));
    expect(_replayedCards(buffer, keepCards: false), isEmpty);
  });

  test('card events keep their order and a delete clears one slot', () {
    final buffer = DetailSyncBuffer()..gating = true;
    final dealt = DeskCardSnapshot.fromDeal(4, baccaratDeal);
    buffer
      ..addCards(dealt)
      ..addCards(dealt.deleteLast('p2'));
    final hands = _replayedCards(buffer, keepCards: true);
    expect(hands, hasLength(2));
    expect(hands.last.slots['p1'], 'S1');
    expect(hands.last.slots['p2'], isNull);
  });

  test('LONGHU uses the same card buffer', () {
    final buffer = DetailSyncBuffer()..gating = true;
    buffer.addCards(
      DeskCardSnapshot.fromDeal(6, {'dragon': 'S1', 'tiger': null}),
    );
    final hands = _replayedCards(buffer, keepCards: true);
    expect(hands.single.kind, DeskCardKind.longhu);
    expect(hands.single.slots['dragon'], 'S1');
    expect(hands.single.slots['tiger'], isNull);
  });

  test('a duplicate result is ignored and a changed result replaces it', () {
    const existing = LobbyRoundResult(deskId: 4, roundId: 1, key: 'banker');
    const base = [existing];
    final same = reconcileResults(
      base: base,
      incoming: const [
        LobbyRoundResult(deskId: 4, roundId: 1, key: 'banker'),
        LobbyRoundResult(deskId: 4, roundId: 1, key: 'banker'),
      ],
    );
    expect(identical(same, base), isTrue);
    expect(same.single.key, 'banker');

    final replaced = reconcileResults(
      base: same,
      incoming: const [LobbyRoundResult(deskId: 4, roundId: 1, key: 'player')],
    );
    expect(replaced.single.key, 'player');

    final added = reconcileResults(
      base: replaced,
      incoming: const [LobbyRoundResult(deskId: 4, roundId: 9, key: 'banker')],
    );
    expect(added.map((result) => result.roundId), [1, 9]);
  });

  test('settlement identity deduplicates results per desk and round', () {
    const first = LobbyRoundResult(deskId: 4, roundId: 8, key: 'banker');
    const duplicate = LobbyRoundResult(deskId: 4, roundId: 8, key: 'banker');
    const corrected = LobbyRoundResult(deskId: 4, roundId: 8, key: 'player');
    const nextRound = LobbyRoundResult(deskId: 4, roundId: 9, key: 'banker');
    const otherDesk = LobbyRoundResult(deskId: 6, roundId: 8, key: 'banker');

    expect(
      settlementAnimationIdentity(duplicate),
      settlementAnimationIdentity(first),
    );
    expect(
      settlementAnimationIdentity(corrected),
      settlementAnimationIdentity(first),
    );
    expect(
      settlementAnimationIdentity(nextRound),
      isNot(settlementAnimationIdentity(first)),
    );
    expect(
      settlementAnimationIdentity(otherDesk),
      isNot(settlementAnimationIdentity(first)),
    );
  });

  test('settlement uses remembered stakes after the open round advances', () {
    final amounts = settlementAmountsForRound(
      resultRoundId: 8,
      openRoundId: 9,
      confirmedByKey: const {},
      pendingById: const {},
      pendingRoundId: null,
      resultKeyById: const {1: 'player', 2: 'banker'},
      rememberedById: const {1: 50, 2: 100},
    );

    expect(amounts, const {'player': 50, 'banker': 100});
  });

  test('settlement keeps visible confirmed chips when the open round advanced', () {
    final amounts = settlementAmountsForRound(
      resultRoundId: 8,
      openRoundId: 9,
      confirmedByKey: const {'player': 50, 'banker': 100},
      pendingById: const {},
      pendingRoundId: null,
      resultKeyById: const {1: 'player', 2: 'banker'},
      rememberedById: const {1: 10},
    );

    expect(amounts, const {'player': 50, 'banker': 100});
  });

  test('settlement only adds pending stakes for their own round', () {
    final currentRound = settlementAmountsForRound(
      resultRoundId: 8,
      openRoundId: 8,
      confirmedByKey: const {'player': 50},
      pendingById: const {2: 25},
      pendingRoundId: 7,
      resultKeyById: const {2: 'banker'},
    );
    final matchingPending = settlementAmountsForRound(
      resultRoundId: 8,
      openRoundId: 8,
      confirmedByKey: const {'player': 50},
      pendingById: const {2: 25},
      pendingRoundId: 8,
      resultKeyById: const {2: 'banker'},
    );

    expect(currentRound, const {'player': 50});
    expect(matchingPending, const {'player': 50, 'banker': 25});
  });

  test('only a balance that arrives after the profile response is applied', () {
    final buffer = DetailSyncBuffer()..gating = true;
    const generation = 2;
    buffer.addBalance(const MemberBalanceChange(userId: 15, balance: 111));
    buffer.markProfileReady(generation);
    buffer.addBalance(const MemberBalanceChange(userId: 15, balance: 222));
    final applied = <num>[];
    buffer.drain((event) {
      if (event.profilesReady.contains(generation)) {
        applied.add(event.balance!.balance);
      }
    });
    expect(applied, [222]);
  });

  test('a failed synchronization keeps the previous hand', () {
    expect(keepDisplayedCards(httpCommitted: false, sameRound: false), isTrue);
    final previous = DeskCardSnapshot.fromDeal(4, baccaratDeal);
    final buffer = DetailSyncBuffer()..gating = true;
    buffer.addCards(previous.deleteLast('p1'));
    var hand = previous;
    const keepCards = true;
    buffer.drain((event) {
      if (keepCards && event.cards != null) hand = event.cards!;
    });
    expect(hand.slots['p2'], 'H10');
    expect(hand.slots['p1'], isNull);
  });

  test('events that arrive during replay are drained and not repeated', () {
    final buffer = DetailSyncBuffer()..gating = true;
    buffer.addStatus(4, 'betting');
    final seen = <String>[];
    buffer.drain((event) {
      seen.add(event.status ?? '${event.seconds}');
      if (event.kind == SyncEventKind.status) buffer.addTimer(4, 25);
    });
    expect(seen, ['betting', '25']);
    expect(buffer.hasUnconsumed, isFalse);
    final again = <int>[];
    buffer.drain((event) => again.add(event.id));
    expect(again, isEmpty);
  });

  test('buffered timer and status events keep their source desk id', () {
    final buffer = DetailSyncBuffer()..gating = true;
    buffer.addTimer(4, 17);
    buffer.addStatus(4, 'dealing');
    buffer.addTimer(5, 10);
    final identities = <String>[];
    buffer.drain((event) {
      identities.add(
        '${event.kind.name}:${event.deskId}:${event.seconds ?? event.status}',
      );
    });
    expect(identities, ['timer:4:17', 'status:4:dealing', 'timer:5:10']);
  });

  test('buffered pool and shoe events keep their source desk id', () {
    final buffer = DetailSyncBuffer()..gating = true;
    buffer.addPool(
      const LobbyDeskPoolTotalsUpdate(
        deskId: 4,
        roundId: 2,
        poolType: 'baccarat',
        totals: {'banker': 777},
        displayTotals: {'banker': 777},
      ),
    );
    buffer.addShoeFinished(4);
    buffer.addPool(
      const LobbyDeskPoolTotalsUpdate(
        deskId: 5,
        roundId: 2,
        poolType: 'baccarat',
        totals: {'banker': 333},
        displayTotals: {'banker': 333},
      ),
    );
    final identities = <String>[];
    buffer.drain((event) {
      identities.add('${event.kind.name}:${event.deskId}');
    });
    expect(identities, ['pool:4', 'shoe:4', 'pool:5']);
  });

  test('a newer load consumes an older generation once', () {
    final gate = DetailSyncGate();
    final buffer = DetailSyncBuffer()..gating = true;
    final older = gate.begin();
    buffer.addCards(DeskCardSnapshot.fromDeal(4, baccaratDeal));
    buffer.addResult(
      const LobbyRoundResult(deskId: 4, roundId: 9, key: 'banker'),
    );
    final newer = gate.begin();
    expect(gate.isCurrent(older), isFalse);

    final stale = <int>[];
    if (gate.isCurrent(older)) {
      buffer.drain((event) => stale.add(event.id));
    }
    expect(stale, isEmpty);

    final cards = <DeskCardSnapshot>[];
    final results = <int>[];
    if (gate.isCurrent(newer)) {
      buffer.drain((event) {
        final keep = keepDisplayedCards(httpCommitted: true, sameRound: false);
        if (event.kind == SyncEventKind.cards && keep && event.cards != null) {
          cards.add(event.cards!);
        }
        if (event.kind == SyncEventKind.result) {
          results.add(event.result!.roundId);
        }
      });
    }
    expect(cards, isEmpty);
    expect(results, [9]);
    final repeated = <int>[];
    buffer.drain((event) => repeated.add(event.id));
    expect(repeated, isEmpty);
    expect(gate.isCurrent(newer), isTrue);
  });
}

List<DeskCardSnapshot> _replayedCards(
  DetailSyncBuffer buffer, {
  required bool keepCards,
}) {
  final hands = <DeskCardSnapshot>[];
  buffer.drain((event) {
    if (keepCards && event.cards != null) hands.add(event.cards!);
  });
  return hands;
}
