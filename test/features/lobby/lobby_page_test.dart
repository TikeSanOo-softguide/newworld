import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:newsworld/core/network/api_client.dart';
import 'package:newsworld/core/network/network_connectivity.dart';
import 'package:newsworld/core/router/app_router.dart';
import 'package:newsworld/core/storage/local_storage.dart';
import 'package:newsworld/core/storage/secure_storage.dart';
import 'package:newsworld/features/auth/authenticated_session_host.dart';
import 'package:newsworld/features/auth/no_bet_auto_logout_watcher.dart';
import 'package:newsworld/features/game_detail/game_table_detail_page.dart';
import 'package:newsworld/features/lobby/lobby_page.dart';
import 'package:newsworld/features/lobby/realtime/lobby_socket_service.dart';
import 'package:newsworld/features/preload/lobby_preload.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../game_detail/detail_characterization_harness.dart';

class _LobbyStorage extends SecureStorage {
  _LobbyStorage() : super(const FlutterSecureStorage());

  @override
  Future<String?> getAuthToken() async => 'member-jwt';

  @override
  Future<String?> getCsrfToken() async => 'csrf-token';

  @override
  Future<String?> getAccount() async => 'member';

  @override
  Future<String> getBalance() async => '2000';

  @override
  Future<bool> getTrialUser() async => false;

  @override
  Future<void> setAccount(String? account) async {}

  @override
  Future<void> setBalance(String? balance) async {}

  @override
  Future<void> setTrialUser(bool value) async {}
}

class _LobbyPreload extends LobbyPreloadNotifier {
  _LobbyPreload(this.snapshot);

  final LobbySnapshot snapshot;

  @override
  LobbySnapshot build() => snapshot;
}

class _RetryPreload implements PreloadLoader {
  _RetryPreload(this.snapshot);

  LobbySnapshot snapshot;
  int loadCalls = 0;

  @override
  Future<LobbySnapshot> load({
    required void Function(int completed, int total) onProgress,
  }) async {
    loadCalls += 1;
    onProgress(4, 4);
    return snapshot;
  }
}

class _LobbyClient extends http.BaseClient {
  Completer<void>? holdProfile;
  int profileCalls = 0;
  int profileFailuresRemaining = 0;
  int lastRoundFailuresRemaining = 0;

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
      profileCalls += 1;
      final gate = holdProfile;
      if (gate != null && !gate.isCompleted) {
        await gate.future;
      }
      if (profileFailuresRemaining > 0) {
        profileFailuresRemaining -= 1;
        return _json({
          'success': false,
          'message': '会员资料加载失败',
        }, status: 500);
      }
      return _json({
        'success': true,
        'data': {
          'user': {'id': 42, 'account': 'member', 'balance': 2000},
        },
      });
    }
    if (path.contains('/user/last_round_status/')) {
      if (lastRoundFailuresRemaining > 0) {
        lastRoundFailuresRemaining -= 1;
        return _json({
          'success': false,
          'message': '桌台状态加载失败',
        }, status: 500);
      }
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
            _desk(id: 4, name: 'A1', type: 'BACCARAT'),
            _desk(id: 6, name: 'L1', type: 'LONGHU'),
            _desk(id: 7, name: 'R1', type: 'ROULETTE'),
          ],
        },
      });
    }
    final results = RegExp(r'/user/results_by_desk/(\d+)$').firstMatch(path);
    if (results != null) {
      final deskId = int.parse(results.group(1)!);
      return _json({
        'success': true,
        'data': {
          'results': deskId == 6
              ? const [
                  {
                    'id': 11,
                    'key': 'dragon',
                    'name': '龙',
                    'ratio': 0.97,
                    'position': 1,
                  },
                  {
                    'id': 12,
                    'key': 'tie',
                    'name': '和',
                    'ratio': 8,
                    'position': 2,
                  },
                  {
                    'id': 13,
                    'key': 'tiger',
                    'name': '虎',
                    'ratio': 0.97,
                    'position': 3,
                  },
                ]
              : const [
                  {
                    'id': 1,
                    'key': 'player',
                    'name': '闲',
                    'ratio': 1,
                    'position': 1,
                  },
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
    return _json({'success': true, 'data': const <String, dynamic>{}});
  }

  Map<String, Object?> _desk({
    required int id,
    required String name,
    required String type,
  }) {
    return {
      'id': id,
      'name': name,
      'game_id': type == 'LONGHU' ? 9 : (type == 'ROULETTE' ? 11 : 2),
      'game': {
        'id': type == 'LONGHU' ? 9 : (type == 'ROULETTE' ? 11 : 2),
        'type': type,
        'name': type == 'LONGHU' ? '龙虎' : (type == 'ROULETTE' ? '轮盘' : '百家乐'),
      },
      'desk_type': 'baccarat',
      'status': 'active',
      'online_betting_count_down': 20,
      'min_bet': 10,
      'max_bet': 50000,
      'session': {'id': 90, 'session_no': 24933},
      'last_round': {
        'id': 2,
        'round_no': 1,
        'status': 'active',
        'remaining_seconds': 0,
      },
      'results': [
        {
          'round_id': 1,
          'key': type == 'LONGHU' ? 'dragon' : 'banker',
        },
      ],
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

const _populatedSnapshot = LobbySnapshot(
  games: [
    {'id': 2, 'type': 'BACCARAT', 'name': '百家乐', 'position': 1},
    {'id': 9, 'type': 'LONGHU', 'name': '龙虎', 'position': 2},
    {'id': 11, 'type': 'ROULETTE', 'name': '轮盘', 'position': 3},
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
    {
      'id': 6,
      'game_id': 9,
      'name': 'L1',
      'game': {'type': 'LONGHU', 'name': '龙虎'},
      'results': [
        {'round_id': 1, 'key': 'dragon'},
      ],
    },
    {
      'id': 7,
      'game_id': 11,
      'name': 'R1',
      'game': {'type': 'ROULETTE', 'name': '轮盘'},
      'results': [],
    },
  ],
  cameras: [],
  parameterSettings: [],
  failures: [],
);

class _LobbyHarness {
  _LobbyHarness({
    required this.client,
    required this.preload,
    required this.container,
  });

  final _LobbyClient client;
  final _RetryPreload preload;
  final ProviderContainer container;
}

Future<_LobbyHarness> _openLobby(
  WidgetTester tester, {
  LobbySnapshot snapshot = _populatedSnapshot,
  bool holdProfile = false,
  int profileFailuresRemaining = 0,
}) async {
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
  final client = _LobbyClient()
    ..profileFailuresRemaining = profileFailuresRemaining;
  if (holdProfile) client.holdProfile = Completer<void>();
  final preload = _RetryPreload(snapshot);
  final router = GoRouter(
    initialLocation: AppRoutes.lobby,
    routes: [
      ShellRoute(
        builder: (context, state, child) =>
            AuthenticatedSessionHost(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.lobby,
            builder: (context, state) => const LobbyPage(),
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

  final container = ProviderContainer(
    overrides: [
      apiClientProvider.overrideWithValue(
        ApiClient(client: client, baseUrl: 'https://api.example.test/api'),
      ),
      secureStorageProvider.overrideWithValue(_LobbyStorage()),
      lobbySocketServiceProvider.overrideWithValue(service),
      lobbyPreloadProvider.overrideWith(() => _LobbyPreload(snapshot)),
      preloadLoaderProvider.overrideWithValue(preload),
      networkConnectivityProvider.overrideWith(
        () => DetailCharNetwork(NetworkAvailability.online),
      ),
      sharedPreferencesProvider.overrideWithValue(preferences),
    ],
  );
  addTearDown(container.dispose);
  container
      .read(noBetAutoLogoutWatcherProvider.notifier)
      .startSession(token: 'member-jwt', memberUserId: 42);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump();
  return _LobbyHarness(client: client, preload: preload, container: container);
}

Future<void> _settleLobby(WidgetTester tester) async {
  for (var index = 0; index < 16; index++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  testWidgets('first paint uses the current preload snapshot while profile loads', (
    tester,
  ) async {
    final harness = await _openLobby(tester, holdProfile: true);

    expect(find.byType(LobbyPage), findsOneWidget);
    expect(find.text('A1'), findsOneWidget);
    expect(harness.client.profileCalls, 1);

    harness.client.holdProfile!.complete();
    await _settleLobby(tester);
    expect(find.text('用户：member'), findsOneWidget);
  });

  testWidgets('empty preload shows the empty classification state', (
    tester,
  ) async {
    await _openLobby(tester, snapshot: LobbySnapshot.empty);
    await _settleLobby(tester);

    expect(find.text('暂无游戏分类'), findsOneWidget);
    expect(find.text('重试'), findsNothing);
  });

  testWidgets('games without desks show the empty table state', (tester) async {
    await _openLobby(
      tester,
      snapshot: const LobbySnapshot(
        games: [
          {'id': 2, 'type': 'BACCARAT', 'name': '百家乐', 'position': 1},
        ],
        desks: [],
        cameras: [],
        parameterSettings: [],
        failures: [],
      ),
    );
    await _settleLobby(tester);

    expect(find.text('暂无可用台桌'), findsOneWidget);
  });

  testWidgets('profile errors show retry and recover after a successful reload', (
    tester,
  ) async {
    final harness = await _openLobby(tester, profileFailuresRemaining: 1);
    await _settleLobby(tester);

    expect(find.text('会员资料加载失败'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    await tester.tap(find.text('重试'));
    await _settleLobby(tester);

    expect(find.text('会员资料加载失败'), findsNothing);
    expect(find.text('A1'), findsOneWidget);
    expect(harness.client.profileCalls, greaterThanOrEqualTo(2));
  });

  testWidgets('preload failures show retry and reload lobby data', (tester) async {
    const failed = LobbySnapshot(
      games: [],
      desks: [],
      cameras: [],
      parameterSettings: [],
      failures: ['games', 'desks'],
    );
    final harness = await _openLobby(tester, snapshot: failed);
    await _settleLobby(tester);

    expect(find.text('大厅数据加载失败'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    harness.preload.snapshot = _populatedSnapshot;
    await tester.tap(find.text('重试'));
    await _settleLobby(tester);

    expect(harness.preload.loadCalls, 1);
    expect(find.text('大厅数据加载失败'), findsNothing);
    expect(find.text('A1'), findsOneWidget);
  });

  testWidgets('LONGHU lobby desks open the shared table detail route', (
    tester,
  ) async {
    await _openLobby(tester);
    await _settleLobby(tester);

    await tester.tap(find.text('L1'));
    await _settleLobby(tester);
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(GameTableDetailPage), findsOneWidget);
    expect(find.byKey(const ValueKey('bet-zone-dragon')), findsOneWidget);
  });

  testWidgets('unsupported games stay in lobby with the mobile notice', (
    tester,
  ) async {
    await _openLobby(tester);
    await _settleLobby(tester);

    await tester.tap(find.text('R1'));
    await tester.pump();

    expect(find.text('该游戏暂不支持移动端牌桌'), findsOneWidget);
    expect(find.byType(GameTableDetailPage), findsNothing);
    expect(find.byType(LobbyPage), findsOneWidget);
  });
}
