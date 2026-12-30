import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/game_table_profile.dart';

void main() {
  test('Baccarat profile uses the existing five-way table configuration', () {
    final profile = GameTableProfile.forType('baccarat');

    expect(profile, same(GameTableProfile.baccarat));
    expect(profile.gameType, 'BACCARAT');
    expect(profile.longhu, isFalse);
    expect(profile.allowedResultKeys, {
      'banker',
      'player',
      'tie',
      'bankerPair',
      'playerPair',
      'big',
      'small',
      'lucky6Two',
      'lucky6Three',
      'lucky7Two',
      'lucky7Three',
    });
    expect(profile.mainResultKeys, {'banker', 'player', 'tie'});
    expect(profile.limitKeyOrder, [
      'banker',
      'player',
      'tie',
      'bankerPair',
      'playerPair',
    ]);
    expect(
      profile.footerLabels.map((item) => '${item.resultKey}:${item.label}'),
      ['banker:庄', 'player:闲', 'tie:和', 'bankerPair:庄对', 'playerPair:闲对'],
    );
    expect(
      profile.askRoadLabels.map((item) => '${item.label}:${item.secondMarker}'),
      ['庄问路:false', '闲问路:false'],
    );
    expect(profile.board, GameTableBoard.baccarat);
    expect(profile.boardResultKeys, [
      'player',
      'playerPair',
      'bankerPair',
      'tie',
      'banker',
    ]);
  });

  test('Longhu profile supports main and all eight side-bet result keys', () {
    final profile = GameTableProfile.forType('LONGHU');

    expect(profile, same(GameTableProfile.longhuTable));
    expect(profile.gameType, 'LONGHU');
    expect(profile.longhu, isTrue);
    expect(
      profile.allowedResultKeys,
      containsAll([
        'dragon',
        'tiger',
        'tie',
        'dragonRed',
        'dragonBlack',
        'dragonSingle',
        'dragonOdd',
        'dragonDouble',
        'dragonEven',
        'tigerRed',
        'tigerBlack',
        'tigerSingle',
        'tigerOdd',
        'tigerDouble',
        'tigerEven',
      ]),
    );
    expect(profile.mainResultKeys, {'dragon', 'tiger', 'tie'});
    expect(profile.limitKeyOrder, ['dragon', 'tiger', 'tie']);
    expect(
      profile.footerLabels.map((item) => '${item.resultKey}:${item.label}'),
      ['dragon:龙', 'tiger:虎', 'tie:和'],
    );
    expect(
      profile.askRoadLabels.map((item) => '${item.label}:${item.secondMarker}'),
      ['龙问路:true', '虎问路:true'],
    );
    expect(profile.board, GameTableBoard.longhu);
    expect(profile.boardResultKeys, ['dragon', 'tie', 'tiger']);
  });

  test('unsupported game types are rejected', () {
    expect(() => GameTableProfile.forType(null), throwsFormatException);
    expect(() => GameTableProfile.forType(''), throwsFormatException);
    expect(() => GameTableProfile.forType('ROULETTE'), throwsFormatException);
    expect(
      () => GameTableProfile.forType('BACCARAT '),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          '不支持的游戏类型: BACCARAT ',
        ),
      ),
    );
  });
}
