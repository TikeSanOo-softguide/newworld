import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:newsworld/core/network/api_client.dart';
import 'package:newsworld/core/widgets/app_dialog.dart';
import 'package:newsworld/core/network/network_connectivity.dart';
import 'package:newsworld/core/router/app_router.dart';
import 'package:newsworld/core/storage/local_storage.dart';
import 'package:newsworld/core/storage/secure_storage.dart';
import 'package:newsworld/features/auth/agreement_page.dart';
import 'package:newsworld/features/auth/agreement_repository.dart';
import 'package:newsworld/features/auth/auth_service.dart';
import 'package:newsworld/features/auth/authenticated_session_host.dart';
import 'package:newsworld/features/auth/no_bet_auto_logout_watcher.dart';
import 'package:newsworld/features/auth/session_pages.dart';
import 'package:newsworld/features/auth/widgets/no_bet_auto_logout_dialog.dart';
import 'package:newsworld/features/game_detail/game_table_detail_page.dart';
import 'package:newsworld/features/lobby/lobby_page.dart';
import 'package:newsworld/features/lobby/models/lobby_round_result.dart';
import 'package:newsworld/features/lobby/realtime/lobby_socket_service.dart';
import 'package:newsworld/features/preload/lobby_preload.dart';
import 'package:newsworld/features/settings/settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('two simultaneous Host exits share one cleanup', (tester) async {
    final harness = await _openApp(tester);
    final hostContext = tester.element(find.byType(LobbyPage));
    final first = AuthenticatedSessionHost.requestExit(
      hostContext,
      reason: SessionExitReason.manual,
      waitForRemote: false,
    );
    final second = AuthenticatedSessionHost.requestExit(
      hostContext,
      reason: SessionExitReason.forced,
    );
    await Future.wait([first, second]);
    await _settlePumps(tester);

    expect(find.text('Login'), findsOneWidget);
    expect(harness.client.logoutCalls, 1);
    expect(_watcher(harness).sessionActive, isFalse);
  });

  testWidgets('two force-logout events produce one exit', (tester) async {
    final harness = await _openApp(tester);

    harness.socket.trigger('online_player:force_logout', {'userId': 42});
    harness.socket.trigger('online_player:force_logout', {'userId': 42});
    await _settlePumps(tester);

    expect(find.text('Login'), findsOneWidget);
    expect(harness.client.logoutCalls, 1);
    expect(_watcher(harness).sessionActive, isFalse);
  });

  testWidgets('multiple HTTP authentication failures produce one exit', (
    tester,
  ) async {
    final harness = await _openApp(tester);
    harness.client.verifyStatus = 401;

    harness.socket.trigger('connect_error', 'invalid token');
    harness.socket.trigger('connect_error', 'invalid token');
    await _settlePumps(tester);

    expect(find.text('Login'), findsOneWidget);
    expect(harness.client.logoutCalls, 1);
  });

  testWidgets('no-bet timer and manual confirmation produce one exit', (
    tester,
  ) async {
    final harness = await _openApp(tester, location: AppRoutes.agreement);

    for (var roundId = 1; roundId <= 10; roundId++) {
      harness.container
          .read(noBetAutoLogoutWatcherProvider.notifier)
          .processResult(
            LobbyRoundResult(deskId: 7, roundId: roundId, key: 'banker'),
          );
    }
    await tester.pump();
    expect(find.text('确认'), findsOneWidget);

    await tester.tap(find.text('确认'));
    await tester.pump(noBetAutoLogoutDialogDuration);
    await _settlePumps(tester);

    expect(find.text('Login'), findsOneWidget);
    expect(harness.client.logoutCalls, 1);
  });

  testWidgets('cleanup failure does not leave an authenticated page visible', (
    tester,
  ) async {
    final storage = _MemoryStorage()..failClear = true;
    await _openApp(
      tester,
      location: AppRoutes.settings,
      storage: storage,
      includeLobby: false,
    );

    await tester.tap(find.byKey(const ValueKey('settings-logout')));
    await _settlePumps(tester);

    expect(find.text('Login'), findsOneWidget);
  });

  testWidgets('logout during token retrieval does not reconnect', (
    tester,
  ) async {
    final storage = _MemoryStorage();
    final harness = await _openApp(tester, storage: storage);

    storage.delayReads = true;
    harness.network.setAvailability(NetworkAvailability.offline);
    await tester.pump();
    harness.network.setAvailability(NetworkAvailability.online);
    await tester.pump();

    final logout = harness.container
        .read(authServiceProvider)
        .logout(waitForRemote: false);
    storage.releaseReads();
    await logout;
    await _settlePumps(tester);

    expect(_watcher(harness).sessionActive, isFalse);
    expect(harness.service.connected, isFalse);
  });

  testWidgets('logout during room restoration does not reconnect', (
    tester,
  ) async {
    final harness = await _openApp(tester);
    harness.client.holdRoom = Completer<void>();

    harness.network.setAvailability(NetworkAvailability.offline);
    await tester.pump();
    harness.network.setAvailability(NetworkAvailability.online);
    await tester.pump();
    await tester.pump();

    final logout = harness.container
        .read(authServiceProvider)
        .logout(waitForRemote: false);
    harness.client.holdRoom!.complete();
    await logout;
    await _settlePumps(tester);

    expect(_watcher(harness).sessionActive, isFalse);
    expect(harness.service.connected, isFalse);
  });

  testWidgets('old-session 401 cannot clear a new session', (tester) async {
    final harness = await _openApp(tester);
    harness.client.holdVerify = Completer<void>();
    harness.client.verifyStatus = 401;

    harness.socket.trigger('connect_error', 'invalid token');
    await tester.pump();

    final staleGeneration = harness.container
        .read(authServiceProvider)
        .sessionGeneration;
    await harness.container
        .read(authServiceProvider)
        .logout(waitForRemote: false, sessionGeneration: staleGeneration);
    harness.storage
      ..token = 'new-jwt'
      ..userId = '99';
    harness.container.read(authServiceProvider).beginAuthenticatedSession();
    harness.container
        .read(noBetAutoLogoutWatcherProvider.notifier)
        .startSession(token: 'new-jwt', memberUserId: 99);
    await _settlePumps(tester);

    harness.client.holdVerify!.complete();
    await _settlePumps(tester);

    expect(harness.storage.token, 'new-jwt');
    expect(_watcher(harness).sessionActive, isTrue);
    expect(find.text('Login'), findsNothing);
  });

  testWidgets('old-session profile response cannot overwrite new storage', (
    tester,
  ) async {
    final harness = await _openApp(tester, holdProfileOnOpen: true);
    expect(harness.client.holdProfile, isNotNull);

    await harness.container
        .read(authServiceProvider)
        .logout(waitForRemote: false);
    harness.storage
      ..token = 'new-jwt'
      ..account = 'new-member'
      ..balance = '9999';
    harness.container.read(authServiceProvider).beginAuthenticatedSession();
    harness.container
        .read(noBetAutoLogoutWatcherProvider.notifier)
        .startSession(token: 'new-jwt', memberUserId: 42);

    harness.client.profileAccount = 'old-member';
    harness.client.profileBalance = '1111';
    harness.client.holdProfile!.complete();
    await _settlePumps(tester);

    expect(harness.storage.account, 'new-member');
    expect(harness.storage.balance, '9999');
  });

  testWidgets(
    'Detail disposal during logout does not issue a new stale room write',
    (tester) async {
      final harness = await _openApp(tester);
      await tester.tap(find.text('A1'));
      await _settlePumps(tester);
      expect(find.byType(GameTableDetailPage), findsOneWidget);
      harness.client.rooms.clear();

      await harness.container
          .read(authServiceProvider)
          .logout(waitForRemote: false);
      harness.router.go(AppRoutes.login);
      await _settlePumps(tester);

      expect(harness.client.rooms, isEmpty);
      expect(find.text('Login'), findsOneWidget);
    },
  );

  testWidgets('ordinary Detail leave still restores room home', (tester) async {
    final harness = await _openApp(tester);
    await tester.tap(find.text('A1'));
    await _settlePumps(tester);
    harness.client.rooms.clear();

    await tester.binding.handlePopRoute();
    await _settlePumps(tester);

    expect(find.byType(GameTableDetailPage), findsNothing);
    expect(harness.client.rooms, contains('home'));
  });

  testWidgets('logout followed by login creates a clean socket lifecycle', (
    tester,
  ) async {
    final harness = await _openApp(tester);

    await harness.container
        .read(authServiceProvider)
        .logout(waitForRemote: false);
    await tester.pump();
    expect(harness.service.connected, isFalse);

    harness.storage
      ..token = 'member-jwt'
      ..userId = '42';
    harness.container.read(authServiceProvider).beginAuthenticatedSession();
    harness.container
        .read(noBetAutoLogoutWatcherProvider.notifier)
        .startSession(token: 'member-jwt', memberUserId: 42);
    await _settlePumps(tester);

    expect(_watcher(harness).sessionActive, isTrue);
    expect(harness.service.connected, isTrue);
    expect(harness.service.connectCallers.last, 'authenticated_session_host');
  });

  testWidgets('Settings immediate logout remains unchanged', (tester) async {
    final harness = await _openApp(
      tester,
      location: AppRoutes.settings,
      includeLobby: false,
    );
    harness.client.holdLogout = Completer<void>();

    await tester.tap(find.byKey(const ValueKey('settings-logout')));
    await _settlePumps(tester);

    expect(find.text('Login'), findsOneWidget);
    expect(harness.storage.token, isNull);
    expect(harness.client.logoutCalls, 1);
    harness.client.holdLogout!.complete();
  });

  testWidgets('Agreement reject uses Host cleanup and one login navigation', (
    tester,
  ) async {
    final harness = await _openApp(
      tester,
      location: AppRoutes.agreement,
      includeLobby: false,
    );
    harness.client.holdLogout = Completer<void>();

    await tester.tap(find.text('拒绝'));
    await tester.pump();
    expect(find.text('拒绝'), findsOneWidget);
    expect(find.text('Login'), findsNothing);

    harness.client.holdLogout!.complete();
    await _settlePumps(tester);

    expect(find.text('Login'), findsOneWidget);
    expect(harness.client.logoutCalls, 1);
    expect(_watcher(harness).sessionActive, isFalse);
  });

  testWidgets('Agreement reject joins a concurrent force logout', (
    tester,
  ) async {
    final harness = await _openApp(
      tester,
      location: AppRoutes.agreement,
      includeLobby: false,
    );
    harness.client.holdLogout = Completer<void>();

    await tester.tap(find.text('拒绝'));
    await tester.pump();
    harness.socket.trigger('online_player:force_logout', {'userId': 42});
    await tester.pump();
    harness.client.holdLogout!.complete();
    await _settlePumps(tester);

    expect(find.text('Login'), findsOneWidget);
    expect(harness.client.logoutCalls, 1);
  });

  testWidgets(
    'first-login password success shows the dialog before one Host navigation',
    (tester) async {
      final harness = await _openApp(
        tester,
        location: AppRoutes.changePassword,
        includeLobby: false,
      );
      harness.client.holdLogout = Completer<void>();

      await _submitFirstLoginPassword(tester);
      await tester.pump();
      expect(find.text('首次登录'), findsOneWidget);
      expect(find.text('Login'), findsNothing);
      expect(find.text('密码已修改，请重新登录'), findsNothing);

      harness.client.holdLogout!.complete();
      await _settlePumps(tester);

      expect(find.text('密码已修改，请重新登录'), findsOneWidget);
      expect(find.text('Login'), findsNothing);
      expect(harness.client.logoutCalls, 1);
      expect(harness.client.changePasswordCalls, 1);
      expect(_watcher(harness).sessionActive, isFalse);

      await tester.tap(find.text('确定'));
      await _settlePumps(tester);

      expect(find.text('Login'), findsOneWidget);
      expect(harness.client.logoutCalls, 1);
    },
  );

  testWidgets('deferred first-login exit joins a concurrent force logout', (
    tester,
  ) async {
    final harness = await _openApp(
      tester,
      location: AppRoutes.changePassword,
      includeLobby: false,
    );
    harness.client.holdLogout = Completer<void>();

    await _submitFirstLoginPassword(tester);
    await tester.pump();
    harness.socket.trigger('online_player:force_logout', {'userId': 42});
    await tester.pump();
    harness.client.holdLogout!.complete();
    await _settlePumps(tester);

    if (find.text('确定').evaluate().isNotEmpty) {
      await tester.tap(find.text('确定'));
      await _settlePumps(tester);
    }

    expect(find.text('Login'), findsOneWidget);
    expect(harness.client.logoutCalls, 1);
  });

  testWidgets(
    'stale first-login password response cannot exit a newer session',
    (tester) async {
      final harness = await _openApp(
        tester,
        location: AppRoutes.changePassword,
        includeLobby: false,
      );
      harness.client.holdChangePassword = Completer<void>();

      await _submitFirstLoginPassword(tester);
      await tester.pump();

      final staleGeneration = harness.container
          .read(authServiceProvider)
          .sessionGeneration;
      await harness.container
          .read(authServiceProvider)
          .logout(waitForRemote: false, sessionGeneration: staleGeneration);
      harness.storage
        ..token = 'new-jwt'
        ..userId = '99';
      harness.container.read(authServiceProvider).beginAuthenticatedSession();
      harness.container
          .read(noBetAutoLogoutWatcherProvider.notifier)
          .startSession(token: 'new-jwt', memberUserId: 99);

      harness.client.holdChangePassword!.complete();
      await _settlePumps(tester);

      expect(harness.storage.token, 'new-jwt');
      expect(_watcher(harness).sessionActive, isTrue);
      expect(find.text('Login'), findsNothing);
      expect(find.text('密码已修改，请重新登录'), findsNothing);
      expect(harness.client.logoutCalls, 1);
    },
  );

  testWidgets('stale deferred navigation cannot redirect a newer session', (
    tester,
  ) async {
    final harness = await _openApp(
      tester,
      location: AppRoutes.changePassword,
      includeLobby: false,
    );

    await _submitFirstLoginPassword(tester);
    await _settlePumps(tester);
    expect(find.text('密码已修改，请重新登录'), findsOneWidget);

    harness.storage
      ..token = 'new-jwt'
      ..userId = '99';
    harness.container.read(authServiceProvider).beginAuthenticatedSession();
    harness.container
        .read(noBetAutoLogoutWatcherProvider.notifier)
        .startSession(token: 'new-jwt', memberUserId: 99);
    await _settlePumps(tester);

    expect(find.text('密码已修改，请重新登录'), findsNothing);
    expect(harness.storage.token, 'new-jwt');
    expect(_watcher(harness).sessionActive, isTrue);
    expect(find.text('Login'), findsNothing);
    expect(find.text('首次登录'), findsOneWidget);
  });

  testWidgets(
    'deferred cleanup completes and unmounting the first-login page navigates once',
    (tester) async {
      final harness = await _openApp(
        tester,
        location: AppRoutes.changePassword,
        includeLobby: false,
      );

      await _submitFirstLoginPassword(tester);
      await _settlePumps(tester);
      expect(find.text('密码已修改，请重新登录'), findsOneWidget);
      expect(_watcher(harness).sessionActive, isFalse);

      harness.router.go(AppRoutes.lobby);
      await _settlePumps(tester);

      expect(find.text('Login'), findsOneWidget);
      expect(harness.client.logoutCalls, 1);
      expect(_watcher(harness).sessionActive, isFalse);
    },
  );

  testWidgets(
    'unmounting during held deferred logout navigates after cleanup',
    (tester) async {
      final harness = await _openApp(
        tester,
        location: AppRoutes.changePassword,
        includeLobby: false,
      );
      harness.client.holdLogout = Completer<void>();

      await _submitFirstLoginPassword(tester);
      await tester.pump();
      expect(find.text('首次登录'), findsOneWidget);

      harness.router.go(AppRoutes.lobby);
      await tester.pump();
      expect(find.text('Login'), findsNothing);

      harness.client.holdLogout!.complete();
      await _settlePumps(tester);

      expect(find.text('Login'), findsOneWidget);
      expect(harness.client.logoutCalls, 1);
    },
  );

  testWidgets(
    'unmount plus a newer login does not redirect the newer session',
    (tester) async {
      final harness = await _openApp(
        tester,
        location: AppRoutes.changePassword,
        includeLobby: false,
      );

      await _submitFirstLoginPassword(tester);
      await _settlePumps(tester);
      expect(find.text('密码已修改，请重新登录'), findsOneWidget);

      harness.storage
        ..token = 'new-jwt'
        ..userId = '99';
      harness.container.read(authServiceProvider).beginAuthenticatedSession();
      harness.container
          .read(noBetAutoLogoutWatcherProvider.notifier)
          .startSession(token: 'new-jwt', memberUserId: 99);
      harness.router.go(AppRoutes.lobby);
      await _settlePumps(tester);

      expect(harness.storage.token, 'new-jwt');
      expect(_watcher(harness).sessionActive, isTrue);
      expect(find.text('Login'), findsNothing);
      expect(find.text('Lobby'), findsOneWidget);
      expect(find.text('密码已修改，请重新登录'), findsNothing);
    },
  );

  testWidgets(
    'force logout while the success dialog is visible keeps one exit',
    (tester) async {
      final harness = await _openApp(
        tester,
        location: AppRoutes.changePassword,
        includeLobby: false,
      );

      await _submitFirstLoginPassword(tester);
      await _settlePumps(tester);
      expect(find.text('密码已修改，请重新登录'), findsOneWidget);

      harness.socket.trigger('online_player:force_logout', {'userId': 42});
      await _settlePumps(tester);

      expect(harness.client.logoutCalls, 1);
      expect(find.text('密码已修改，请重新登录'), findsOneWidget);
      expect(find.text('Login'), findsNothing);

      await tester.tap(find.text('确定'));
      await _settlePumps(tester);

      expect(find.text('Login'), findsOneWidget);
      expect(harness.client.logoutCalls, 1);
    },
  );

  testWidgets('duplicate deferred requestExit calls join one cleanup', (
    tester,
  ) async {
    final harness = await _openApp(
      tester,
      location: AppRoutes.changePassword,
      includeLobby: false,
    );
    harness.client.holdLogout = Completer<void>();

    await _submitFirstLoginPassword(tester);
    await tester.pump();
    final hostContext = tester.element(find.byType(ChangePasswordPage));
    final duplicate = AuthenticatedSessionHost.requestExit(
      hostContext,
      reason: SessionExitReason.manual,
      sessionGeneration: harness.container
          .read(authServiceProvider)
          .sessionGeneration,
      waitForRemote: true,
      navigateToLogin: false,
    );
    harness.client.holdLogout!.complete();
    await duplicate;
    await _settlePumps(tester);

    expect(harness.client.logoutCalls, 1);
    expect(find.text('密码已修改，请重新登录'), findsOneWidget);
    expect(find.text('Login'), findsNothing);

    await tester.tap(find.text('确定'));
    await _settlePumps(tester);

    expect(find.text('Login'), findsOneWidget);
    expect(harness.client.logoutCalls, 1);
  });

  testWidgets('duplicate completeDeferredExit calls navigate once', (
    tester,
  ) async {
    final harness = await _openApp(
      tester,
      location: AppRoutes.changePassword,
      includeLobby: false,
    );

    final generation = harness.container
        .read(authServiceProvider)
        .sessionGeneration;
    await _submitFirstLoginPassword(tester);
    await _settlePumps(tester);
    final hostContext = tester.element(find.byType(ChangePasswordPage));

    await AuthenticatedSessionHost.completeDeferredExit(
      hostContext,
      sessionGeneration: generation,
    );
    await AuthenticatedSessionHost.completeDeferredExit(
      hostContext,
      sessionGeneration: generation,
    );
    await _settlePumps(tester);

    expect(find.text('Login'), findsOneWidget);
    expect(harness.client.logoutCalls, 1);
  });

  testWidgets(
    'full exit after deferred cleanup does not leave the shell stranded',
    (tester) async {
      final harness = await _openApp(
        tester,
        location: AppRoutes.changePassword,
        includeLobby: false,
      );

      await _submitFirstLoginPassword(tester);
      await _settlePumps(tester);
      expect(find.text('密码已修改，请重新登录'), findsOneWidget);
      expect(_watcher(harness).sessionActive, isFalse);

      final hostContext = tester.element(find.byType(AuthenticatedSessionHost));
      await AuthenticatedSessionHost.requestExit(
        hostContext,
        reason: SessionExitReason.forced,
        waitForRemote: true,
      );
      await _settlePumps(tester);

      expect(find.text('Login'), findsOneWidget);
      expect(harness.client.logoutCalls, 1);
    },
  );

  testWidgets(
    'stale first-login success dialog disappears when a newer session begins',
    (tester) async {
      final harness = await _openApp(
        tester,
        location: AppRoutes.changePassword,
        includeLobby: false,
      );
      final loginNav = _LoginNavigationCounter(harness.router);
      addTearDown(loginNav.dispose);

      await _submitFirstLoginPassword(tester);
      await _settlePumps(tester);
      expect(find.text('密码已修改，请重新登录'), findsOneWidget);

      _startNewerSession(harness);
      harness.router.go(AppRoutes.lobby);
      await _settlePumps(tester);

      expect(find.text('密码已修改，请重新登录'), findsNothing);
      expect(find.text('Lobby'), findsOneWidget);
      expect(find.text('Login'), findsNothing);
      expect(harness.storage.token, 'new-jwt');
      expect(_watcher(harness).sessionActive, isTrue);
      expect(harness.client.logoutCalls, 1);
      expect(loginNav.count, 0);
    },
  );

  testWidgets(
    'stale first-login cleanup does not dismiss an unrelated newer-session dialog',
    (tester) async {
      final harness = await _openApp(
        tester,
        location: AppRoutes.changePassword,
        includeLobby: false,
      );

      await _submitFirstLoginPassword(tester);
      await _settlePumps(tester);
      expect(find.text('密码已修改，请重新登录'), findsOneWidget);
      final staleGeneration = harness.container
          .read(authServiceProvider)
          .sessionGeneration;

      _startNewerSession(harness);
      harness.router.go(AppRoutes.lobby);
      await _settlePumps(tester);
      expect(find.text('密码已修改，请重新登录'), findsNothing);

      final hostContext = tester.element(find.byType(AuthenticatedSessionHost));
      unawaited(
        showGoldDialog(context: hostContext, title: '注意', message: '无关对话框'),
      );
      await _settlePumps(tester);
      expect(find.text('无关对话框'), findsOneWidget);

      await AuthenticatedSessionHost.completeDeferredExit(
        hostContext,
        sessionGeneration: staleGeneration,
      );
      await _settlePumps(tester);

      expect(find.text('无关对话框'), findsOneWidget);
      expect(find.text('Lobby'), findsOneWidget);
      expect(find.text('Login'), findsNothing);
      expect(harness.storage.token, 'new-jwt');
      expect(harness.client.logoutCalls, 1);
    },
  );

  testWidgets(
    'normal first-login success keeps the dialog until one Login navigation',
    (tester) async {
      final harness = await _openApp(
        tester,
        location: AppRoutes.changePassword,
        includeLobby: false,
      );
      final loginNav = _LoginNavigationCounter(harness.router);
      addTearDown(loginNav.dispose);

      await _submitFirstLoginPassword(tester);
      await _settlePumps(tester);

      expect(find.text('密码已修改，请重新登录'), findsOneWidget);
      expect(find.text('Login'), findsNothing);
      expect(loginNav.count, 0);

      await tester.tap(find.text('确定'));
      await _settlePumps(tester);

      expect(find.text('密码已修改，请重新登录'), findsNothing);
      expect(find.text('Login'), findsOneWidget);
      expect(loginNav.count, 1);
      expect(harness.client.logoutCalls, 1);
    },
  );

  testWidgets(
    'route loss while the success dialog is visible recovers to Login once',
    (tester) async {
      final harness = await _openApp(
        tester,
        location: AppRoutes.changePassword,
        includeLobby: false,
      );
      final loginNav = _LoginNavigationCounter(harness.router);
      addTearDown(loginNav.dispose);

      await _submitFirstLoginPassword(tester);
      await _settlePumps(tester);
      expect(find.text('密码已修改，请重新登录'), findsOneWidget);

      harness.router.go(AppRoutes.lobby);
      await _settlePumps(tester);

      expect(find.text('Login'), findsOneWidget);
      expect(find.text('密码已修改，请重新登录'), findsNothing);
      expect(loginNav.count, 1);
      expect(harness.client.logoutCalls, 1);
    },
  );

  testWidgets(
    'newer session before scheduled recovery keeps Lobby and drops the old dialog',
    (tester) async {
      final harness = await _openApp(
        tester,
        location: AppRoutes.changePassword,
        includeLobby: false,
      );
      final loginNav = _LoginNavigationCounter(harness.router);
      addTearDown(loginNav.dispose);

      await _submitFirstLoginPassword(tester);
      await _settlePumps(tester);
      expect(find.text('密码已修改，请重新登录'), findsOneWidget);

      harness.router.go(AppRoutes.lobby);
      _startNewerSession(harness);
      await _settlePumps(tester);

      expect(_watcher(harness).sessionActive, isTrue);
      expect(harness.storage.token, 'new-jwt');
      expect(find.text('Lobby'), findsOneWidget);
      expect(find.text('Login'), findsNothing);
      expect(find.text('密码已修改，请重新登录'), findsNothing);
      expect(loginNav.count, 0);
      expect(harness.client.logoutCalls, 1);
    },
  );

  testWidgets('duplicate dialog completion and stale callbacks stay harmless', (
    tester,
  ) async {
    final harness = await _openApp(
      tester,
      location: AppRoutes.changePassword,
      includeLobby: false,
    );
    final loginNav = _LoginNavigationCounter(harness.router);
    addTearDown(loginNav.dispose);

    final generation = harness.container
        .read(authServiceProvider)
        .sessionGeneration;
    await _submitFirstLoginPassword(tester);
    await _settlePumps(tester);
    expect(find.text('密码已修改，请重新登录'), findsOneWidget);

    await tester.tap(find.text('确定'));
    await _settlePumps(tester);
    expect(find.text('Login'), findsOneWidget);
    expect(loginNav.count, 1);

    final loginContext = tester.element(find.text('Login'));
    await AuthenticatedSessionHost.completeDeferredExit(
      loginContext,
      sessionGeneration: generation,
    );
    await AuthenticatedSessionHost.completeDeferredExit(
      loginContext,
      sessionGeneration: generation,
    );
    await _settlePumps(tester);

    expect(find.text('Login'), findsOneWidget);
    expect(loginNav.count, 1);
    expect(harness.client.logoutCalls, 1);

    _startNewerSession(harness);
    harness.router.go(AppRoutes.lobby);
    await _settlePumps(tester);
    final hostContext = tester.element(find.byType(AuthenticatedSessionHost));
    unawaited(
      showGoldDialog(context: hostContext, title: '注意', message: '新会话对话框'),
    );
    await _settlePumps(tester);
    expect(find.text('新会话对话框'), findsOneWidget);

    await AuthenticatedSessionHost.completeDeferredExit(
      hostContext,
      sessionGeneration: generation,
    );
    await AuthenticatedSessionHost.completeDeferredExit(
      hostContext,
      sessionGeneration: generation,
    );
    await _settlePumps(tester);

    expect(find.text('新会话对话框'), findsOneWidget);
    expect(find.text('Lobby'), findsOneWidget);
    expect(find.text('Login'), findsNothing);
    expect(harness.storage.token, 'new-jwt');
    expect(_watcher(harness).sessionActive, isTrue);
    expect(harness.client.logoutCalls, 1);
    expect(loginNav.count, 1);
  });
}

Future<void> _submitFirstLoginPassword(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField).at(0), 'New12345');
  await tester.enterText(find.byType(TextField).at(1), 'New12345');
  await tester.tap(find.text('确认修改'));
}

NoBetAutoLogoutState _watcher(_Harness harness) {
  return harness.container.read(noBetAutoLogoutWatcherProvider);
}

void _startNewerSession(_Harness harness) {
  harness.storage
    ..token = 'new-jwt'
    ..userId = '99';
  harness.container.read(authServiceProvider).beginAuthenticatedSession();
  harness.container
      .read(noBetAutoLogoutWatcherProvider.notifier)
      .startSession(token: 'new-jwt', memberUserId: 99);
}

class _LoginNavigationCounter {
  _LoginNavigationCounter(this.router) {
    _lastPath = router.routeInformationProvider.value.uri.path;
    router.routerDelegate.addListener(_handleRouteChange);
  }

  final GoRouter router;
  String? _lastPath;
  int count = 0;

  void _handleRouteChange() {
    final path = router.routerDelegate.currentConfiguration.uri.path;
    if (path == AppRoutes.login && _lastPath != AppRoutes.login) {
      count++;
    }
    _lastPath = path;
  }

  void dispose() {
    router.routerDelegate.removeListener(_handleRouteChange);
  }
}

Future<_Harness> _openApp(
  WidgetTester tester, {
  String location = AppRoutes.lobby,
  bool includeLobby = true,
  bool holdProfileOnOpen = false,
  _MemoryStorage? storage,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final socket = _FakeSocket();
  final service = _RecordingSocketService(socket);
  final client = _AppClient();
  if (holdProfileOnOpen) {
    client.holdProfile = Completer<void>();
  }
  final network = _ControlledNetworkNotifier(NetworkAvailability.online);
  final resolvedStorage = storage ?? _MemoryStorage();
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const Text('Login'),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            AuthenticatedSessionHost(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.lobby,
            builder: (context, state) =>
                includeLobby ? const LobbyPage() : const Text('Lobby'),
          ),
          GoRoute(
            path: AppRoutes.agreement,
            builder: (context, state) => const AgreementPage(),
          ),
          GoRoute(
            path: AppRoutes.changePassword,
            builder: (context, state) => const ChangePasswordPage(),
          ),
          GoRoute(
            path: AppRoutes.settings,
            builder: (context, state) => const SettingsPage(),
          ),
          GoRoute(
            path: '${AppRoutes.baccaratDetail}/:deskId',
            name: 'gameTableDetail',
            builder: (context, state) => GameTableDetailPage(
              deskId: int.tryParse(state.pathParameters['deskId'] ?? '') ?? 0,
            ),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  addTearDown(service.dispose);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
  });

  final container = ProviderContainer(
    overrides: [
      apiClientProvider.overrideWithValue(
        ApiClient(client: client, baseUrl: 'https://api.example.test/api'),
      ),
      secureStorageProvider.overrideWithValue(resolvedStorage),
      lobbySocketServiceProvider.overrideWithValue(service),
      lobbyPreloadProvider.overrideWith(_AppPreload.new),
      agreementContentProvider.overrideWith(
        (ref) async => const AgreementContent(
          title: '协议条款',
          clauses: [AgreementClause(text: '1. 第一条', isNumbered: true)],
        ),
      ),
      networkConnectivityProvider.overrideWith(() => network),
      appRouterProvider.overrideWithValue(router),
      sharedPreferencesProvider.overrideWithValue(preferences),
    ],
  );
  addTearDown(container.dispose);
  container.read(authServiceProvider).beginAuthenticatedSession();
  container
      .read(noBetAutoLogoutWatcherProvider.notifier)
      .startSession(token: 'member-jwt', memberUserId: 42);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await _settlePumps(tester);
  return _Harness(
    client: client,
    container: container,
    service: service,
    socket: socket,
    network: network,
    router: router,
    storage: resolvedStorage,
  );
}

Future<void> _settlePumps(WidgetTester tester) async {
  for (var index = 0; index < 20; index++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

class _Harness {
  _Harness({
    required this.client,
    required this.container,
    required this.service,
    required this.socket,
    required this.network,
    required this.router,
    required this.storage,
  });

  final _AppClient client;
  final ProviderContainer container;
  final _RecordingSocketService service;
  final _FakeSocket socket;
  final _ControlledNetworkNotifier network;
  final GoRouter router;
  final _MemoryStorage storage;
}

class _RecordingSocketService extends LobbySocketService {
  _RecordingSocketService(this.fake)
    : super(
        apiBaseUrl: 'https://api.example.test/api',
        socketFactory: (_, _) => fake,
      );

  final _FakeSocket fake;
  final connectCallers = <String>[];

  @override
  void connect({
    required String token,
    required Iterable<int> deskIds,
    String diagnosticCaller = 'direct',
    bool? diagnosticSessionActive,
  }) {
    connectCallers.add(diagnosticCaller);
    super.connect(
      token: token,
      deskIds: deskIds,
      diagnosticCaller: diagnosticCaller,
      diagnosticSessionActive: diagnosticSessionActive,
    );
  }
}

class _ControlledNetworkNotifier extends NetworkConnectivityNotifier {
  _ControlledNetworkNotifier(this.initial);

  final NetworkAvailability initial;

  @override
  NetworkConnectivityState build() =>
      NetworkConnectivityState(availability: initial);

  void setAvailability(NetworkAvailability availability) {
    if (state.availability == availability) return;
    state = NetworkConnectivityState(
      availability: availability,
      transitionId: state.transitionId + 1,
    );
  }
}

class _MemoryStorage extends SecureStorage {
  _MemoryStorage() : super(const FlutterSecureStorage());

  String? token = 'member-jwt';
  String? userId = '42';
  String? account = 'member';
  String balance = '2000';
  bool delayReads = false;
  bool failClear = false;
  Completer<void>? _gate;

  void releaseReads() {
    delayReads = false;
    _gate?.complete();
    _gate = null;
  }

  Future<void> _maybeDelay() async {
    if (!delayReads) return;
    _gate ??= Completer<void>();
    await _gate!.future;
  }

  @override
  Future<String?> getAuthToken() async {
    await _maybeDelay();
    return token;
  }

  @override
  Future<String?> getCsrfToken() async => 'csrf-token';

  @override
  Future<String?> getUserId() async => userId;

  @override
  Future<String?> getAccount() async => account;

  @override
  Future<String?> getDisplayName() async => 'Member';

  @override
  Future<String> getBalance() async => balance;

  @override
  Future<bool> getTrialUser() async => false;

  @override
  Future<void> setAccount(String? value) async => account = value;

  @override
  Future<void> setBalance(String? value) async => balance = value ?? '0';

  @override
  Future<void> setTrialUser(bool trialUser) async {}

  @override
  Future<void> clearSession() async {
    if (failClear) {
      throw StateError('clear failed');
    }
    token = null;
    userId = null;
    account = null;
    balance = '0';
  }
}

class _AppPreload extends LobbyPreloadNotifier {
  @override
  LobbySnapshot build() => const LobbySnapshot(
    games: [
      {'id': 2, 'type': 'BACCARAT'},
    ],
    desks: [
      {
        'id': 4,
        'game_id': 2,
        'name': 'A1',
        'game': {'type': 'BACCARAT', 'name': '百家乐'},
        'results': [
          {'round_id': 1, 'key': 'banker'},
        ],
      },
    ],
    cameras: [],
    parameterSettings: [],
    failures: [],
  );
}

class _AppClient extends http.BaseClient {
  Completer<void>? holdRoom;
  Completer<void>? holdVerify;
  Completer<void>? holdProfile;
  Completer<void>? holdLogout;
  Completer<void>? holdChangePassword;
  int verifyStatus = 200;
  int logoutCalls = 0;
  int changePasswordCalls = 0;
  String profileAccount = 'member';
  String profileBalance = '2000';
  final rooms = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (request.method == 'PATCH' && path.endsWith('/user/room')) {
      if (holdRoom != null) await holdRoom!.future;
      if (request is http.Request) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        rooms.add('${body['room']}');
      }
      return _json({'success': true});
    }
    if (path.endsWith('/auth/player_verify')) {
      if (holdVerify != null) await holdVerify!.future;
      if (verifyStatus != 200) {
        return _json({
          'success': false,
          'error': 'TOKEN_INVALID',
          'message': '登录状态已失效',
        }, status: verifyStatus);
      }
      return _json({'success': true, 'data': {}});
    }
    if (path.endsWith('/auth/player_logout')) {
      logoutCalls++;
      if (holdLogout != null) await holdLogout!.future;
      return _json({'success': true});
    }
    if (request.method == 'PUT' && path.endsWith('/user/change_password')) {
      changePasswordCalls++;
      if (holdChangePassword != null) await holdChangePassword!.future;
      return _json({'success': true});
    }
    if (path.endsWith('/user/profile')) {
      if (holdProfile != null) await holdProfile!.future;
      return _json({
        'success': true,
        'data': {
          'user': {
            'id': 42,
            'account': profileAccount,
            'balance': profileBalance,
          },
        },
      });
    }
    if (path.endsWith('/user/desks')) {
      return _json({
        'success': true,
        'data': {
          'desks': [_deskJson(id: 4, name: 'A1')],
        },
      });
    }
    if (path.contains('/user/results_by_desk/')) {
      return _json({
        'success': true,
        'data': {
          'results': [
            {'id': 1, 'key': 'player', 'name': '闲', 'ratio': 1, 'position': 1},
            {
              'id': 2,
              'key': 'banker',
              'name': '庄',
              'ratio': 0.95,
              'position': 2,
            },
            {'id': 3, 'key': 'tie', 'name': '和', 'ratio': 8, 'position': 3},
          ],
        },
      });
    }
    if (path.contains('/user/last_round_status/')) {
      return _json({
        'success': true,
        'data': {
          'lastRound': {'status': 'active', 'id': 2},
          'remaining_seconds': 0,
        },
      });
    }
    if (path.contains('/user/confirm_bets/')) {
      return _json({
        'success': true,
        'data': {'confirmedBets': const {}, 'totalBetAmount': 0},
      });
    }
    if (path.contains('/user/round_pool_totals/')) {
      return _json({
        'success': true,
        'data': {
          'round_id': 2,
          'pool_type': 'baccarat',
          'totals': const {},
          'display_totals': const {},
        },
      });
    }
    if (path.contains('/desk') || path.contains('/user/')) {
      return _json({
        'success': true,
        'data': {
          'desk': _deskJson(id: 4, name: 'A1'),
          'user': {'id': 42, 'account': 'member', 'balance': 2000},
        },
      });
    }
    return _json({'success': true, 'data': const <String, dynamic>{}});
  }

  Map<String, Object?> _deskJson({required int id, required String name}) {
    return {
      'id': id,
      'name': name,
      'game_id': 2,
      'game': {'id': 2, 'type': 'BACCARAT', 'name': '百家乐'},
      'desk_type': 'baccarat',
      'status': 'active',
      'online_betting_count_down': 20,
      'min_bet': 10,
      'max_bet': 50000,
      'last_session': {'id': 90, 'session_no': 24933},
      'last_round': {
        'id': 2,
        'round_no': 1,
        'status': 'active',
        'remaining_seconds': 0,
      },
      'results': const [],
      'cameras': const [],
    };
  }

  http.StreamedResponse _json(Map<String, dynamic> body, {int status = 200}) {
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
      status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }
}

class _FakeSocket implements LobbySocketConnection {
  final Map<String, List<void Function(dynamic)>> _listeners = {};
  final List<void Function(String, dynamic)> _any = [];
  @override
  bool connected = false;

  @override
  void connect() {
    connected = true;
    trigger('connect');
  }

  @override
  void disconnect() {
    connected = false;
    trigger('disconnect', 'io client disconnect');
  }

  @override
  void dispose() {
    _listeners.clear();
    _any.clear();
  }

  @override
  void emit(String event, [dynamic data]) {}

  @override
  void on(String event, void Function(dynamic) handler) {
    _listeners.putIfAbsent(event, () => []).add(handler);
  }

  @override
  void off(String event, void Function(dynamic) handler) {
    _listeners[event]?.remove(handler);
  }

  @override
  void onAny(void Function(String event, dynamic payload) handler) {
    _any.add(handler);
  }

  @override
  void offAny(void Function(String event, dynamic payload) handler) {
    _any.remove(handler);
  }

  @override
  void onManagerEvent(String event, void Function(dynamic) handler) {}

  @override
  void offManagerEvent(String event, void Function(dynamic) handler) {}

  void trigger(String event, [dynamic payload]) {
    if (event == 'connect') connected = true;
    if (event == 'disconnect') connected = false;
    for (final handler in List.of(_listeners[event] ?? const [])) {
      handler(payload);
    }
    for (final handler in List.of(_any)) {
      handler(event, payload);
    }
  }
}
