import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:newsworld/core/network/api_client.dart';
import 'package:newsworld/core/network/app_endpoints.dart';
import 'package:newsworld/features/lobby/lobby_repository.dart';

void main() {
  test('lobby requests keep their paths, methods, and query', () async {
    final client = _RecordingClient();
    final repository = LobbyRepository(
      ApiClient(client: client, baseUrl: 'https://api.example.test/api'),
    );

    await repository.verify('member-jwt');
    await repository.updateRoom(
      token: 'member-jwt',
      csrfToken: 'csrf-token',
      room: 'home',
    );
    await repository.getProfile('member-jwt');
    await repository.lastRoundStatus(4, 'member-jwt');
    final desks = await repository.getDesks('member-jwt');

    expect(desks, isNull);
    expect(client.calls, [
      'GET /api/auth/player_verify',
      'PATCH /api/user/room',
      'GET /api/user/profile',
      'GET /api/user/last_round_status/4',
      'GET /api/user/desks',
    ]);
    expect(client.queries[4], AppEndpoints.siteNameUserQuery);
    expect(client.bodies[1], {'room': 'home'});
    expect(client.tokens, everyElement('Bearer member-jwt'));
    expect(client.csrf.where((value) => value != null), ['csrf-token']);
  });

  test(
    'queued stale room writes are skipped in favor of the latest room',
    () async {
      final client = _RecordingClient();
      final repository = LobbyRepository(
        ApiClient(client: client, baseUrl: 'https://api.example.test/api'),
      );

      final first = repository.updateRoom(
        token: 'member-jwt',
        csrfToken: 'csrf-token',
        room: 'home',
      );
      final second = repository.updateRoom(
        token: 'member-jwt',
        csrfToken: 'csrf-token',
        room: '8',
      );
      await Future.wait([first, second]);

      expect(_rooms(client), ['8']);
    },
  );

  test(
    'an in-flight room write finishes before the latest room is sent',
    () async {
      final client = _RecordingClient()..holdFirstPatch = Completer<void>();
      final repository = LobbyRepository(
        ApiClient(client: client, baseUrl: 'https://api.example.test/api'),
      );

      final first = repository.updateRoom(
        token: 'member-jwt',
        csrfToken: 'csrf-token',
        room: 'home',
      );
      await client.firstPatchStarted.future;
      final second = repository.updateRoom(
        token: 'member-jwt',
        csrfToken: 'csrf-token',
        room: '8',
      );
      client.holdFirstPatch!.complete();
      await Future.wait([first, second]);

      expect(_rooms(client), ['home', '8']);
    },
  );
}

List<Object?> _rooms(_RecordingClient client) {
  return [
    for (var index = 0; index < client.calls.length; index++)
      if (client.calls[index] == 'PATCH /api/user/room')
        (client.bodies[index] as Map)['room'],
  ];
}

class _RecordingClient extends http.BaseClient {
  final calls = <String>[];
  final queries = <Map<String, String>>[];
  final bodies = <Object?>[];
  final tokens = <String?>[];
  final csrf = <String?>[];
  Completer<void>? holdFirstPatch;
  final firstPatchStarted = Completer<void>();
  var _heldPatch = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (holdFirstPatch != null &&
        !_heldPatch &&
        request.method == 'PATCH' &&
        request.url.path.endsWith('/user/room')) {
      _heldPatch = true;
      if (!firstPatchStarted.isCompleted) firstPatchStarted.complete();
      await holdFirstPatch!.future;
    }
    calls.add('${request.method} ${request.url.path}');
    queries.add(request.url.queryParameters);
    tokens.add(request.headers['authorization']);
    csrf.add(request.headers['x-csrf-token']);
    if (request is http.Request && request.body.isNotEmpty) {
      bodies.add(jsonDecode(request.body));
    } else {
      bodies.add(null);
    }
    return http.StreamedResponse(
      Stream<List<int>>.value('{}'.codeUnits),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}
