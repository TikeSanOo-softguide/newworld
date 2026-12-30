import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:newsworld/core/network/api_client.dart';
import 'package:newsworld/features/game_detail/baccarat_detail_models.dart';
import 'package:newsworld/features/game_detail/baccarat_detail_repository.dart';
import 'package:newsworld/features/game_detail/whep_playback.dart';
import 'package:newsworld/features/lobby/models/lobby_round_result.dart';
import 'package:newsworld/features/lobby/realtime/live_table_events.dart';

void main() {
  test('desk min_bet and max_bet stay integer-parsed', () {
    final truncated = BaccaratDeskDetail.fromJson({
      'id': 4,
      'game_id': 2,
      'min_bet': 10.9,
      'max_bet': 20.9,
      'game': {'type': 'BACCARAT'},
    });
    expect(truncated.minBet, 10);
    expect(truncated.maxBet, 20);

    final rejectedFractionString = BaccaratDeskDetail.fromJson({
      'id': 4,
      'game_id': 2,
      'min_bet': '10.9',
      'max_bet': '20.9',
      'game': {'type': 'BACCARAT'},
    });
    expect(rejectedFractionString.minBet, 0);
    expect(rejectedFractionString.maxBet, 0);
  });

  test('rate-limit min and max keep decimal values', () {
    final profile = BaccaratMemberProfile.fromApi({
      'data': {
        'user': {
          'balance': 900,
          'userRateLimits': [
            {
              'resultRateLimit': {
                'result_id': 31,
                'min_bet': '10.5',
                'max_bet': '20.5',
              },
            },
          ],
        },
      },
    });
    expect(profile.resultRateLimits[31]?.minBet, 10.5);
    expect(profile.resultRateLimits[31]?.maxBet, 20.5);

    final desk = BaccaratDeskDetail.fromJson({
      'id': 4,
      'game_id': 2,
      'deskResultRateLimits': [
        {
          'result_id': 31,
          'status': 'online_betting_limit',
          'min_bet': '12.5',
          'max_bet': '30.5',
        },
      ],
      'game': {'type': 'BACCARAT'},
    });
    expect(desk.deskResultRateLimits[31]?.minBet, 12.5);
    expect(desk.deskResultRateLimits[31]?.maxBet, 30.5);
  });

  test('numeric-string socket balances still parse', () {
    final change = MemberBalanceChange.fromPayload({
      'userId': '15',
      'balance': '2970.5',
    });
    expect(change.userId, 15);
    expect(change.balance, 2970.5);
  });

  test('numeric-string net amounts are still skipped', () {
    final result = LobbyRoundResult.fromSocket(4, {
      'round_id': 8,
      'result': 'player',
      'userNetAmounts': [
        {'user_id': 15, 'net_amount': '50'},
        {'user_id': 16, 'net_amount': 25},
      ],
    });
    expect(result.netAmounts.containsKey(15), isFalse);
    expect(result.netAmounts[16], 25);
  });

  test('numeric-string lockedUntil is still ignored', () async {
    final api = ApiClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode({'message': 'locked', 'lockedUntil': '1700000000'}),
          423,
          headers: {'content-type': 'application/json'},
        );
      }),
      baseUrl: 'https://api.example.test/api',
    );

    try {
      await api.getJson('/auth/player_login');
      fail('expected ApiException');
    } on ApiException catch (error) {
      expect(error.lockedUntil, isNull);
    }
  });

  test('numeric lockedUntil is still accepted', () async {
    final api = ApiClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode({'message': 'locked', 'lockedUntil': 1700000000}),
          423,
          headers: {'content-type': 'application/json'},
        );
      }),
      baseUrl: 'https://api.example.test/api',
    );

    try {
      await api.getJson('/auth/player_login');
      fail('expected ApiException');
    } on ApiException catch (error) {
      expect(error.lockedUntil, 1700000000);
    }
  });

  test('numeric-string expiresIn still uses the default 60 seconds', () async {
    final clock = DateTime.utc(2026, 11, 18, 9);
    const camera = 'eg-site-01/camera-112';
    final playback = Uri.parse(
      'https://stream.example.test/eg-site-01/camera-112/main/whep',
    );
    final playbackClient = MemberWhepPlayback(
      api: ApiClient(
        client: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'token': 'play-token',
                'expiresIn': '90',
                'playbackUrl': playback.toString(),
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
        baseUrl: 'https://api.example.test/api',
      ),
      memberToken: () => 'member-token',
      clock: () => clock,
    );

    final grant = await playbackClient.grant(camera);
    expect(grant.expiresAt, clock.add(const Duration(seconds: 60)));
  });

  test('invalid numeric map values still reject the pool map', () {
    expect(
      () => BaccaratPoolTotals.fromApi({
        'data': {
          'round_id': 12,
          'pool_type': 'baccarat',
          'totals': {'banker': 'x'},
          'display_totals': {'banker': 300},
        },
      }),
      throwsFormatException,
    );
  });

  test('missing required IDs still throw FormatException', () {
    expect(
      () => BaccaratDeskDetail.fromJson({
        'game_id': 2,
        'game': {'type': 'BACCARAT'},
      }),
      throwsFormatException,
    );
    expect(
      () => LobbyRoundResult.fromApi(4, {'key': 'banker'}),
      throwsFormatException,
    );
    expect(
      () => BaccaratRoundStatus.fromApi({
        'data': {
          'lastRound': {'status': 'betting'},
        },
      }),
      throwsFormatException,
    );
  });
}
