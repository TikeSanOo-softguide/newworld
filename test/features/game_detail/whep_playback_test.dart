import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:newsworld/core/network/api_client.dart';
import 'package:newsworld/features/game_detail/whep_playback.dart';

void main() {
  const camera = 'eg-site-01/camera-112';
  final playback = Uri.parse(
    'https://stream.example.test/eg-site-01/camera-112/main/whep',
  );

  test('accepts only an http WHEP url for the requested camera', () {
    expect(isAllowedWhepPlaybackUrl(playback, camera), isTrue);
    expect(
      isAllowedWhepPlaybackUrl(
        Uri.parse('https://stream.example.test/other/camera-112/main/whep'),
        camera,
      ),
      isFalse,
    );
    expect(
      isAllowedWhepPlaybackUrl(
        Uri.parse('https://user:pass@stream.example.test/eg-site-01/camera-112/main/whep'),
        camera,
      ),
      isFalse,
    );
    expect(
      isAllowedWhepPlaybackUrl(
        Uri.parse('rtsp://stream.example.test/eg-site-01/camera-112/main/whep'),
        camera,
      ),
      isFalse,
    );
  });

  test('reads an SDP answer and a JSON answer without following redirects', () {
    final sdp = readWhepAnswer(
      response: http.Response(
        'answer-sdp',
        201,
        headers: {
          'content-type': 'application/sdp',
          'location': '/sessions/9',
        },
      ),
      playbackUrl: playback,
    );
    expect(sdp.sdp, 'answer-sdp\r\n');
    final crlf = readWhepAnswer(
      response: http.Response(
        'v=0\r\n'
        'm=video 9 UDP/TLS/RTP/SAVPF 96\r\n'
        'a=mid:0\r\n'
        'a=ssrc:1 cname:x\r\n'
        'a=sendonly\r\n',
        200,
        headers: {'content-type': 'application/sdp'},
      ),
      playbackUrl: playback,
    );
    expect(crlf.sdp.contains('a=mid:0\r\na=sendonly\r\n'), isTrue);
    expect(crlf.sdp.indexOf('a=sendonly'), lessThan(crlf.sdp.indexOf('a=ssrc')));
    expect(crlf.sdp.endsWith('\r\n'), isTrue);
    expect(
      sdp.sessionUrl.toString(),
      'https://stream.example.test/sessions/9',
    );

    final jsonAnswer = readWhepAnswer(
      response: http.Response(
        jsonEncode({
          'data': {'sdp': 'json-answer'},
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
      playbackUrl: playback,
    );
    expect(jsonAnswer.sdp, 'json-answer\r\n');
    expect(
      () => readWhepAnswer(
        response: http.Response('', 302),
        playbackUrl: playback,
      ),
      throwsA(isA<WhepPlaybackException>()),
    );
  });

  test('mints one token and posts the offer with that token', () async {
    var grants = 0;
    var offers = 0;
    final clock = DateTime.utc(2026, 11, 18, 9);
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/stream/token')) {
        grants += 1;
        expect(request.headers['authorization'], 'Bearer member-token');
        expect(request.url.queryParameters['camera'], camera);
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'token': 'play-token',
              'expiresIn': 60,
              'camera': camera,
              'playbackUrl': playback.toString(),
            },
          }),
          200,
        );
      }
      offers += 1;
      expect(request.method, 'POST');
      expect(request.url, playback);
      expect(request.followRedirects, isFalse);
      expect(request.headers['authorization'], 'Bearer play-token');
      expect(request.headers['content-type'], 'application/sdp');
      expect(request.body, 'offer-sdp');
      return http.Response(
        'answer-sdp',
        201,
        headers: {
          'content-type': 'application/sdp',
          'location': '/sessions/9',
        },
      );
    });
    final playbackClient = MemberWhepPlayback(
      api: ApiClient(client: client, baseUrl: 'https://api.example.test/api'),
      memberToken: () => 'member-token',
      clock: () => clock,
    );

    final first = await playbackClient.grant(camera);
    final second = await playbackClient.grant(camera);
    expect(grants, 1);
    expect(identical(first, second), isTrue);

    final answer = await playbackClient.postOffer(
      grant: first,
      sdp: 'offer-sdp',
    );
    expect(offers, 1);
    expect(answer.sdp, 'answer-sdp\r\n');
    expect(answer.sessionUrl?.path, '/sessions/9');
  });

  test('rejects a playback url that is not WHEP for the camera', () async {
    final client = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'data': {
            'token': 'play-token',
            'expiresIn': 60,
            'playbackUrl': 'https://evil.example.test/live.m3u8',
          },
        }),
        200,
      );
    });
    final playbackClient = MemberWhepPlayback(
      api: ApiClient(client: client, baseUrl: 'https://api.example.test/api'),
      memberToken: () => 'member-token',
    );
    expect(
      playbackClient.grant(camera),
      throwsA(isA<WhepPlaybackException>()),
    );
  });
}
