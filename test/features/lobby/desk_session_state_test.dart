import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/lobby/desk_session_state.dart';

void main() {
  test('session without a round is shuffling', () {
    expect(deskIsShuffling({'session': {'id': 8}}), isTrue);
    expect(
      deskIsShuffling({
        'session': {'id': 8},
        'last_round': null,
        'results': const [],
      }),
      isTrue,
    );
  });

  test('a current-session round with empty results stays shuffling', () {
    expect(
      deskIsShuffling({
        'session': {'id': 8},
        'last_round': {
          'id': 41,
          'session_id': 8,
          'status': 'active',
          'results': const [
            {'round_id': 41, 'key': 'banker'},
          ],
        },
        'results': const [],
      }),
      isTrue,
    );
    expect(
      deskIsShuffling({
        'session': {'id': 8},
        'last_round': {'id': 41, 'session_id': 8, 'status': 'betting'},
        'results': const [
          {'round_id': 41},
          'banker',
        ],
      }),
      isTrue,
    );
  });

  test('a recorded desk result ends shuffling', () {
    expect(
      deskIsShuffling({
        'session': {'id': 8},
        'last_round': {'id': 41, 'session_id': 8, 'status': 'betting'},
        'results': const [
          {'round_id': 41, 'key': 'banker'},
        ],
      }),
      isFalse,
    );
  });

  test('earlier results in the same session end shuffling', () {
    expect(
      deskIsShuffling({
        'session': {'id': 8},
        'last_round': {'id': 42, 'session_id': 8, 'status': 'betting'},
        'results': const [
          {'round_id': 41, 'key': 'player'},
        ],
      }),
      isFalse,
    );
  });

  test('a previous session round does not hide shuffling', () {
    expect(
      deskIsShuffling({
        'session': {'id': 9},
        'last_round': {'id': 41, 'session_id': 8},
        'results': const [
          {'round_id': 41, 'key': 'banker'},
        ],
      }),
      isTrue,
    );
  });

  test('no session keeps the normal status path', () {
    expect(deskIsShuffling({'last_round': {'id': 3, 'session_id': 1}}), isFalse);
    expect(deskIsShuffling({}), isFalse);
  });

  test('desks are evaluated independently', () {
    final shuffling = {
      'id': 1,
      'session': {'id': 4},
      'last_round': {'id': 12, 'session_id': 4, 'status': 'betting'},
      'results': const <Object>[],
    };
    final playing = {
      'id': 2,
      'session': {'id': 5},
      'last_round': {'id': 12, 'session_id': 5, 'status': 'betting'},
      'results': const [
        {'round_id': 12, 'key': 'banker'},
      ],
    };
    expect(deskIsShuffling(shuffling), isTrue);
    expect(deskIsShuffling(playing), isFalse);
  });
}
