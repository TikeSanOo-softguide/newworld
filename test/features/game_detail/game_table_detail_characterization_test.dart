import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/core/network/network_connectivity.dart';
import 'package:newsworld/features/auth/auth_service.dart';
import 'package:newsworld/features/auth/authenticated_session_host.dart';
import 'package:newsworld/features/auth/no_bet_auto_logout_watcher.dart';
import 'package:newsworld/features/game_detail/game_table_detail_page.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_betting_panel.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_video_panel.dart';
import 'package:newsworld/features/game_detail/widgets/camera_surface.dart';
import 'package:newsworld/features/game_detail/widgets/live_card_overlay.dart';
import 'package:newsworld/features/preload/lobby_preload.dart';

import 'detail_characterization_harness.dart';

void main() {
  testWidgets(
    'a held LONGHU load does not render a Baccarat board before the desk arrives',
    (tester) async {
      final harness = await openDetailChar(
        tester,
        deskId: 6,
        holdInitialLoad: true,
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byKey(const ValueKey('bet-zone-dragon')), findsNothing);
      expect(find.byKey(const ValueKey('bet-zone-player')), findsNothing);
      expect(harness.watcher.activeDeskId, isNull);
      expect(harness.watchDeskId, isNull);

      harness.client.holdDesks!.complete();
      await settleDetailPumps(tester);

      expect(find.text('L1'), findsOneWidget);
      expect(find.byKey(const ValueKey('bet-zone-dragon')), findsOneWidget);
      expect(harness.watcher.activeDeskId, 6);
      expect(harness.watchDeskId, 6);
    },
  );

  testWidgets('a loaded LONGHU desk renders the dragon-tiger board', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 6);

    expect(find.text('L1'), findsOneWidget);
    expect(
      tester
          .widget<BaccaratBettingPanel>(find.byType(BaccaratBettingPanel))
          .longhu,
      isTrue,
    );
    expect(find.byKey(const ValueKey('bet-zone-dragon')), findsOneWidget);
    expect(find.byKey(const ValueKey('bet-zone-tie')), findsOneWidget);
    expect(find.byKey(const ValueKey('bet-zone-tiger')), findsOneWidget);
    expect(find.byKey(const ValueKey('bet-zone-player')), findsNothing);
    expect(find.byKey(const ValueKey('bet-zone-banker')), findsNothing);
    expect(find.byKey(const ValueKey('bet-zone-playerPair')), findsNothing);
    expect(find.byKey(const ValueKey('bet-zone-bankerPair')), findsNothing);
    expect(find.text('闲对'), findsNothing);
    expect(find.text('庄对'), findsNothing);
    expect(harness.watcher.activeDeskId, 6);
    expect(harness.watchDeskId, 6);
  });

  testWidgets('a valid LONGHU result updates the assembled page once', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 6);

    harness.socket.trigger('desk:6:updateResult', {
      'round_id': 2,
      'result': 'tiger',
      'userNetAmounts': {'42': 0},
    });
    await tester.pump();

    expect(find.text('虎赢'), findsOneWidget);
    expect(_resultKeys(harness, 6), containsAll(['dragon', 'tiger']));

    harness.socket.trigger('desk:6:updateResult', {
      'round_id': 2,
      'result': 'tiger',
      'userNetAmounts': {'42': 0},
    });
    await tester.pump();
    expect(
      _roundResults(harness, 6).where((item) => item['round_id'] == 2).length,
      1,
    );
    await flushDetailSettlement(tester);
  });

  testWidgets('a Baccarat result key is ignored on a loaded LONGHU desk', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 6);

    harness.socket.trigger('desk:6:updateResult', {
      'round_id': 2,
      'result': 'banker',
    });
    await tester.pump();

    expect(find.text('庄赢'), findsNothing);
    expect(find.text('虎赢'), findsNothing);
    expect(_resultKeys(harness, 6), isNot(contains('banker')));
  });

  testWidgets('LONGHU dealt cards appear on the assembled overlay', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 6);

    harness.socket.trigger('desk:6:dealCard', {'dragon': 'S1', 'tiger': 'H2'});
    await tester.pump();
    await tester.pump(cardRevealDelay);
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byKey(const ValueKey('card-dragon')), findsOneWidget);
    expect(find.byKey(const ValueKey('card-tiger')), findsOneWidget);
    expect(find.byKey(const ValueKey('card-p1')), findsNothing);
    expect(find.byKey(const ValueKey('baccarat-card-tray')), findsNothing);
  });

  testWidgets('Baccarat dealt cards stay hidden on a LONGHU desk', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 6);

    harness.socket.trigger('desk:6:dealCard', {
      'cards': {
        'player': {'p1': 'S2', 'p2': 'H3'},
        'banker': {'b1': 'D4', 'b2': 'C5'},
      },
    });
    await tester.pump();
    await tester.pump(cardRevealDelay);

    expect(find.byKey(const ValueKey('card-p1')), findsNothing);
    expect(find.byKey(const ValueKey('card-dragon')), findsNothing);
  });

  testWidgets('in-page Baccarat to LONGHU switch changes board after load', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4);
    final connectCalls = harness.socket.connectCalls;
    expect(find.byKey(const ValueKey('bet-zone-banker')), findsOneWidget);

    harness.client.holdResultsDeskId = 6;
    harness.client.holdResults = Completer<void>();
    await tester.tap(find.byTooltip('切换台桌'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.byKey(const ValueKey('desk-tab-龙虎')));
    await tester.pump();
    await tester.tap(find.text('L1'));
    await tester.pump();

    expect(find.text('A1'), findsOneWidget);
    expect(find.byKey(const ValueKey('bet-zone-banker')), findsOneWidget);
    expect(find.byKey(const ValueKey('bet-zone-dragon')), findsNothing);
    expect(harness.watcher.activeDeskId, 4);
    expect(harness.watchDeskId, 4);
    expect(harness.router!.state.uri.path, '/lobby/desk/4');

    harness.client.holdResults!.complete();
    await settleDetailPumps(tester);

    expect(find.text('L1'), findsOneWidget);
    expect(find.byKey(const ValueKey('bet-zone-dragon')), findsOneWidget);
    expect(find.byKey(const ValueKey('bet-zone-banker')), findsNothing);
    expect(harness.watcher.activeDeskId, 6);
    expect(harness.watchDeskId, 6);
    expect(harness.router!.state.uri.path, '/lobby/desk/4');
    expect(harness.socket.connectCalls, connectCalls);
    expect(find.byType(BaccaratBettingPanel), findsOneWidget);
  });

  testWidgets('in-page LONGHU to Baccarat switch changes board after load', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 6);
    expect(find.byKey(const ValueKey('bet-zone-dragon')), findsOneWidget);

    await switchDetailDesk(tester, 'A1', tab: '百家乐');

    expect(find.text('A1'), findsOneWidget);
    expect(find.byKey(const ValueKey('bet-zone-banker')), findsOneWidget);
    expect(find.byKey(const ValueKey('bet-zone-dragon')), findsNothing);
    expect(harness.watcher.activeDeskId, 4);
    expect(harness.watchDeskId, 4);
    expect(harness.router!.state.uri.path, '/lobby/desk/6');
    expect(harness.socket.connectCalls, 1);
  });

  testWidgets('failed Baccarat to LONGHU switch keeps the Baccarat desk', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4);
    harness.client.failDeskIds.add(6);

    await switchDetailDesk(tester, 'L1', tab: '龙虎');

    expect(find.text('A1'), findsOneWidget);
    expect(find.byKey(const ValueKey('bet-zone-banker')), findsOneWidget);
    expect(find.byKey(const ValueKey('bet-zone-dragon')), findsNothing);
    expect(harness.watcher.activeDeskId, 4);
    expect(harness.watchDeskId, 4);
    expect(harness.router!.state.uri.path, '/lobby/desk/4');
  });

  testWidgets('failed LONGHU to Baccarat switch keeps the LONGHU desk', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 6);
    harness.client.failDeskIds.add(4);

    await switchDetailDesk(tester, 'A1', tab: '百家乐');

    expect(find.text('L1'), findsOneWidget);
    expect(find.byKey(const ValueKey('bet-zone-dragon')), findsOneWidget);
    expect(find.byKey(const ValueKey('bet-zone-banker')), findsNothing);
    expect(harness.watcher.activeDeskId, 6);
    expect(harness.watchDeskId, 6);
    expect(harness.router!.state.uri.path, '/lobby/desk/6');
  });

  testWidgets('assembled Detail defaults to the full-table camera', (
    tester,
  ) async {
    final harness = await openDetailChar(
      tester,
      deskId: 4,
      includeCameras: true,
    );
    tester.takeException();

    expect(find.byTooltip('切换画面'), findsOneWidget);
    expect(_cameraIdentity(tester), contains('desk4-full'));
    expect(
      tester.widget<CameraSurface>(find.byType(CameraSurface)).fit,
      BoxFit.cover,
    );
    final videoRect = tester.getRect(
      find.byKey(const ValueKey('detail-portrait-video')),
    );
    expect(videoRect.width, closeTo(390, 1));
    expect(videoRect.height, greaterThan(180));
    final surfaceRect = tester.getRect(find.byType(CameraSurface));
    expect(surfaceRect.width, closeTo(videoRect.width, 1));
    expect(surfaceRect.height, closeTo(videoRect.height, 1));

    await tester.tap(find.byTooltip('切换画面'));
    await tester.pump();
    expect(find.text('全景1'), findsOneWidget);
    expect(find.text('全景2'), findsOneWidget);
    expect(find.text('全台'), findsOneWidget);
    expect(find.text('全屏'), findsOneWidget);
    expect(find.text('牌面'), findsNothing);

    await tester.tap(find.text('全景1'));
    await tester.pump();
    tester.takeException();
    expect(_cameraIdentity(tester), contains('hall-1'));
    expect(
      tester.widget<CameraSurface>(find.byType(CameraSurface)).fit,
      BoxFit.cover,
    );
    expect(
      find.text('全景1'),
      findsOneWidget,
      reason: 'Selecting a non-fullscreen camera currently leaves the option row open.',
    );

    await tester.tap(find.text('全屏'));
    await tester.pump();
    tester.takeException();
    expect(find.text('全景1'), findsNothing);
    expect(
      tester
          .widget<BaccaratVideoPanel>(find.byType(BaccaratVideoPanel))
          .landscape,
      isTrue,
    );
    await tester.binding.handlePopRoute();
    await tester.pump();
    tester.takeException();
    expect(
      find.byKey(const ValueKey('detail-portrait-betting')),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('切换画面'));
    await tester.pump();
    await tester.tap(find.text('全景1'));
    await tester.pump();
    tester.takeException();
    expect(_cameraIdentity(tester), contains('hall-1'));

    await switchDetailDesk(tester, 'A2');
    tester.takeException();
    expect(find.text('A2'), findsOneWidget);
    expect(find.text('全景1'), findsNothing);
    expect(_cameraIdentity(tester), contains('desk5-full'));

    harness.client.failDeskIds.add(5);
  });

  testWidgets('failed table switch keeps the previously selected camera', (
    tester,
  ) async {
    final harness = await openDetailChar(
      tester,
      deskId: 4,
      includeCameras: true,
    );
    tester.takeException();

    await tester.tap(find.byTooltip('切换画面'));
    await tester.pump();
    await tester.tap(find.text('全景1'));
    await tester.pump();
    tester.takeException();
    expect(_cameraIdentity(tester), contains('hall-1'));

    harness.client.failDeskIds.add(5);
    await switchDetailDesk(tester, 'A2');
    tester.takeException();

    expect(find.text('A1'), findsOneWidget);
    expect(_cameraIdentity(tester), contains('hall-1'));
  });

  testWidgets('landscape video back exits landscape before leaving Detail', (
    tester,
  ) async {
    await openDetailChar(tester, deskId: 4, includeCameras: true);
    tester.takeException();

    await tester.tap(find.byTooltip('切换画面'));
    await tester.pump();
    await tester.tap(find.text('全屏'));
    await tester.pump();
    tester.takeException();

    expect(find.byKey(const ValueKey('video-landscape-tap')), findsWidgets);
    expect(find.byKey(const ValueKey('detail-portrait-betting')), findsNothing);
    expect(
      tester
          .widget<BaccaratVideoPanel>(find.byType(BaccaratVideoPanel))
          .landscape,
      isTrue,
    );
    expect(
      tester.widget<CameraSurface>(find.byType(CameraSurface)).fit,
      BoxFit.cover,
    );

    await tester.binding.handlePopRoute();
    await tester.pump();
    tester.takeException();

    expect(
      find.byKey(const ValueKey('detail-portrait-betting')),
      findsOneWidget,
    );
    expect(find.text('A1'), findsOneWidget);
    expect(find.text('Lobby'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('video-rail-back')));
    await settleDetailPumps(tester);
    expect(find.text('Lobby'), findsOneWidget);
  });

  testWidgets('disposing landscape Detail does not throw', (tester) async {
    await openDetailChar(tester, deskId: 4, includeCameras: true);
    tester.takeException();
    await tester.tap(find.byTooltip('切换画面'));
    await tester.pump();
    await tester.tap(find.text('全屏'));
    await tester.pump();
    tester.takeException();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(Duration.zero);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'unmounting Detail during the initial held load does not publish ownership',
    (tester) async {
      final harness = await openDetailChar(
        tester,
        deskId: 4,
        holdInitialLoad: true,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      harness.client.holdDesks!.complete();
      await settleDetailPumps(tester);
      await tester.pump(Duration.zero);

      expect(tester.takeException(), isNull);
      expect(harness.watcher.activeDeskId, isNull);
      expect(harness.watchDeskId, isNull);
      expect(harness.client.rooms, isNot(contains('4')));
      expect(harness.client.rooms.every((room) => room == 'home'), isTrue);
      expect(find.text('A1'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    },
  );

  testWidgets(
    'unmounting Detail during a held table switch does not publish the destination',
    (tester) async {
      final harness = await openDetailChar(tester, deskId: 4);
      expect(harness.watcher.activeDeskId, 4);

      harness.client.holdResultsDeskId = 5;
      harness.client.holdResults = Completer<void>();
      await tester.tap(find.byTooltip('切换台桌'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('A2'));
      await tester.pump();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      harness.client.holdResults!.complete();
      await settleDetailPumps(tester);
      await tester.pump(Duration.zero);

      expect(tester.takeException(), isNull);
      expect(harness.watcher.activeDeskId, isNull);
      expect(harness.watchDeskId, isNull);
      expect(harness.client.rooms, isNot(contains('5')));
    },
  );

  testWidgets('Detail HTTP 401 exits through the authenticated session host', (
    tester,
  ) async {
    final harness = await openDetailChar(
      tester,
      deskId: 4,
      useHost: true,
      holdInitialLoad: true,
    );
    harness.client.unauthorizedDesks = true;
    harness.client.holdDesks!.complete();
    await settleDetailPumps(tester);

    expect(find.text('Login'), findsOneWidget);
    expect(find.byType(BaccaratBettingPanel), findsNothing);
    expect(harness.watcher.sessionActive, isFalse);
    expect(harness.client.logoutCalls, 1);
    expect(harness.client.rooms.where((room) => room != 'home'), isEmpty);
  });

  testWidgets(
    'Detail SESSION_SUPERSEDED exits once through the authenticated session host',
    (tester) async {
      final harness = await openDetailChar(
        tester,
        deskId: 4,
        useHost: true,
        holdInitialLoad: true,
      );
      harness.client.supersededDesks = true;
      harness.client.holdDesks!.complete();
      await settleDetailPumps(tester);

      expect(find.text('Login'), findsOneWidget);
      expect(harness.watcher.sessionActive, isFalse);
      expect(harness.client.logoutCalls, 1);
    },
  );

  testWidgets('duplicate Detail HTTP 401 responses produce one session exit', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4, useHost: true);
    expect(find.text('A1'), findsOneWidget);

    harness.client.unauthorizedDesks = true;
    harness.socket.trigger('desk:4:updateStatus', 'betting');
    harness.socket.trigger('desk:4:updateStatus', 'betting');
    await settleDetailPumps(tester);

    expect(find.text('Login'), findsOneWidget);
    expect(harness.client.logoutCalls, 1);
    expect(harness.watcher.sessionActive, isFalse);
  });

  testWidgets(
    'a stale Detail 401 from an older session does not end a newer session',
    (tester) async {
      final harness = await openDetailChar(
        tester,
        deskId: 4,
        holdInitialLoad: true,
      );
      final staleGeneration = harness.container
          .read(authServiceProvider)
          .sessionGeneration;

      await harness.container
          .read(authServiceProvider)
          .logout(waitForRemote: false, sessionGeneration: staleGeneration);
      harness.container.read(authServiceProvider).beginAuthenticatedSession();
      harness.container
          .read(noBetAutoLogoutWatcherProvider.notifier)
          .startSession(token: 'member-jwt', memberUserId: 99);
      harness.client.unauthorizedDesks = true;
      harness.client.holdDesks!.complete();
      await settleDetailPumps(tester);

      expect(harness.watcher.sessionActive, isTrue);
      expect(
        harness.container.read(authServiceProvider).sessionGeneration,
        isNot(staleGeneration),
      );
      expect(find.text('Login'), findsNothing);
    },
  );

  testWidgets(
    'socket callbacks after logout are characterized while Detail may still be mounted',
    (tester) async {
      final harness = await openDetailChar(tester, deskId: 4, useHost: true);
      expect(find.text('A1'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('baccarat-balance-row')),
        findsOneWidget,
      );
      final balanceBefore = tester
          .widget<BaccaratBettingPanel>(find.byType(BaccaratBettingPanel))
          .balance;

      harness.socket.trigger('desk:4:updateStatus', 'dealing');
      await tester.pump();
      expect(find.text('停止'), findsWidgets);

      await AuthenticatedSessionHost.requestExit(
        tester.element(find.byType(AuthenticatedSessionHost)),
        reason: SessionExitReason.manual,
        waitForRemote: false,
      );
      final detailMountedAfterLogout = find.text('A1').evaluate().isNotEmpty;
      expect(harness.socket.connected, isFalse);

      harness.socket.trigger('desk:4:updateStatus', 'betting');
      harness.socket.trigger('desk:4:updateTimer', 11);
      harness.socket.trigger('desk:4:updateResult', {
        'round_id': 2,
        'result': 'player',
        'userNetAmounts': {'42': 10},
      });
      harness.socket.trigger('member_balance:change', {
        'userId': 42,
        'balance': 1500,
      });
      await tester.pump();

      expect(harness.socket.connected, isFalse);
      // Host exit detaches and disposes the shared socket, so later fake
      // triggers do not reach Detail even if the page is still mounted.
      expect(find.text('11'), findsNothing);
      expect(find.text('闲赢'), findsNothing);
      if (detailMountedAfterLogout &&
          find.byType(BaccaratBettingPanel).evaluate().isNotEmpty) {
        expect(
          tester
              .widget<BaccaratBettingPanel>(find.byType(BaccaratBettingPanel))
              .balance,
          balanceBefore,
        );
        expect(find.text('停止'), findsWidgets);
      }

      await settleDetailPumps(tester);
      expect(find.text('Login'), findsOneWidget);
      expect(harness.watcher.sessionActive, isFalse);
    },
  );

  testWidgets(
    'socket result is synchronized into preload roadmap history once',
    (tester) async {
      final harness = await openDetailChar(tester, deskId: 4);
      expect(_resultKeys(harness, 4), ['banker']);

      harness.socket.trigger('desk:4:updateResult', {
        'round_id': 2,
        'result': 'player',
        'userNetAmounts': {'42': 20},
      });
      await tester.pump();

      expect(find.text('闲赢'), findsOneWidget);
      expect(_resultKeys(harness, 4), containsAll(['banker', 'player']));

      harness.socket.trigger('desk:4:updateResult', {
        'round_id': 2,
        'result': 'player',
        'userNetAmounts': {'42': 20},
      });
      await tester.pump();
      expect(
        _roundResults(harness, 4).where((item) => item['round_id'] == 2).length,
        1,
      );
      await flushDetailSettlement(tester);
    },
  );

  testWidgets(
    'reconnect during an in-flight table switch keeps the current desk',
    (tester) async {
      final harness = await openDetailChar(tester, deskId: 4, useHost: true);
      harness.client.holdResultsDeskId = 5;
      harness.client.holdResults = Completer<void>();

      await tester.tap(find.byTooltip('切换台桌'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('A2'));
      await tester.pump();

      harness.network.setAvailability(NetworkAvailability.offline);
      await tester.pump();
      harness.network.setAvailability(NetworkAvailability.online);
      await tester.pump();
      await tester.pump();

      harness.client.holdResults!.complete();
      await settleDetailPumps(tester);

      expect(find.text('A1'), findsOneWidget);
      expect(harness.watcher.activeDeskId, 4);
      expect(harness.watchDeskId, 4);
      expect(harness.socket.connected, isTrue);
    },
  );

  testWidgets(
    'resume during an in-flight table switch keeps the current desk',
    (tester) async {
      final harness = await openDetailChar(tester, deskId: 4, useHost: true);
      harness.client.holdResultsDeskId = 5;
      harness.client.holdResults = Completer<void>();

      await tester.tap(find.byTooltip('切换台桌'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('A2'));
      await tester.pump();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();

      harness.client.holdResults!.complete();
      await settleDetailPumps(tester);

      expect(find.text('A1'), findsOneWidget);
      expect(harness.watcher.activeDeskId, 4);
      expect(harness.watchDeskId, 4);
    },
  );

  testWidgets('Detail network recovery restores the loaded desk room', (
    tester,
  ) async {
    final harness = await openDetailChar(tester, deskId: 4, useHost: true);
    expect(harness.watcher.activeDeskId, 4);
    harness.client.rooms.clear();

    harness.network.setAvailability(NetworkAvailability.offline);
    await tester.pump();
    harness.network.setAvailability(NetworkAvailability.online);
    await settleDetailPumps(tester);

    expect(harness.client.rooms, contains('4'));
    expect(harness.watcher.activeDeskId, 4);
    expect(find.text('A1'), findsOneWidget);
  });

  testWidgets('active betting countdown decreases correctly', (tester) async {
    final harness = await _openLiveClockDetail(tester);
    expect(_headerRemaining(tester), 15);
    expect(find.byKey(const ValueKey('video-countdown')), findsOneWidget);

    await tickDetailClock(tester, harness, seconds: 2);

    expect(_headerRemaining(tester), 13);
    expect(find.text('13'), findsWidgets);
  });

  testWidgets('other desks maintain independent countdowns', (tester) async {
    final harness = await _openLiveClockDetail(tester);
    await openDetailTableDrawer(tester);

    expect(_deskProgress(tester, 4), closeTo(15 / 20, 0.001));
    expect(_deskProgress(tester, 5), closeTo(10 / 20, 0.001));

    await tickDetailClock(tester, harness, seconds: 2);
    await tester.pump(const Duration(milliseconds: 950));

    expect(_headerRemaining(tester), 13);
    expect(_deskProgress(tester, 4), closeTo(13 / 20, 0.001));
    expect(_deskProgress(tester, 5), closeTo(8 / 20, 0.001));
  });

  testWidgets('drawer progress updates while open', (tester) async {
    final harness = await _openLiveClockDetail(tester);
    await openDetailTableDrawer(tester);
    final before = _deskProgress(tester, 5);

    await tickDetailClock(tester, harness);
    await tester.pump(const Duration(milliseconds: 950));

    expect(before, closeTo(10 / 20, 0.001));
    expect(_deskProgress(tester, 5), closeTo(9 / 20, 0.001));
  });

  testWidgets('closing and reopening the drawer reflects elapsed time', (
    tester,
  ) async {
    final harness = await _openLiveClockDetail(tester);
    await openDetailTableDrawer(tester);
    expect(_deskProgress(tester, 5), closeTo(10 / 20, 0.001));

    await closeDetailTableDrawer(tester);
    expect(find.byKey(const ValueKey('table-switch-panel')), findsNothing);

    await tickDetailClock(tester, harness, seconds: 3);
    expect(_headerRemaining(tester), 12);

    await openDetailTableDrawer(tester);
    expect(_deskProgress(tester, 4), closeTo(12 / 20, 0.001));
    expect(_deskProgress(tester, 5), closeTo(7 / 20, 0.001));
  });

  testWidgets('opening the drawer does not create a duplicate ticker', (
    tester,
  ) async {
    final harness = await _openLiveClockDetail(tester);
    await openDetailTableDrawer(tester);

    await tickDetailClock(tester, harness);
    await tester.pump(const Duration(milliseconds: 950));

    expect(_headerRemaining(tester), 14);
    expect(_deskProgress(tester, 4), closeTo(14 / 20, 0.001));
  });

  testWidgets('other-desk timer and status updates apply while the drawer is open', (
    tester,
  ) async {
    final harness = await _openLiveClockDetail(tester);
    await openDetailTableDrawer(tester);

    harness.emitDeskTimer(5, 6);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 950));
    expect(_deskProgress(tester, 5), closeTo(6 / 20, 0.001));
    expect(_headerRemaining(tester), 15);

    harness.emitDeskStatus(5, 'dealing');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 950));
    expect(_deskProgress(tester, 5), 0);
    expect(_headerRemaining(tester), 15);
  });

  testWidgets('other-desk updates while the drawer is closed remain available', (
    tester,
  ) async {
    final harness = await _openLiveClockDetail(tester);

    harness.emitDeskStatus(5, 'betting');
    harness.emitDeskTimer(5, 4);
    await tester.pump();
    expect(find.byKey(const ValueKey('table-switch-panel')), findsNothing);
    expect(_headerRemaining(tester), 15);

    await openDetailTableDrawer(tester);
    expect(_deskProgress(tester, 5), closeTo(4 / 20, 0.001));
  });

  testWidgets('switching desks preserves the previous desk clock', (
    tester,
  ) async {
    final harness = await _openLiveClockDetail(tester);
    await tickDetailClock(tester, harness, seconds: 3);
    expect(_headerRemaining(tester), 12);

    await switchDetailDesk(tester, 'A2');
    expect(find.text('A2'), findsOneWidget);
    expect(_headerRemaining(tester), 10);

    await openDetailTableDrawer(tester);
    expect(_deskProgress(tester, 4), closeTo(12 / 20, 0.001));
    expect(_deskProgress(tester, 5), closeTo(10 / 20, 0.001));
  });

  testWidgets('new active desk uses its correct HTTP countdown', (tester) async {
    await _openLiveClockDetail(tester);
    expect(_headerRemaining(tester), 15);

    await switchDetailDesk(tester, 'A2');

    expect(find.text('A2'), findsOneWidget);
    expect(_headerRemaining(tester), 10);
    expect(
      tester.widget<BaccaratVideoPanel>(find.byType(BaccaratVideoPanel)).status,
      'betting',
    );
  });

  testWidgets('rapid desk switching does not apply stale HTTP responses', (
    tester,
  ) async {
    final harness = await _openLiveClockDetail(tester);
    harness.client.clocks[5] = harness.client.clocks[5]!.copyWith(
      remainingSeconds: 8,
    );
    harness.client.holdStatusDeskId = 5;
    harness.client.holdStatus = Completer<void>();

    await tester.tap(find.byTooltip('切换台桌'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text('A2'));
    await tester.pump();
    for (var i = 0; i < 20 && !harness.client.statusHoldEntered; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(harness.client.statusHoldEntered, isTrue);

    expect(find.text('A1'), findsOneWidget);
    expect(_headerRemaining(tester), 15);

    harness.network.setAvailability(NetworkAvailability.offline);
    await tester.pump();
    harness.network.setAvailability(NetworkAvailability.online);
    await tester.pump();

    harness.client.clocks[5] = harness.client.clocks[5]!.copyWith(
      remainingSeconds: 3,
    );
    harness.client.holdStatus!.complete();
    await settleDetailPumps(tester);

    expect(find.text('A1'), findsOneWidget);
    expect(harness.watcher.activeDeskId, 4);
    expect(_headerRemaining(tester), 15);
    expect(find.text('A2'), findsNothing);
    expect(find.byKey(const ValueKey('desk-switch-message')), findsNothing);

    await switchDetailDesk(tester, 'A2');
    expect(find.text('A2'), findsOneWidget);
    expect(_headerRemaining(tester), 3);
  });

  testWidgets('offline state and recovery with the drawer open', (tester) async {
    final harness = await _openLiveClockDetail(tester);
    await openDetailTableDrawer(tester);
    expect(_headerRemaining(tester), 15);
    expect(_deskProgress(tester, 5), closeTo(10 / 20, 0.001));

    harness.network.setAvailability(NetworkAvailability.offline);
    await tester.pump();
    harness.emitDeskTimer(4, 9);
    harness.emitDeskTimer(5, 2);
    await tickDetailClock(tester, harness, seconds: 3);

    expect(_headerRemaining(tester), 15);
    final offlineA2Progress = _deskProgress(tester, 5);

    harness.client.clocks[4] = harness.client.clocks[4]!.copyWith(
      remainingSeconds: 7,
    );
    harness.client.clocks[5] = harness.client.clocks[5]!.copyWith(
      remainingSeconds: 5,
    );
    harness.network.setAvailability(NetworkAvailability.online);
    await settleDetailPumps(tester);
    await tester.pump(const Duration(milliseconds: 950));

    expect(_headerRemaining(tester), 7);
    expect(find.byKey(const ValueKey('table-switch-panel')), findsOneWidget);
    expect(
      _deskProgress(tester, 5),
      closeTo(5 / 20, 0.001),
      reason:
          'After recovery A2 HTTP remaining is 5. offline progress was $offlineA2Progress.',
    );
  });

  testWidgets('pause and resume with live countdowns', (tester) async {
    final harness = await _openLiveClockDetail(tester);
    expect(_headerRemaining(tester), 15);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    harness.clock!.elapsed += const Duration(seconds: 3);
    await tester.pump(const Duration(seconds: 3));
    expect(_headerRemaining(tester), 15);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await settleDetailPumps(tester);

    // Same-round HTTP resync keeps the lower remaining derived from elapsed time.
    expect(_headerRemaining(tester), 12);
  });

  testWidgets('logout and disposal with active countdowns', (tester) async {
    final harness = await _openLiveClockDetail(tester, useHost: true);
    expect(_headerRemaining(tester), 15);
    await openDetailTableDrawer(tester);

    await AuthenticatedSessionHost.requestExit(
      tester.element(find.byType(AuthenticatedSessionHost)),
      reason: SessionExitReason.manual,
      waitForRemote: false,
    );
    await settleDetailPumps(tester);

    expect(find.text('Login'), findsOneWidget);
    expect(harness.watcher.sessionActive, isFalse);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tickDetailClockAllowingMissingClock(tester, harness);
    expect(tester.takeException(), isNull);
  });

  testWidgets('other-desk timer arriving before status or HTTP initialization', (
    tester,
  ) async {
    final harness = await _openLiveClockDetail(tester);
    harness.emitDeskTimer(5, 17);
    await tester.pump();

    await openDetailTableDrawer(tester);
    final progress = _deskProgress(tester, 5);
    expect(progress, closeTo(17 / 20, 0.001));
    expect(_headerRemaining(tester), 15);
  });

  testWidgets(
    'buffered A1 timer during a switch to A2 must not change the A2 countdown',
    (tester) async {
      final harness = await _openLiveClockDetail(tester);
      expect(_headerRemaining(tester), 15);

      harness.client.holdResultsDeskId = 5;
      harness.client.holdResults = Completer<void>();
      await tester.tap(find.byTooltip('切换台桌'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('A2'));
      await tester.pump();
      for (var i = 0; i < 20 && !harness.client.resultsHoldEntered; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(harness.client.resultsHoldEntered, isTrue);
      expect(find.text('A1'), findsOneWidget);
      expect(_headerRemaining(tester), 15);
      harness.emitDeskTimer(4, 3);
      await tester.pump();
      final remainingDuringHold = _headerRemaining(tester);
      expect(remainingDuringHold, 15);

      harness.client.holdResults!.complete();
      await settleDetailPumps(tester);

      expect(find.text('A2'), findsOneWidget);
      final a2Remaining = _headerRemaining(tester);
      expect(
        a2Remaining,
        10,
        reason:
            'A2 HTTP remaining is 10. During hold A1 showed $remainingDuringHold. A buffered A1 timer of 3 must not become the A2 countdown.',
      );
      expect(a2Remaining, isNot(3));

      await openDetailTableDrawer(tester);
      await tester.pump(const Duration(milliseconds: 950));
      expect(_deskProgress(tester, 4), closeTo(3 / 20, 0.001));
      expect(_deskProgress(tester, 5), closeTo(10 / 20, 0.001));
    },
  );

  testWidgets(
    'buffered A1 dealing status during a switch to A2 must not change A2 betting',
    (tester) async {
      final harness = await _openLiveClockDetail(tester);
      await _beginHeldSwitchToA2(tester, harness);
      expect(_headerRemaining(tester), 15);

      harness.emitDeskStatus(4, 'dealing');
      await tester.pump();
      expect(_headerRemaining(tester), 15);
      expect(_headerStatus(tester), 'betting');

      harness.client.holdResults!.complete();
      await settleDetailPumps(tester);

      expect(find.text('A2'), findsOneWidget);
      expect(_headerStatus(tester), 'betting');
      expect(_headerRemaining(tester), 10);

      await openDetailTableDrawer(tester);
      await tester.pump(const Duration(milliseconds: 950));
      expect(_deskProgress(tester, 4), 0);
      expect(_deskProgress(tester, 5), closeTo(10 / 20, 0.001));
    },
  );

  testWidgets(
    'buffered A1 timer higher than A2 HTTP remaining must not become the A2 clock',
    (tester) async {
      final harness = await _openLiveClockDetail(tester);
      await _beginHeldSwitchToA2(tester, harness);

      harness.emitDeskTimer(4, 17);
      await tester.pump();
      expect(_headerRemaining(tester), 15);

      harness.client.holdResults!.complete();
      await settleDetailPumps(tester);

      expect(find.text('A2'), findsOneWidget);
      expect(_headerRemaining(tester), 10);
      expect(_headerStatus(tester), 'betting');

      await openDetailTableDrawer(tester);
      await tester.pump(const Duration(milliseconds: 950));
      // Same-round panel sync keeps A1's lower remaining of 15. The A2
      // clock staying at 10 is required; buffer identity is asserted in
      // detail_sync_buffer_test.dart because header min would hide a 17
      // misapplied onto A2.
      expect(_deskProgress(tester, 4), closeTo(15 / 20, 0.001));
      expect(_deskProgress(tester, 5), closeTo(10 / 20, 0.001));
    },
  );

  testWidgets(
    'destination A2 events during a held switch stay off the A1 clock',
    (tester) async {
      final harness = await _openLiveClockDetail(tester);
      await _beginHeldSwitchToA2(tester, harness);

      // Destination events are not buffered during the switch. `_deskId` is
      // still A1, so A2 updates take the existing panel-clock path.
      harness.emitDeskTimer(5, 8);
      await tester.pump();
      expect(find.text('A1'), findsOneWidget);
      expect(_headerRemaining(tester), 15);

      harness.client.holdResults!.complete();
      await settleDetailPumps(tester);

      expect(find.text('A2'), findsOneWidget);
      expect(_headerStatus(tester), 'betting');
      // A2 HTTP remaining is 10. Same-round sync keeps the panel remaining 8.
      expect(_headerRemaining(tester), 8);

      harness.emitDeskTimer(5, 7);
      await tester.pump();
      expect(_headerRemaining(tester), 7);

      harness.emitDeskTimer(4, 3);
      await tester.pump();
      expect(_headerRemaining(tester), 7);
      expect(_headerStatus(tester), 'betting');
    },
  );

  testWidgets(
    'recovery supersedes an in-flight switch and clears the switching overlay',
    (tester) async {
      final harness = await _openLiveClockDetail(
        tester,
        deskClocks: _parallelClockDesks,
      );
      harness.client.holdStatusDeskId = 5;
      harness.client.holdStatus = Completer<void>();

      await tester.tap(find.byTooltip('切换台桌'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('A2'));
      await tester.pump();
      for (var i = 0; i < 20 && !harness.client.statusHoldEntered; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(harness.client.statusHoldEntered, isTrue);
      expect(find.byKey(const ValueKey('desk-switch-message')), findsOneWidget);

      harness.network.setAvailability(NetworkAvailability.offline);
      await tester.pump();
      harness.network.setAvailability(NetworkAvailability.online);
      await tester.pump();

      harness.client.clocks[5] = harness.client.clocks[5]!.copyWith(
        remainingSeconds: 3,
      );
      harness.client.holdStatus!.complete();
      await settleDetailPumps(tester);

      expect(find.text('A1'), findsOneWidget);
      expect(harness.watcher.activeDeskId, 4);
      expect(_headerRemaining(tester), 15);
      expect(find.byKey(const ValueKey('desk-switch-message')), findsNothing);

      await openDetailTableDrawer(tester);
      expect(find.byKey(const ValueKey('table-switch-panel')), findsOneWidget);
      await tester.tap(find.text('A3'));
      await settleDetailPumps(tester);
      expect(find.text('A3'), findsOneWidget);
      expect(_headerRemaining(tester), 4);
    },
  );

  testWidgets(
    'an older switch completion cannot clear a newer switch overlay',
    (tester) async {
      final harness = await _openLiveClockDetail(
        tester,
        deskClocks: _parallelClockDesks,
      );
      final staleA2Hold = Completer<void>();
      harness.client.holdResultsDeskId = 5;
      harness.client.holdResults = staleA2Hold;
      await tester.tap(find.byTooltip('切换台桌'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('A2'));
      await tester.pump();
      for (var i = 0; i < 20 && !harness.client.resultsHoldEntered; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(harness.client.resultsHoldEntered, isTrue);

      harness.network.setAvailability(NetworkAvailability.offline);
      await tester.pump();
      harness.network.setAvailability(NetworkAvailability.online);
      await settleDetailPumps(tester);

      expect(find.text('A1'), findsOneWidget);
      expect(find.byKey(const ValueKey('desk-switch-message')), findsNothing);

      final heldA3 = Completer<void>();
      harness.client.holdResultsDeskId = 7;
      harness.client.holdResults = heldA3;
      harness.client.resultsHoldEntered = false;
      await tester.tap(find.byTooltip('切换台桌'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('A3'));
      await tester.pump();
      for (var i = 0; i < 20 && !harness.client.resultsHoldEntered; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(harness.client.resultsHoldEntered, isTrue);
      expect(find.byKey(const ValueKey('desk-switch-message')), findsOneWidget);

      staleA2Hold.complete();
      await settleDetailPumps(tester);
      expect(find.byKey(const ValueKey('desk-switch-message')), findsOneWidget);
      expect(find.text('A1'), findsOneWidget);

      heldA3.complete();
      await settleDetailPumps(tester);
      expect(find.text('A3'), findsOneWidget);
      expect(find.byKey(const ValueKey('desk-switch-message')), findsNothing);
    },
  );

  testWidgets('logout and disposal during a held switch do not throw', (
    tester,
  ) async {
    final harness = await _openLiveClockDetail(
      tester,
      useHost: true,
      deskClocks: _parallelClockDesks,
    );
    await _beginHeldSwitchToA2(tester, harness);
    expect(find.byKey(const ValueKey('desk-switch-message')), findsOneWidget);

    await AuthenticatedSessionHost.requestExit(
      tester.element(find.byType(AuthenticatedSessionHost)),
      reason: SessionExitReason.manual,
      waitForRemote: false,
    );
    await settleDetailPumps(tester);
    harness.client.holdResults!.complete();
    await settleDetailPumps(tester);

    expect(find.text('Login'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'buffered A1 pool during a switch must not change A2 pool totals',
    (tester) async {
      final clocks = <int, DetailCharDeskClock>{
        4: const DetailCharDeskClock(
          status: 'betting',
          remainingSeconds: 15,
          sessionId: 90,
          roundId: 2,
        ),
        5: const DetailCharDeskClock(
          status: 'betting',
          remainingSeconds: 10,
          sessionId: 91,
          roundId: 2,
        ),
      };
      final harness = await _openLiveClockDetail(tester, deskClocks: clocks);
      harness.client.poolTotalsByRound[2] = const {'banker': 20};
      await _beginHeldSwitchToA2(tester, harness);

      harness.emitDeskPool(4, roundId: 2, totals: const {'banker': 777});
      await tester.pump();
      expect(_poolBanker(tester), isNot(777));

      harness.client.holdResults!.complete();
      await settleDetailPumps(tester);

      expect(find.text('A2'), findsOneWidget);
      expect(_poolBanker(tester), isNot(777));

      harness.emitDeskPool(5, roundId: 2, totals: const {'banker': 333});
      await tester.pump();
      expect(_poolBanker(tester), 333);
    },
  );

  testWidgets('same-desk reload still applies a matching pool update', (
    tester,
  ) async {
    final harness = await _openLiveClockDetail(tester);
    harness.emitDeskPool(4, roundId: 2, totals: const {'banker': 120});
    await tester.pump();
    expect(_poolBanker(tester), 120);

    harness.client.holdResultsDeskId = 4;
    harness.client.holdResults = Completer<void>();
    harness.emitDeskShoeFinished(4);
    await tester.pump();
    for (var i = 0; i < 20 && !harness.client.resultsHoldEntered; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(harness.client.resultsHoldEntered, isTrue);

    harness.emitDeskPool(4, roundId: 2, totals: const {'banker': 240});
    await tester.pump();
    harness.client.holdResults!.complete();
    await settleDetailPumps(tester);
    expect(_poolBanker(tester), 240);
  });

  testWidgets(
    'buffered A1 shoe-finished during a switch must not reload A2 as a new shoe',
    (tester) async {
      final harness = await _openLiveClockDetail(tester);
      await _beginHeldSwitchToA2(tester, harness);
      harness.emitDeskShoeFinished(4);
      await tester.pump();

      harness.client.holdResults!.complete();
      await settleDetailPumps(tester);
      expect(find.text('A2'), findsOneWidget);
      expect(_headerRemaining(tester), 10);

      harness.client.holdStatusDeskId = 5;
      harness.client.holdStatus = Completer<void>();
      harness.client.statusHoldEntered = false;
      harness.client.clocks[5] = harness.client.clocks[5]!.copyWith(
        remainingSeconds: 4,
      );
      await settleDetailPumps(tester);
      expect(
        harness.client.statusHoldEntered,
        isFalse,
        reason:
            'A buffered A1 shoe-finished must not start an A2 reload after the switch commits.',
      );
      expect(_headerRemaining(tester), 10);
    },
  );

  testWidgets('same-desk shoe-finished reloads the active desk', (tester) async {
    final harness = await _openLiveClockDetail(tester);
    expect(_headerRemaining(tester), 15);
    harness.client.clocks[4] = harness.client.clocks[4]!.copyWith(
      remainingSeconds: 9,
    );
    harness.emitDeskShoeFinished(4);
    await settleDetailPumps(tester);
    expect(find.text('A1'), findsOneWidget);
    expect(_headerRemaining(tester), 9);
  });

  testWidgets('A1 shoe-finished after switching to A2 does not reload A2', (
    tester,
  ) async {
    final harness = await _openLiveClockDetail(tester);
    await switchDetailDesk(tester, 'A2');
    expect(_headerRemaining(tester), 10);

    harness.client.clocks[5] = harness.client.clocks[5]!.copyWith(
      remainingSeconds: 4,
    );
    harness.emitDeskShoeFinished(4);
    await settleDetailPumps(tester);
    expect(find.text('A2'), findsOneWidget);
    expect(_headerRemaining(tester), 10);
  });

  testWidgets('A1 A2 and A3 keep independent clocks while switching', (
    tester,
  ) async {
    final harness = await _openLiveClockDetail(
      tester,
      deskClocks: _parallelClockDesks,
    );
    await openDetailTableDrawer(tester);
    expect(_deskProgress(tester, 4), closeTo(15 / 20, 0.001));
    expect(_deskProgress(tester, 5), closeTo(10 / 20, 0.001));
    expect(_deskProgress(tester, 7), closeTo(4 / 20, 0.001));

    await tickDetailClock(tester, harness, seconds: 2);
    await tester.pump(const Duration(milliseconds: 950));
    expect(_headerRemaining(tester), 13);
    expect(_deskProgress(tester, 5), closeTo(8 / 20, 0.001));
    expect(_deskProgress(tester, 7), closeTo(2 / 20, 0.001));

    harness.emitDeskTimer(7, 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 950));
    expect(_deskProgress(tester, 7), closeTo(1 / 20, 0.001));
    expect(_headerRemaining(tester), 13);

    await closeDetailTableDrawer(tester);
    await switchDetailDesk(tester, 'A2');
    expect(_headerRemaining(tester), 8);
    await openDetailTableDrawer(tester);
    expect(_deskProgress(tester, 4), closeTo(13 / 20, 0.001));
    expect(_deskProgress(tester, 7), closeTo(1 / 20, 0.001));
  });

  testWidgets(
    'active policy snapshot stays at the last accepted remaining after ticker ticks',
    (tester) async {
      final harness = await _openLiveClockDetail(
        tester,
        deskClocks: _isolationClockDesks,
      );
      final state = tester.state<GameTableDetailPageState>(
        find.byType(GameTableDetailPage),
      );
      expect(_headerRemaining(tester), 15);
      expect(state.debugActivePolicy.remainingSeconds, 15);
      expect(state.debugActivePolicy.status, 'betting');

      await tickDetailClock(tester, harness, seconds: 2);

      expect(_headerRemaining(tester), 13);
      expect(
        state.debugDeskCountdown(4)?.remainingAt(harness.clock!.elapsed),
        13,
      );
      expect(
        state.debugActivePolicy.remainingSeconds,
        15,
        reason:
            'Ticker ticks update displayed remaining through DeskCountdown.remainingAt. They must not rewrite the active DeskBettingClock snapshot.',
      );
    },
  );

  testWidgets(
    'A2 timer and status update only A2 and leave A1 policy and A3 unchanged',
    (tester) async {
      final harness = await _openLiveClockDetail(
        tester,
        deskClocks: _isolationClockDesks,
      );
      await openDetailTableDrawer(tester);
      final state = tester.state<GameTableDetailPageState>(
        find.byType(GameTableDetailPage),
      );
      expect(state.debugActivePolicy.remainingSeconds, 15);
      expect(_deskProgress(tester, 5), closeTo(10 / 20, 0.001));
      expect(_deskProgress(tester, 7), closeTo(6 / 20, 0.001));

      harness.emitDeskTimer(5, 6);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 950));
      expect(_deskProgress(tester, 5), closeTo(6 / 20, 0.001));
      expect(_headerRemaining(tester), 15);
      expect(state.debugActivePolicy.remainingSeconds, 15);
      expect(
        state.debugDeskCountdown(4)?.remainingAt(harness.clock!.elapsed),
        15,
      );
      expect(
        state.debugDeskCountdown(7)?.remainingAt(harness.clock!.elapsed),
        6,
      );

      harness.emitDeskStatus(5, 'dealing');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 950));
      expect(_deskProgress(tester, 5), 0);
      expect(_headerRemaining(tester), 15);
      expect(state.debugActivePolicy.remainingSeconds, 15);
      expect(state.debugActivePolicy.status, 'betting');
      expect(
        state.debugDeskCountdown(7)?.remainingAt(harness.clock!.elapsed),
        6,
      );
    },
  );

  testWidgets(
    'offline drawer remaining follows monotonic time while the header stays frozen',
    (tester) async {
      final harness = await _openLiveClockDetail(
        tester,
        deskClocks: _isolationClockDesks,
      );
      await openDetailTableDrawer(tester);
      expect(_headerRemaining(tester), 15);
      expect(_deskProgress(tester, 5), closeTo(10 / 20, 0.001));
      expect(_deskProgress(tester, 7), closeTo(6 / 20, 0.001));

      harness.network.setAvailability(NetworkAvailability.offline);
      await tester.pump();
      await tickDetailClock(tester, harness, seconds: 3);
      await tester.pump(const Duration(milliseconds: 950));

      expect(_headerRemaining(tester), 15);
      final state = tester.state<GameTableDetailPageState>(
        find.byType(GameTableDetailPage),
      );
      // Header remaining is the last ticker snapshot and stays frozen offline.
      // DeskCountdown.remainingAt still follows fake monotonic time.
      expect(
        state.debugDeskCountdown(5)?.remainingAt(harness.clock!.elapsed),
        7,
      );
      expect(
        state.debugDeskCountdown(7)?.remainingAt(harness.clock!.elapsed),
        3,
      );
      // Already-open drawer bars lag remainingAt because offline ticks do not
      // rebuild on every second. This records current painted progress.
      expect(_deskProgress(tester, 5), closeTo(8 / 20, 0.001));
      expect(_deskProgress(tester, 7), closeTo(4 / 20, 0.001));

      await closeDetailTableDrawer(tester);
      await openDetailTableDrawer(tester);
      await tester.pump(const Duration(milliseconds: 950));
      expect(_deskProgress(tester, 5), closeTo(7 / 20, 0.001));
      expect(_deskProgress(tester, 7), closeTo(3 / 20, 0.001));
      expect(_headerRemaining(tester), 15);
    },
  );

  testWidgets(
    'pause drawer remaining follows monotonic time while the header stays frozen',
    (tester) async {
      final harness = await _openLiveClockDetail(
        tester,
        deskClocks: _isolationClockDesks,
      );
      await openDetailTableDrawer(tester);
      expect(_headerRemaining(tester), 15);
      expect(_deskProgress(tester, 5), closeTo(10 / 20, 0.001));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      harness.clock!.elapsed += const Duration(seconds: 3);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 950));

      expect(_headerRemaining(tester), 15);
      final state = tester.state<GameTableDetailPageState>(
        find.byType(GameTableDetailPage),
      );
      // Pause stops the ticker. Header stays at the last tick snapshot.
      // DeskCountdown.remainingAt still follows fake monotonic time.
      expect(
        state.debugDeskCountdown(5)?.remainingAt(harness.clock!.elapsed),
        7,
      );
      expect(
        state.debugDeskCountdown(7)?.remainingAt(harness.clock!.elapsed),
        3,
      );
      // Already-open drawer keeps the last painted progress because pause
      // does not rebuild. This records current freeze behavior.
      expect(_deskProgress(tester, 5), closeTo(10 / 20, 0.001));
      expect(_deskProgress(tester, 7), closeTo(6 / 20, 0.001));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await settleDetailPumps(tester);
      await tester.pump(const Duration(milliseconds: 950));
      // Resume rebuilds the open drawer from current countdown state.
      expect(_headerRemaining(tester), 12);
      expect(_deskProgress(tester, 5), closeTo(7 / 20, 0.001));
      expect(_deskProgress(tester, 7), closeTo(3 / 20, 0.001));
    },
  );
}

const _liveClockDesks = <int, DetailCharDeskClock>{
  4: DetailCharDeskClock(
    status: 'betting',
    remainingSeconds: 15,
    sessionId: 90,
    roundId: 2,
    bettingSeconds: 20,
  ),
  5: DetailCharDeskClock(
    status: 'betting',
    remainingSeconds: 10,
    sessionId: 91,
    roundId: 8,
    bettingSeconds: 20,
  ),
  6: DetailCharDeskClock(
    status: 'betting',
    remainingSeconds: 6,
    sessionId: 92,
    roundId: 3,
    bettingSeconds: 20,
  ),
};

const _isolationClockDesks = <int, DetailCharDeskClock>{
  4: DetailCharDeskClock(
    status: 'betting',
    remainingSeconds: 15,
    sessionId: 90,
    roundId: 2,
    bettingSeconds: 20,
  ),
  5: DetailCharDeskClock(
    status: 'betting',
    remainingSeconds: 10,
    sessionId: 91,
    roundId: 8,
    bettingSeconds: 20,
  ),
  6: DetailCharDeskClock(
    status: 'betting',
    remainingSeconds: 6,
    sessionId: 92,
    roundId: 3,
    bettingSeconds: 20,
  ),
  7: DetailCharDeskClock(
    status: 'betting',
    remainingSeconds: 6,
    sessionId: 93,
    roundId: 5,
    bettingSeconds: 20,
  ),
};

const _parallelClockDesks = <int, DetailCharDeskClock>{
  4: DetailCharDeskClock(
    status: 'betting',
    remainingSeconds: 15,
    sessionId: 90,
    roundId: 2,
    bettingSeconds: 20,
  ),
  5: DetailCharDeskClock(
    status: 'betting',
    remainingSeconds: 10,
    sessionId: 91,
    roundId: 8,
    bettingSeconds: 20,
  ),
  6: DetailCharDeskClock(
    status: 'betting',
    remainingSeconds: 6,
    sessionId: 92,
    roundId: 3,
    bettingSeconds: 20,
  ),
  7: DetailCharDeskClock(
    status: 'betting',
    remainingSeconds: 4,
    sessionId: 93,
    roundId: 5,
    bettingSeconds: 20,
  ),
};

Future<DetailCharHarness> _openLiveClockDetail(
  WidgetTester tester, {
  bool useHost = false,
  Map<int, DetailCharDeskClock>? deskClocks,
}) {
  return openDetailChar(
    tester,
    deskId: 4,
    useHost: useHost,
    useFakeClock: true,
    deskClocks: Map<int, DetailCharDeskClock>.of(deskClocks ?? _liveClockDesks),
  );
}

num? _poolBanker(WidgetTester tester) {
  return tester
      .widget<BaccaratBettingPanel>(find.byType(BaccaratBettingPanel))
      .poolTotals['banker'];
}

int _headerRemaining(WidgetTester tester) {
  return tester
      .widget<BaccaratVideoPanel>(find.byType(BaccaratVideoPanel))
      .remainingSeconds;
}

String _headerStatus(WidgetTester tester) {
  return tester
      .widget<BaccaratVideoPanel>(find.byType(BaccaratVideoPanel))
      .status;
}

Future<void> _beginHeldSwitchToA2(
  WidgetTester tester,
  DetailCharHarness harness,
) async {
  harness.client.holdResultsDeskId = 5;
  harness.client.holdResults = Completer<void>();
  await tester.tap(find.byTooltip('切换台桌'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
  await tester.tap(find.text('A2'));
  await tester.pump();
  for (var i = 0; i < 20 && !harness.client.resultsHoldEntered; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(harness.client.resultsHoldEntered, isTrue);
  expect(find.text('A1'), findsOneWidget);
}

double _deskProgress(WidgetTester tester, int deskId) {
  final bar = find.descendant(
    of: find.byKey(ValueKey('desk-progress-$deskId')),
    matching: find.byType(FractionallySizedBox),
  );
  return tester.widget<FractionallySizedBox>(bar).widthFactor ?? 0;
}

Future<void> tickDetailClockAllowingMissingClock(
  WidgetTester tester,
  DetailCharHarness harness,
) async {
  harness.clock?.elapsed += const Duration(seconds: 1);
  await tester.pump(const Duration(seconds: 1));
}

Future<void> flushDetailSettlement(WidgetTester tester) async {
  for (var index = 0; index < 4; index++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
  await settleDetailPumps(tester);
}

String _cameraIdentity(WidgetTester tester) {
  return tester
      .widget<CameraSurface>(find.byType(CameraSurface))
      .playback
      .identity;
}

List<Map<String, dynamic>> _roundResults(
  DetailCharHarness harness,
  int deskId,
) {
  final desk = harness.container
      .read(lobbyPreloadProvider)
      .desks
      .firstWhere((item) => item['id'] == deskId);
  return [
    for (final item in desk['results'] as List<dynamic>)
      Map<String, dynamic>.from(item as Map),
  ];
}

List<String> _resultKeys(DetailCharHarness harness, int deskId) {
  return [for (final item in _roundResults(harness, deskId)) '${item['key']}'];
}
