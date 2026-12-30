import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/auth/no_bet_auto_logout_watcher.dart';
import 'package:newsworld/features/auth/widgets/no_bet_auto_logout_dialog.dart';
import 'package:newsworld/features/lobby/models/lobby_round_result.dart';
import 'package:newsworld/features/lobby/realtime/lobby_socket_service.dart';

void main() {
  group('NoBetAutoLogoutWatcher', () {
    late _WatcherTestSocket socket;
    late ProviderContainer container;

    setUp(() {
      socket = _WatcherTestSocket();
      container = ProviderContainer(
        overrides: [lobbySocketServiceProvider.overrideWithValue(socket)],
      );
    });

    tearDown(() {
      container.dispose();
      socket.dispose();
    });

    test('counts unique active-desk results and preserves count on switch', () {
      final watcher = container.read(noBetAutoLogoutWatcherProvider.notifier);
      watcher.startSession(token: 'session', memberUserId: 42);
      watcher.setActiveDesk(7);

      final first = _result(7, 1);
      socket.emitResult(first);
      socket.emitResult(first);
      socket.emitResult(_result(8, 1));
      expect(
        container.read(noBetAutoLogoutWatcherProvider).consecutiveNoBetResults,
        1,
      );

      watcher.setActiveDesk(8);
      socket.emitResult(_result(7, 2));
      socket.emitResult(_result(8, 2));
      expect(
        container.read(noBetAutoLogoutWatcherProvider).consecutiveNoBetResults,
        2,
      );
    });

    test('participation resets count and threshold starts logout once', () {
      final watcher = container.read(noBetAutoLogoutWatcherProvider.notifier);
      watcher.startSession(token: 'session', memberUserId: 42);
      watcher.setActiveDesk(7);

      socket.emitResult(_result(7, 1));
      socket.emitResult(_result(7, 2, netAmounts: const {42: 0}));
      expect(
        container.read(noBetAutoLogoutWatcherProvider).consecutiveNoBetResults,
        0,
      );

      for (var roundId = 3; roundId <= 12; roundId++) {
        socket.emitResult(_result(7, roundId));
      }

      expect(
        container.read(noBetAutoLogoutWatcherProvider).dialogRequested,
        isTrue,
      );
      expect(watcher.beginLogout(), isTrue);
      expect(watcher.beginLogout(), isFalse);
      socket.emitResult(_result(7, 13));
      expect(
        container.read(noBetAutoLogoutWatcherProvider).consecutiveNoBetResults,
        noBetAutoLogoutThreshold,
      );
    });

    test('counts any desk until one is open, then only that desk', () {
      final watcher = container.read(noBetAutoLogoutWatcherProvider.notifier);
      watcher.startSession(token: 'session', memberUserId: 42);
      socket.emitResult(_result(7, 1));
      expect(
        container.read(noBetAutoLogoutWatcherProvider).consecutiveNoBetResults,
        1,
      );

      watcher.setActiveDesk(8);
      socket.emitResult(_result(7, 2));
      socket.emitResult(_result(8, 2));
      expect(
        container.read(noBetAutoLogoutWatcherProvider).consecutiveNoBetResults,
        2,
      );

      watcher.setActiveDesk(null);
      socket.emitResult(_result(9, 3));
      expect(
        container.read(noBetAutoLogoutWatcherProvider).consecutiveNoBetResults,
        3,
      );

      watcher.stopSession();
      socket.emitResult(_result(7, 4));
      final state = container.read(noBetAutoLogoutWatcherProvider);
      expect(state.sessionActive, isFalse);
      expect(state.consecutiveNoBetResults, 0);
    });

    test('same-desk owner release restores the remaining published desk', () {
      final watcher = container.read(noBetAutoLogoutWatcherProvider.notifier);
      watcher.startSession(token: 'session', memberUserId: 42);
      final older = Object();
      final newer = Object();

      watcher.publishActiveDesk(7, older);
      watcher.publishActiveDesk(7, newer);
      watcher.releaseActiveDesk(7, owner: newer);
      expect(container.read(noBetAutoLogoutWatcherProvider).activeDeskId, 7);

      socket.emitResult(_result(8, 1));
      expect(
        container.read(noBetAutoLogoutWatcherProvider).consecutiveNoBetResults,
        0,
      );

      watcher.releaseActiveDesk(7, owner: older);
      expect(
        container.read(noBetAutoLogoutWatcherProvider).activeDeskId,
        isNull,
      );
    });

    test('releaseActiveDesk clears only the matching published desk', () {
      final watcher = container.read(noBetAutoLogoutWatcherProvider.notifier);
      watcher.startSession(token: 'session', memberUserId: 42);
      watcher.setActiveDesk(7);
      socket.emitResult(_result(7, 1));
      expect(
        container.read(noBetAutoLogoutWatcherProvider).consecutiveNoBetResults,
        1,
      );

      watcher.setActiveDesk(8);
      watcher.releaseActiveDesk(7);
      expect(container.read(noBetAutoLogoutWatcherProvider).activeDeskId, 8);

      watcher.releaseActiveDesk(8);
      final state = container.read(noBetAutoLogoutWatcherProvider);
      expect(state.activeDeskId, isNull);
      expect(state.consecutiveNoBetResults, 1);
    });

    test('stops counting when the session ends', () {
      final watcher = container.read(noBetAutoLogoutWatcherProvider.notifier);
      watcher.startSession(token: 'session', memberUserId: 42);
      watcher.setActiveDesk(7);
      socket.emitResult(_result(7, 2));
      expect(
        container.read(noBetAutoLogoutWatcherProvider).consecutiveNoBetResults,
        1,
      );

      watcher.stopSession();
      socket.emitResult(_result(7, 3));
      final state = container.read(noBetAutoLogoutWatcherProvider);
      expect(state.sessionActive, isFalse);
      expect(state.consecutiveNoBetResults, 0);
    });

    test('reuses one result listener and resets for a new session', () {
      final watcher = container.read(noBetAutoLogoutWatcherProvider.notifier);
      watcher.startSession(token: 'session-1', memberUserId: 42);
      watcher.startSession(token: 'session-1', memberUserId: 42);
      expect(socket.resultListenerCount, 1);

      watcher.setActiveDesk(7);
      socket.emitResult(_result(7, 1));
      watcher.startSession(token: 'session-2', memberUserId: 42);
      final state = container.read(noBetAutoLogoutWatcherProvider);
      expect(state.activeDeskId, isNull);
      expect(state.consecutiveNoBetResults, 0);
      expect(socket.resultListenerCount, 1);
    });

    test('keeps the threshold and pending logout until explicitly resumed', () {
      final watcher = container.read(noBetAutoLogoutWatcherProvider.notifier);
      watcher.startSession(token: 'session', memberUserId: 42);
      watcher.setActiveDesk(7);
      for (var roundId = 1; roundId <= noBetAutoLogoutThreshold; roundId++) {
        socket.emitResult(_result(7, roundId));
      }

      expect(watcher.markLogoutPending(), isTrue);
      watcher.startSession(token: 'session', memberUserId: 42);
      final pending = container.read(noBetAutoLogoutWatcherProvider);
      expect(pending.consecutiveNoBetResults, noBetAutoLogoutThreshold);
      expect(pending.dialogRequested, isTrue);
      expect(pending.logoutPending, isTrue);

      expect(watcher.beginLogout(), isTrue);
      expect(watcher.beginLogout(), isFalse);
      final completed = container.read(noBetAutoLogoutWatcherProvider);
      expect(completed.logoutPending, isFalse);
      expect(completed.consecutiveNoBetResults, noBetAutoLogoutThreshold);
    });
  });

  testWidgets('reference dialog fits mobile and confirms only once', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final confirmation = Completer<void>();
    var confirmCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(320, 480)),
          child: NoBetAutoLogoutDialog(
            onConfirm: () {
              confirmCount++;
              return confirmation.future;
            },
          ),
        ),
      ),
    );

    expect(find.text('您的账号已经被踢出'), findsOneWidget);
    expect(find.text('确认'), findsOneWidget);
    final panel = find.byWidgetPredicate(
      (widget) =>
          widget is DecoratedBox &&
          widget.decoration is BoxDecoration &&
          (widget.decoration as BoxDecoration).color == const Color(0xFF666666),
    );
    expect(panel, findsOneWidget);
    expect(tester.getSize(panel).width, lessThanOrEqualTo(288));

    await tester.tap(find.text('确认'));
    await tester.pump();
    await tester.tap(find.text('确认'));
    await tester.pump(const Duration(seconds: 5));
    expect(confirmCount, 1);

    confirmation.complete();
    await tester.pump();
  });

  testWidgets('automatically logs out after three seconds', (tester) async {
    var confirmCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: NoBetAutoLogoutDialog(
          onConfirm: () async {
            confirmCount++;
          },
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 2999));
    expect(confirmCount, 0);

    await tester.pump(const Duration(milliseconds: 1));
    expect(confirmCount, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dialog stays inside phone and landscape viewports', (
    tester,
  ) async {
    for (final size in const [Size(390, 844), Size(844, 390), Size(320, 480)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: size),
            child: NoBetAutoLogoutDialog(onConfirm: () async {}),
          ),
        ),
      );
      await tester.pump();

      final panel = find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).color ==
                const Color(0xFF666666),
      );
      expect(panel, findsOneWidget);
      final panelSize = tester.getSize(panel);
      expect(panelSize.width, lessThanOrEqualTo(size.width - 32));
      expect(panelSize.height, lessThanOrEqualTo(size.height - 32));
      expect(panelSize.width, greaterThan(0));
      expect(panelSize.height, greaterThan(0));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('three-second timeout uses the automatic confirmation callback', (
    tester,
  ) async {
    var manualConfirmations = 0;
    var automaticConfirmations = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: NoBetAutoLogoutDialog(
          onConfirm: () async => manualConfirmations++,
          onAutoConfirm: () async => automaticConfirmations++,
        ),
      ),
    );

    await tester.pump(noBetAutoLogoutDialogDuration);
    await tester.pump();

    expect(manualConfirmations, 0);
    expect(automaticConfirmations, 1);
  });
}

LobbyRoundResult _result(
  int deskId,
  int roundId, {
  Map<int, num> netAmounts = const {},
}) {
  return LobbyRoundResult(
    deskId: deskId,
    roundId: roundId,
    key: 'banker',
    netAmounts: netAmounts,
  );
}

class _WatcherTestSocket extends LobbySocketService {
  _WatcherTestSocket() : super(apiBaseUrl: 'https://example.test') {
    _resultController = StreamController<LobbyRoundResult>.broadcast(
      sync: true,
      onListen: () => resultListenerCount++,
    );
  }

  late final StreamController<LobbyRoundResult> _resultController;
  int resultListenerCount = 0;

  @override
  Stream<LobbyRoundResult> get results => _resultController.stream;

  void emitResult(LobbyRoundResult result) => _resultController.add(result);

  @override
  void dispose() {
    unawaited(_resultController.close());
    super.dispose();
  }
}
