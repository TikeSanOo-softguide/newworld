import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/detail_status_notice.dart';
import 'package:newsworld/features/game_detail/round_badge.dart';
import 'package:newsworld/features/lobby/models/lobby_round_result.dart';

void main() {
  test('the first HTTP clock presents the current status once', () {
    final betting = DetailStatusPhrases();
    expect(betting.onHttp(status: 'betting', seconds: 18, roundId: 2), '开始押注');
    expect(betting.onHttp(status: 'betting', seconds: 16, roundId: 2), isNull);
    expect(betting.onStatus('betting', awaitingCountdown: true), isNull);

    final atTen = DetailStatusPhrases();
    expect(
      atTen.onHttp(status: 'betting', seconds: 10, roundId: 2),
      detailFinalTenSecondsPhrase,
    );

    final atZero = DetailStatusPhrases();
    expect(atZero.onHttp(status: 'betting', seconds: 0, roundId: 2), isNull);

    final dealing = DetailStatusPhrases();
    expect(dealing.onHttp(status: 'dealing', seconds: 0, roundId: 2), '停止下注');
    expect(dealing.onStatus('dealing', awaitingCountdown: false), isNull);
    expect(dealing.onHttp(status: 'dealing', seconds: 0, roundId: 2), isNull);

    final waiting = DetailStatusPhrases();
    expect(waiting.onHttp(status: 'active', seconds: 0, roundId: 2), '等待发牌');
    expect(waiting.onHttp(status: 'active', seconds: 0, roundId: 2), isNull);
    expect(waiting.onHttp(status: 'finished', seconds: 0, roundId: 2), '等待发牌');
    expect(waiting.onStatus('finished', awaitingCountdown: false), isNull);

    expect(detailStatusPhraseInk('开始押注'), detailStatusStartPhraseColor);
    expect(
      detailStatusPhraseInk(detailFinalTenSecondsPhrase),
      detailStatusPhraseColor,
    );
    expect(detailStatusPhraseInk('停止下注'), detailStatusPhraseColor);
    expect(detailStatusPhraseInk('等待发牌'), detailRepeatNoticeColor);
    expect(detailStatusPhraseInk('下注成功'), detailBetSuccessPhraseColor);
    expect(detailStatusPhraseInk('成功取消下注'), detailBetSuccessPhraseColor);
    expect(detailStatusPhraseInk('下注失败'), detailStatusPhraseColor);
    expect(
      detailStatusPhraseInk(alreadyBetRepeatNotice),
      detailRepeatNoticeColor,
    );
    expect(detailStatusPhraseInk(noPreviousBetNotice), detailRepeatNoticeColor);
    expect(detailRepeatNoticeHold, const Duration(seconds: 3));
  });

  test('the final-ten phrase is one-shot and resets for the next round', () {
    final phrases = DetailStatusPhrases();
    expect(phrases.onHttp(status: 'betting', seconds: 11, roundId: 2), '开始押注');
    expect(phrases.onTimer(status: 'betting', seconds: 11), isNull);
    expect(
      phrases.onTimer(status: 'betting', seconds: 10),
      detailFinalTenSecondsPhrase,
    );
    expect(phrases.onTimer(status: 'betting', seconds: 10), isNull);
    expect(phrases.onTimer(status: 'dealing', seconds: 10), isNull);

    phrases.onStatus('dealing', awaitingCountdown: false);
    phrases.onStatus('betting', awaitingCountdown: false);
    expect(
      phrases.onTimer(status: 'betting', seconds: 10),
      detailFinalTenSecondsPhrase,
    );
  });

  test('a skipped ten-second value does not show the phrase', () {
    final phrases = DetailStatusPhrases()
      ..onHttp(status: 'betting', seconds: 11, roundId: 2);
    expect(phrases.onTimer(status: 'betting', seconds: 9), isNull);
  });

  test('a live transition and a new betting round each speak once', () {
    final phrases = DetailStatusPhrases();
    expect(phrases.onHttp(status: 'active', seconds: 0, roundId: 4), '等待发牌');
    expect(phrases.onStatus('betting', awaitingCountdown: false), '开始押注');
    expect(phrases.onStatus('betting', awaitingCountdown: true), isNull);
    expect(phrases.onStatus('dealing', awaitingCountdown: false), '停止下注');
    expect(
      phrases.onStatus('SHUFFLING', awaitingCountdown: false),
      'SHUFFLING',
    );
    expect(phrases.onStatus('SHUFFLING', awaitingCountdown: false), isNull);

    expect(phrases.onStatus('betting', awaitingCountdown: false), '开始押注');
    expect(phrases.onHttp(status: 'betting', seconds: 8, roundId: 4), isNull);

    expect(phrases.onHttp(status: 'betting', seconds: 20, roundId: 5), '开始押注');
    expect(
      phrases.onHttp(status: 'betting', seconds: 10, roundId: 6),
      detailFinalTenSecondsPhrase,
    );
  });

  test('the trial stamp stays independent of the phrase', () {
    expect(detailRoadStamp(trial: true), '试玩中');
    expect(detailRoadStamp(trial: false), isNull);
  });

  test('the open-desk pill follows the outcome and this member net', () {
    final dragon = memberRoundBadge(
      resultKey: 'dragon',
      memberId: 15,
      netAmounts: const {15: 870, 99: 50},
      longhu: true,
    );
    expect(dragon?.outcome, '龙赢');
    expect(dragon?.detail, '870');
    expect(dragon?.detailIsNote, isFalse);
    expect(dragon?.outcomeInk, roundOutcomeDragonInk);
    expect(
      roundResultDetailInk(detail: dragon!.detail, detailIsNote: false),
      roundNetPositiveInk,
    );

    final tiger = memberRoundBadge(
      resultKey: 'tiger',
      memberId: 15,
      netAmounts: const {15: 12},
      longhu: true,
    );
    expect(tiger?.outcome, '虎赢');
    expect(tiger?.outcomeInk, roundOutcomeTigerInk);

    final player = memberRoundBadge(
      resultKey: 'player',
      memberId: 15,
      netAmounts: const {},
      longhu: false,
    );
    expect(player?.outcome, '闲赢');
    expect(player?.detail, '本局未下注');
    expect(player?.detailIsNote, isTrue);
    expect(player?.outcomeInk, roundOutcomePlayerInk);
    expect(
      roundResultDetailInk(
        detail: player!.detail,
        detailIsNote: player.detailIsNote,
      ),
      roundNoBetInk,
    );

    final banker = memberRoundBadge(
      resultKey: 'banker',
      memberId: 15,
      netAmounts: const {15: 47.5},
      longhu: false,
    );
    expect(banker?.outcome, '庄赢');
    expect(banker?.detail, '47.5');
    expect(banker?.outcomeInk, roundOutcomeBankerInk);

    final loss = memberRoundBadge(
      resultKey: 'player',
      memberId: 15,
      netAmounts: const {15: -100},
      longhu: false,
    );
    expect(loss?.outcome, '闲赢');
    expect(loss?.detail, '-100');
    expect(loss?.detailIsNote, isFalse);
    expect(
      roundResultDetailInk(detail: loss!.detail, detailIsNote: false),
      roundNetNegativeInk,
    );

    final tieMiss = memberRoundBadge(
      resultKey: 'tie',
      memberId: 15,
      netAmounts: const {},
      longhu: false,
    );
    expect(tieMiss?.outcome, '和');
    expect(tieMiss?.detail, '本局未下注');
    expect(tieMiss?.outcomeInk, roundOutcomeTieInk);

    final tiePush = memberRoundBadge(
      resultKey: 'tie',
      memberId: 15,
      netAmounts: const {15: 0},
      longhu: false,
    );
    expect(tiePush?.outcome, '和');
    expect(tiePush?.detail, '0');
    expect(tiePush?.detailIsNote, isFalse);
    expect(tiePush?.outcomeInk, roundOutcomeTieInk);
    expect(
      roundResultDetailInk(detail: tiePush!.detail, detailIsNote: false),
      roundNetPositiveInk,
    );

    expect(
      memberRoundBadge(
        resultKey: 'player',
        memberId: null,
        netAmounts: const {},
        longhu: false,
      ),
      isNull,
    );
  });

  test('socket results keep net amounts out of the HTTP json', () {
    final result = LobbyRoundResult.fromSocket(4, {
      'round_id': 8,
      'result': 'player',
      'userNetAmounts': [
        {'user_id': 15, 'net_amount': 50},
      ],
    });
    expect(result.netAmounts[15], 50);
    expect(result.toApiJson().containsKey('userNetAmounts'), isFalse);
  });
}
