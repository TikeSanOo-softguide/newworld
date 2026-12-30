import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/lobby/realtime/lobby_socket_service.dart';
import 'package:socket_io_client/socket_io_client.dart' as socket_io;
import 'package:socket_io_client/src/engine/socket.dart' as engine_socket;

void main() {
  test(
    'production socket options isolate wrappers and authenticate generation 3',
    () async {
      const url = 'https://socket-cache-production.test';
      final cacheKey = _cacheKey(Uri.parse(url));
      var currentGeneration = 0;
      const firstCapturedGeneration = 0;
      const secondCapturedGeneration = 3;
      var firstTokenReads = 0;
      var secondTokenReads = 0;
      final firstDiagnostics = <Map<String, Object?>>[];
      final secondDiagnostics = <Map<String, Object?>>[];
      final firstAuthFinished = Completer<void>();
      final secondAuthFinished = Completer<void>();

      final firstOptions = socketOptions(
        'initial-token',
        tokenProvider: () async {
          firstTokenReads++;
          return 'token-A1';
        },
        isSessionCurrent: () => firstCapturedGeneration == currentGeneration,
        onAuthDiagnostic:
            (
              event, {
              required elapsedMs,
              tokenPresent,
              sessionCurrent,
              detail,
            }) {
              firstDiagnostics.add({
                'event': event,
                'sessionCurrent': sessionCurrent ?? false,
              });
              if (event == 'event=auth_callback_skipped') {
                firstAuthFinished.complete();
              }
            },
      );
      final first = socket_io.io(url, firstOptions);
      final firstEngine = _RecordingEngine();
      first.io.engine = firstEngine;

      currentGeneration = 3;
      final secondOptions = socketOptions(
        'initial-token',
        tokenProvider: () async {
          secondTokenReads++;
          return 'token-A2';
        },
        isSessionCurrent: () => secondCapturedGeneration == currentGeneration,
        onAuthDiagnostic:
            (
              event, {
              required elapsedMs,
              tokenPresent,
              sessionCurrent,
              detail,
            }) {
              secondDiagnostics.add({
                'event': event,
                'sessionCurrent': sessionCurrent ?? false,
              });
              if (event == 'event=auth_callback_invoked') {
                secondAuthFinished.complete();
              }
            },
      );
      final second = socket_io.io(url, secondOptions);
      final secondEngine = _RecordingEngine();
      second.io.engine = secondEngine;

      addTearDown(() {
        first.dispose();
        second.dispose();
        socket_io.cache.remove(cacheKey);
      });

      expect(firstOptions['forceNew'], isTrue);
      expect(secondOptions['forceNew'], isTrue);
      expect(identical(first.io, second.io), isFalse);
      expect(identical(first, second), isFalse);

      first.onopen();
      await firstAuthFinished.future;
      expect(firstTokenReads, 1);
      expect(firstEngine.writes, isEmpty);
      expect(
        firstDiagnostics.any(
          (entry) =>
              entry['event'] == 'event=auth_callback_skipped' &&
              entry['sessionCurrent'] == false,
        ),
        isTrue,
      );

      second.onopen();
      await secondAuthFinished.future;
      expect(secondCapturedGeneration, 3);
      expect(currentGeneration, 3);
      expect(secondTokenReads, 1);
      expect(
        secondDiagnostics.any(
          (entry) =>
              entry['event'] == 'event=auth_callback_invoked' &&
              entry['sessionCurrent'] == true,
        ),
        isTrue,
      );
      expect(secondEngine.writes, hasLength(1));
      expect(secondEngine.writes.single, startsWith('0'));

      first.dispose();
      expect(firstEngine.closed, isTrue);
      expect(secondEngine.closed, isFalse);
    },
  );

  test(
    'root URL reuses the cached socket and forceNew installs fresh auth',
    () {
      const url = 'https://socket-cache-reuse.test';
      final cacheKey = _cacheKey(Uri.parse(url));
      var generation = 0;
      var authA1Calls = 0;
      var authA2Calls = 0;
      var callbackCompletions = 0;

      void authA1(void Function(Map auth) callback) {
        authA1Calls++;
        if (generation != 0) return;
        callback({'source': 'A1'});
      }

      void authA2(void Function(Map auth) callback) {
        authA2Calls++;
        callbackCompletions++;
        callback({'source': 'A2'});
      }

      final first = socket_io.io(url, {'autoConnect': false, 'auth': authA1});
      final firstManager = first.io;
      final firstEngine = _RecordingEngine();
      firstManager.engine = firstEngine;

      addTearDown(() {
        first.dispose();
        socket_io.cache.remove(cacheKey);
      });

      generation = 3;
      final second = socket_io.io(url, {'autoConnect': false, 'auth': authA2});
      expect(identical(second.io, firstManager), isTrue);
      expect(identical(second, first), isTrue);
      expect(identical(second.auth, authA1), isTrue);

      second.onopen();

      expect(authA1Calls, 1);
      expect(authA2Calls, 0);
      expect(callbackCompletions, 0);
      expect(firstEngine.writes, isEmpty);

      final forceNewOptions = socket_io.OptionBuilder()
        ..disableAutoConnect()
        ..enableForceNew()
        ..setAuthFn(authA2);
      final forced = socket_io.io(url, forceNewOptions.build());
      final forcedEngine = _RecordingEngine();
      forced.io.engine = forcedEngine;
      addTearDown(forced.dispose);

      expect(identical(forced.io, firstManager), isFalse);
      expect(identical(forced, first), isFalse);
      expect(identical(forced.auth, authA2), isTrue);

      forced.onopen();

      expect(authA2Calls, 1);
      expect(callbackCompletions, 1);
      expect(forcedEngine.writes, hasLength(1));
      expect(forcedEngine.writes.single, startsWith('0'));
    },
  );

  test('a normalized root slash also avoids reusing the root namespace', () {
    const url = 'https://socket-cache-slash.test/';
    final cacheKey = _cacheKey(Uri.parse(url));
    var authA2Calls = 0;
    final writes = _RecordingEngine();

    void authA1(void Function(Map auth) callback) {}

    void authA2(void Function(Map auth) callback) {
      authA2Calls++;
      callback({'source': 'A2'});
    }

    final first = socket_io.io(url, {'autoConnect': false, 'auth': authA1});
    final firstManager = first.io;
    final second = socket_io.io(url, {'autoConnect': false, 'auth': authA2});
    second.io.engine = writes;

    addTearDown(() {
      first.dispose();
      second.dispose();
      socket_io.cache.remove(cacheKey);
    });

    expect(identical(second.io, firstManager), isFalse);
    expect(identical(second, first), isFalse);
    expect(identical(second.auth, authA2), isTrue);

    second.onopen();

    expect(authA2Calls, 1);
    expect(writes.writes, hasLength(1));
    expect(writes.writes.single, startsWith('0'));
  });
}

String _cacheKey(Uri uri) => '${uri.scheme}://${uri.host}:${uri.port}';

class _RecordingEngine implements engine_socket.Socket {
  final List<dynamic> writes = [];
  bool closed = false;

  @override
  engine_socket.Socket write(dynamic message, dynamic options, [dynamic fn]) {
    writes.add(message);
    return this;
  }

  @override
  engine_socket.Socket close() {
    closed = true;
    return this;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
