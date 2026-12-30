import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:newsworld/app.dart';
import 'package:newsworld/core/network/api_client.dart';
import 'package:newsworld/core/network/network_connectivity.dart';
import 'package:newsworld/core/storage/local_storage.dart';
import 'package:newsworld/core/storage/secure_storage.dart';
import 'package:newsworld/features/auth/auth_service.dart';
import 'package:newsworld/features/auth/authenticated_session_host.dart';
import 'package:newsworld/features/auth/login_page.dart';
import 'package:newsworld/features/auth/no_bet_auto_logout_watcher.dart';
import 'package:newsworld/features/loading/loading_page.dart';
import 'package:newsworld/features/lobby/lobby_page.dart';
import 'package:newsworld/features/lobby/realtime/lobby_socket_service.dart';
import 'package:newsworld/features/preload/lobby_preload.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'features/game_detail/detail_characterization_harness.dart';

class _StartupPreload implements PreloadLoader {
  @override
  Future<LobbySnapshot> load({
    required void Function(int completed, int total) onProgress,
  }) async {
    onProgress(4, 4);
    return const LobbySnapshot(
      games: [
        {'id': 2, 'type': 'BACCARAT', 'name': '百家乐', 'position': 1},
        {'id': 9, 'type': 'LONGHU', 'name': '龙虎', 'position': 2},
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
}

class _StartupStorage extends SecureStorage {
  _StartupStorage({required this.hasSession})
    : super(const FlutterSecureStorage());

  final bool hasSession;

  @override
  Future<String?> getAuthToken() async => hasSession ? 'member-jwt' : null;

  @override
  Future<String?> getAuthOrigin() async =>
      hasSession ? 'https://api.example.test' : null;

  @override
  Future<String?> getUserId() async => hasSession ? '42' : null;

  @override
  Future<String?> getCsrfToken() async => hasSession ? 'csrf-token' : null;

  @override
  Future<String?> getAccount() async => hasSession ? 'member' : null;

  @override
  Future<String> getBalance() async => hasSession ? '2000' : '0';

  @override
  Future<bool> getTrialUser() async => false;

  @override
  Future<bool> getOldUserFlag() async => true;

  @override
  Future<void> clearSession() async {}
}

class _StartupClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (path.endsWith('/auth/player_verify')) {
      return _json({'success': true, 'data': <String, dynamic>{}});
    }
    if (path.endsWith('/user/room')) {
      return _json({'success': true});
    }
    if (path.endsWith('/user/profile')) {
      return _json({
        'success': true,
        'data': {
          'user': {'id': 42, 'account': 'member', 'balance': 2000},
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
    if (path.endsWith('/user/desks')) {
      return _json({
        'success': true,
        'data': {
          'desks': [
            {
              'id': 4,
              'name': 'A1',
              'game_id': 2,
              'game': {'id': 2, 'type': 'BACCARAT', 'name': '百家乐'},
              'results': [
                {'round_id': 1, 'key': 'banker'},
              ],
              'session': {'id': 90},
              'last_round': {'id': 2, 'status': 'active'},
            },
          ],
        },
      });
    }
    return _json({'success': true, 'data': const <String, dynamic>{}});
  }

  http.StreamedResponse _json(Map<String, dynamic> body) {
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
      200,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }
}

Future<void> _pumpApp(WidgetTester tester, {required bool hasSession}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final socket = DetailCharSocket();
  final service = LobbySocketService(
    apiBaseUrl: 'https://api.example.test/api',
    socketFactory: (_, _) => socket,
  );
  addTearDown(service.dispose);
  final storage = _StartupStorage(hasSession: hasSession);
  final api = ApiClient(
    client: _StartupClient(),
    baseUrl: 'https://api.example.test/api',
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        secureStorageProvider.overrideWithValue(storage),
        apiClientProvider.overrideWithValue(api),
        lobbySocketServiceProvider.overrideWithValue(service),
        preloadLoaderProvider.overrideWithValue(_StartupPreload()),
        networkConnectivityProvider.overrideWith(
          () => DetailCharNetwork(NetworkAvailability.online),
        ),
        authServiceProvider.overrideWith((ref) {
          return AuthService(
            apiClient: api,
            secureStorage: storage,
            localStorage: LocalStorage(preferences),
            lobbySocketService: service,
            noBetAutoLogoutWatcher: ref.read(
              noBetAutoLogoutWatcherProvider.notifier,
            ),
          );
        }),
      ],
      child: const NewsworldApp(),
    ),
  );
  await tester.pump();
}

Future<void> _finishStartup(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 280));
  for (var index = 0; index < 12; index++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  testWidgets('NewsworldApp starts on LoadingPage', (tester) async {
    await _pumpApp(tester, hasSession: false);

    expect(find.byType(LoadingPage), findsOneWidget);
    expect(find.byType(LoginPage), findsNothing);
    expect(find.byType(LobbyPage), findsNothing);

    await _finishStartup(tester);
    expect(find.byType(LoginPage), findsOneWidget);
  });

  testWidgets('startup without a session routes to LoginPage', (tester) async {
    await _pumpApp(tester, hasSession: false);
    await _finishStartup(tester);

    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.byType(AuthenticatedSessionHost), findsNothing);
    expect(find.byType(LobbyPage), findsNothing);
  });

  testWidgets('startup with a restored session opens the authenticated lobby', (
    tester,
  ) async {
    await _pumpApp(tester, hasSession: true);
    await _finishStartup(tester);

    expect(find.byType(LobbyPage), findsOneWidget);
    expect(find.byType(AuthenticatedSessionHost), findsOneWidget);
    expect(find.byType(LoginPage), findsNothing);
    expect(find.text('A1'), findsOneWidget);
  });
}
