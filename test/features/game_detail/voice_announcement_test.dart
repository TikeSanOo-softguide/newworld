import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/voice_announcement.dart';

void main() {
  VoiceAnnouncer open({bool enabled = true}) {
    final voices = VoiceAnnouncer(enabled: enabled)..bindDesk(1);
    return voices;
  }

  test('the first status is silent and the next phase plays once', () {
    final voices = open();
    expect(voices.onStatus('active'), isNull);
    expect(voices.onStatus('active'), isNull);
    expect(voices.onStatus('betting')?.asset, 'voices/start-betting.mp3');
    expect(voices.onStatus('betting'), isNull);
    expect(voices.onStatus('dealing')?.asset, 'voices/stop-betting.mp3');
    expect(voices.onStatus('dealing'), isNull);
    expect(voices.onStatus('finished'), isNull);
  });

  test('ten-second audio plays once on an exact downward crossing', () {
    final voices = open()..onStatus('betting');
    expect(voices.onTimer(status: 'betting', seconds: 15), isNull);
    expect(voices.onTimer(status: 'betting', seconds: 11), isNull);
    expect(
      voices.onTimer(status: 'betting', seconds: 10)?.asset,
      'voices/betting-10-seconds.mp3',
    );
    expect(voices.onTimer(status: 'betting', seconds: 10), isNull);
    expect(voices.onTimer(status: 'betting', seconds: 9), isNull);
  });

  test('a skipped 10-second value does not play the cue', () {
    final voices = open()..onStatus('betting');
    expect(voices.onTimer(status: 'betting', seconds: 11), isNull);
    expect(voices.onTimer(status: 'betting', seconds: 9), isNull);
    expect(voices.onTimer(status: 'betting', seconds: 8), isNull);
  });

  test('opening on exactly 10 seconds still announces it', () {
    final voices = open()..onStatus('betting');
    expect(
      voices.onTimer(status: 'betting', seconds: 10)?.asset,
      'voices/betting-10-seconds.mp3',
    );
  });

  test('voice disabled at 10 does not play the cue', () {
    final voices = open()..onStatus('betting');
    voices.enabled = false;
    expect(voices.onTimer(status: 'betting', seconds: 11), isNull);
    expect(voices.onTimer(status: 'betting', seconds: 10), isNull);
    voices.enabled = true;
    expect(voices.onTimer(status: 'betting', seconds: 9), isNull);
  });

  test('a new round resets the ten-second cue latch', () {
    final voices = open()..onStatus('betting');
    expect(voices.onTimer(status: 'betting', seconds: 11), isNull);
    expect(
      voices.onTimer(status: 'betting', seconds: 10)?.asset,
      'voices/betting-10-seconds.mp3',
    );
    expect(voices.onTimer(status: 'betting', seconds: 10), isNull);

    voices.onDisplayedRound(2);
    expect(
      voices.onTimer(status: 'betting', seconds: 10)?.asset,
      'voices/betting-10-seconds.mp3',
    );
    expect(voices.onTimer(status: 'betting', seconds: 10), isNull);

    voices.onStatus('dealing');
    voices.onStatus('betting');
    expect(voices.onTimer(status: 'betting', seconds: 10), isNotNull);
  });

  test('non-betting timer values do not play the ten-second cue', () {
    final voices = open();
    expect(voices.onTimer(status: 'dealing', seconds: 10), isNull);
    expect(voices.onTimer(status: 'finished', seconds: 10), isNull);
  });

  test(
    'speaker off consumes phase changes and keeps a missed result repeatable',
    () {
      final voices = open();
      voices.onStatus('active');
      voices.enabled = false;
      expect(voices.onStatus('betting'), isNull);
      voices.enabled = true;
      expect(voices.onStatus('betting'), isNull);

      voices.onStatus('dealing');
      voices.enabled = false;
      expect(
        voices.onResult(gameType: 'BACCARAT', roundId: 4, result: 'player'),
        isNull,
      );
      voices.enabled = true;
      expect(
        voices
            .onResult(gameType: 'BACCARAT', roundId: 4, result: 'player')
            ?.asset,
        'voices/player-win.mp3',
      );
      expect(voices.onStatus('betting')?.asset, 'voices/start-betting.mp3');
    },
  );

  test('a repeated result does not play twice', () {
    final voices = open()..onStatus('dealing');
    expect(
      voices
          .onResult(gameType: 'BACCARAT', roundId: 8, result: 'banker')
          ?.asset,
      'voices/banker-win.mp3',
    );
    expect(
      voices.onResult(gameType: 'BACCARAT', roundId: 8, result: 'banker'),
      isNull,
    );
  });

  test('switching desks does not keep the previous table result', () {
    final voices = open()..onStatus('dealing');
    voices.onResult(gameType: 'BACCARAT', roundId: 3, result: 'banker');
    voices.bindDesk(2);
    expect(voices.onStatus('dealing'), isNull);
    expect(
      voices.onResult(gameType: 'LONGHU', roundId: 3, result: 'dragon')?.asset,
      'voices/dragon-win.mp3',
    );
  });

  test('a new displayed round can announce its own result', () {
    final voices = open()..onStatus('dealing');
    voices.onResult(gameType: 'LONGHU', roundId: 1, result: 'tiger');
    voices.onDisplayedRound(2);
    expect(
      voices.onResult(gameType: 'LONGHU', roundId: 2, result: 'tie')?.asset,
      'voices/tie-win.mp3',
    );
  });

  test('baccarat and longhu files follow the website combinations', () {
    expect(
      voiceCueForResult('BACCARAT', 'banker|bankerPair')?.asset,
      'voices/banker-banker-pair-win.mp3',
    );
    expect(
      voiceCueForResult('BACCARAT', 'banker|playerPair')?.asset,
      'voices/banker-player-pair-win.mp3',
    );
    expect(
      voiceCueForResult('BACCARAT', 'banker|bankerPair|playerPair')?.asset,
      'voices/banker-banker-player-pair-win.mp3',
    );
    expect(
      voiceCueForResult('BACCARAT', 'player|playerPair')?.asset,
      'voices/player-plyaer-pair-win.mp3',
    );
    expect(
      voiceCueForResult('BACCARAT', 'player|bankerPair')?.asset,
      'voices/player-banker-pair-win.mp3',
    );
    expect(
      voiceCueForResult('BACCARAT', 'player|bankerPair|playerPair')?.asset,
      'voices/player-banker-player-pair-win.mp3',
    );
    expect(
      voiceCueForResult('BACCARAT', 'tie|bankerPair')?.asset,
      'voices/tie-banker-pair-win.mp3',
    );
    expect(
      voiceCueForResult('BACCARAT', 'tie|playerPair')?.asset,
      'voices/tie-player-pair-win.mp3',
    );
    expect(
      voiceCueForResult('BACCARAT', 'tie|bankerPair|playerPair')?.asset,
      'voices/tie-banker-player-pair-win.mp3',
    );
    expect(
      voiceCueForResult('BACCARAT', 'player')?.asset,
      'voices/player-win.mp3',
    );
    expect(voiceCueForResult('BACCARAT', 'tie')?.asset, 'voices/tie-win.mp3');
    expect(
      voiceCueForResult('LONGHU', 'dragon')?.asset,
      'voices/dragon-win.mp3',
    );
    expect(voiceCueForResult('LONGHU', 'tiger')?.asset, 'voices/tiger-win.mp3');
    expect(voiceCueForResult('LONGHU', 'tie')?.asset, 'voices/tie-win.mp3');
    expect(voiceCueForResult('BACCARAT', 'supertwoSix'), isNull);
  });

  test('every mapped voice file is bundled', () {
    const files = [
      'start-betting.mp3',
      'stop-betting.mp3',
      'betting-10-seconds.mp3',
      'banker-win.mp3',
      'banker-banker-pair-win.mp3',
      'banker-player-pair-win.mp3',
      'banker-banker-player-pair-win.mp3',
      'player-win.mp3',
      'player-plyaer-pair-win.mp3',
      'player-banker-pair-win.mp3',
      'player-banker-player-pair-win.mp3',
      'tie-win.mp3',
      'tie-banker-pair-win.mp3',
      'tie-player-pair-win.mp3',
      'tie-banker-player-pair-win.mp3',
      'dragon-win.mp3',
      'tiger-win.mp3',
    ];
    for (final name in files) {
      expect(File('assets/voices/$name').existsSync(), isTrue, reason: name);
    }
  });
}
