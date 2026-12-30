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
import 'package:newsworld/features/auth/auth_service.dart';
import 'package:newsworld/features/auth/authenticated_session_host.dart';
import 'package:newsworld/features/auth/no_bet_auto_logout_watcher.dart';
import 'package:newsworld/features/game_detail/game_table_detail_page.dart';
import 'package:newsworld/features/lobby/realtime/lobby_socket_service.dart';
import 'package:newsworld/features/lobby/realtime/lobby_watch_set.dart';
import 'package:newsworld/features/lobby/realtime/monotonic_clock.dart';
import 'package:newsworld/features/preload/lobby_preload.dart';
import 'package:shared_preferences/shared_preferences.dart';

const detailCharCameras = <Map<String, Object?>>[
  {
    'id': 11,
    'desk_id': 4,
    'camera_no': '01',
    'url': 'https://camera.example.test/hls/desk4-full/index.m3u8',
  },
  {
    'id': 12,
    'desk_id': 4,
    'camera_no': '02',
    'url': 'https://camera.example.test/hls/desk4-card/index.m3u8',
  },
  {
    'id': 15,
    'desk_id': 5,
    'camera_no': '01',
    'url': 'https://camera.example.test/hls/desk5-full/index.m3u8',
  },
  {
    'id': 21,
    'desk_id': 6,
    'camera_no': '01',
    'url': 'https://camera.example.test/hls/desk6-full/index.m3u8',
  },
  {
    'id': 1,
    'desk_id': null,
    'camera_no': '01',
    'url': 'https://camera.example.test/hls/hall-1/index.m3u8',
  },
  {
    'id': 2,
    'desk_id': null,
    'camera_no': '02',
    'url': 'https://camera.example.test/hls/hall-2/index.m3u8',
  },
];

class DetailCharDeskClock {
  const DetailCharDeskClock({
    this.status = 'active',
    this.remainingSeconds = 0,
    this.sessionId = 90,
    this.roundId = 2,
    this.bettingSeconds = 20,
  });

  final String status;
  final int remainingSeconds;
  final int sessionId;
  final int roundId;
  final int bettingSeconds;

  DetailCharDeskClock copyWith({
    String? status,
    int? remainingSeconds,
    int? sessionId,
    int? roundId,
    int? bettingSeconds,
  }) {
    return DetailCharDeskClock(
      status: status ?? this.status,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      sessionId: sessionId ?? this.sessionId,
      roundId: roundId ?? this.roundId,
      bettingSeconds: bettingSeconds ?? this.bettingSeconds,
    );
  }
}

class DetailCharMonotonicClock implements MonotonicClock {
  @override
  Duration elapsed = Duration.zero;
}

class DetailCharHarness {
  DetailCharHarness({
    required this.client,
    required this.container,
    required this.service,
    required this.socket,
    required this.network,
    required this.router,
    this.clock,
  });

  final DetailCharClient client;
  final ProviderContainer container;
  final LobbySocketService service;
  final DetailCharSocket socket;
  final DetailCharNetwork network;
  final GoRouter? router;
  final DetailCharMonotonicClock? clock;

  NoBetAutoLogoutState get watcher =>
      container.read(noBetAutoLogoutWatcherProvider);

  int? get watchDeskId => container.read(lobbyWatchSetProvider).detailDeskId;

  void emitDeskTimer(int deskId, int remainingSeconds) {
    socket.trigger('desk:$deskId:updateTimer', remainingSeconds);
  }

  void emitDeskStatus(int deskId, String status) {
    socket.trigger('desk:$deskId:updateStatus', status);
  }

  void emitDeskPool(
    int deskId, {
    required int roundId,
    required Map<String, num> totals,
  }) {
    socket.trigger('desk:$deskId:roundPoolTotals', {
      'round_id': roundId,
      'pool_type': 'baccarat',
      'totals': totals,
      'display_totals': totals,
    });
  }

  void emitDeskShoeFinished(int deskId) {
    socket.trigger('desk:$deskId:finish-session', {'session_id': 3});
  }
}

Future<DetailCharHarness> openDetailChar(
  WidgetTester tester, {
  int deskId = 4,
  bool useHost = false,
  bool holdInitialLoad = false,
  bool includeCameras = false,
  bool useFakeClock = false,
  Map<int, DetailCharDeskClock>? deskClocks,
  Map<String, Object> preferenceValues = const {},
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  SharedPreferences.setMockInitialValues(preferenceValues);
  final preferences = await SharedPreferences.getInstance();
  final socket = DetailCharSocket();
  final service = LobbySocketService(
    apiBaseUrl: 'https://api.example.test/api',
    socketFactory: (_, _) => socket,
  );
  final client = DetailCharClient();
  if (deskClocks != null) {
    client.clocks.addAll(deskClocks);
  }
  if (holdInitialLoad) {
    client.holdDesks = Completer<void>();
  }
  final network = DetailCharNetwork(NetworkAvailability.online);
  final clock = useFakeClock ? DetailCharMonotonicClock() : null;

  addTearDown(service.dispose);
  if (!useHost) {
    service.connect(
      token: 'member-jwt',
      deskIds: [
        4,
        5,
        6,
        if (deskClocks?.containsKey(7) == true) 7,
      ],
    );
  }

  final router = useHost
      ? GoRouter(
          initialLocation: '${AppRoutes.baccaratDetail}/$deskId',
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
                  builder: (context, state) => const Text('Lobby'),
                ),
                GoRoute(
                  path: '${AppRoutes.baccaratDetail}/:deskId',
                  name: 'gameTableDetail',
                  builder: (context, state) => GameTableDetailPage(
                    deskId:
                        int.tryParse(state.pathParameters['deskId'] ?? '') ?? 0,
                  ),
                ),
              ],
            ),
          ],
        )
      : GoRouter(
          initialLocation: '${AppRoutes.baccaratDetail}/$deskId',
          routes: [
            GoRoute(
              path: AppRoutes.lobby,
              builder: (context, state) => const Text('Lobby'),
            ),
            GoRoute(
              path: '${AppRoutes.baccaratDetail}/:deskId',
              builder: (context, state) => GameTableDetailPage(
                deskId: int.tryParse(state.pathParameters['deskId'] ?? '') ?? 0,
              ),
            ),
          ],
        );
  addTearDown(router.dispose);

  final container = ProviderContainer(
    overrides: [
      apiClientProvider.overrideWithValue(
        ApiClient(client: client, baseUrl: 'https://api.example.test/api'),
      ),
      secureStorageProvider.overrideWithValue(DetailCharStorage()),
      lobbySocketServiceProvider.overrideWithValue(service),
      lobbyPreloadProvider.overrideWith(
        () => DetailCharPreload(
          includeCameras: includeCameras,
          clocks: deskClocks,
        ),
      ),
      networkConnectivityProvider.overrideWith(() => network),
      appRouterProvider.overrideWithValue(router),
      sharedPreferencesProvider.overrideWithValue(preferences),
      if (clock != null) monotonicClockProvider.overrideWithValue(clock),
    ],
  );
  addTearDown(container.dispose);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(Duration.zero);
  });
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
  if (!holdInitialLoad) {
    await settleDetailPumps(tester);
  } else {
    await tester.pump();
  }

  return DetailCharHarness(
    client: client,
    container: container,
    service: service,
    socket: socket,
    network: network,
    router: router,
    clock: clock,
  );
}

Future<void> tickDetailClock(
  WidgetTester tester,
  DetailCharHarness harness, {
  int seconds = 1,
}) async {
  final clock = harness.clock;
  if (clock == null) {
    throw StateError('tickDetailClock requires useFakeClock: true');
  }
  for (var index = 0; index < seconds; index++) {
    clock.elapsed += const Duration(seconds: 1);
    await tester.pump(const Duration(seconds: 1));
  }
}

Future<void> openDetailTableDrawer(WidgetTester tester) async {
  await tester.tap(find.byTooltip('切换台桌'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
  await settleDetailPumps(tester);
}

Future<void> closeDetailTableDrawer(WidgetTester tester) async {
  final edge = find.byKey(const ValueKey('table-switch-edge-button'));
  if (edge.evaluate().isNotEmpty) {
    await tester.tap(edge);
  } else {
    await tester.tap(find.byKey(const ValueKey('table-switch-panel')));
  }
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> switchDetailDesk(
  WidgetTester tester,
  String label, {
  String? tab,
}) async {
  await tester.tap(find.byTooltip('切换台桌'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
  if (tab != null) {
    await tester.tap(find.byKey(ValueKey('desk-tab-$tab')));
    await tester.pump();
  }
  await tester.tap(find.text(label));
  await settleDetailPumps(tester);
}

Future<void> settleDetailPumps(WidgetTester tester) async {
  for (var index = 0; index < 16; index++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

class DetailCharNetwork extends NetworkConnectivityNotifier {
  DetailCharNetwork(this.initial);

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

class DetailCharClient extends http.BaseClient {
  Completer<void>? holdDesks;
  int? holdResultsDeskId;
  Completer<void>? holdResults;
  bool resultsHoldEntered = false;
  int? holdStatusDeskId;
  Completer<void>? holdStatus;
  bool statusHoldEntered = false;
  final clocks = <int, DetailCharDeskClock>{};
  final poolTotalsByRound = <int, Map<String, num>>{};
  final failDeskIds = <int>{};
  int? desksStatusCode;
  String? desksErrorCode;
  String? desksErrorMessage;
  bool unauthorizedDesks = false;
  bool supersededDesks = false;
  final rooms = <String>[];
  int logoutCalls = 0;
  int desksCalls = 0;
  int confirmBetsCalls = 0;
  int profileCalls = 0;
  int confirmBetsFailRemaining = 0;
  int unfinishedConfirmBetsRemaining = 0;
  bool confirmBetsAlwaysUnfinished = false;
  bool confirmBetsFinished = false;
  int profileFailRemaining = 0;
  num profileBalance = 2000;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (request.method == 'PATCH' && path.endsWith('/user/room')) {
      if (request is http.Request) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        rooms.add('${body['room']}');
      }
      return _json({'success': true});
    }
    if (path.endsWith('/auth/player_verify')) {
      return _json({'success': true, 'data': <String, dynamic>{}});
    }
    if (path.endsWith('/auth/player_logout')) {
      logoutCalls++;
      return _json({'success': true});
    }
    if (path.endsWith('/user/desks')) {
      desksCalls++;
      final gate = holdDesks;
      if (gate != null && !gate.isCompleted) {
        await gate.future;
      }
      if (unauthorizedDesks) {
        return _json({
          'success': false,
          'message': '登录状态已失效，请重新登录',
        }, status: 401);
      }
      if (supersededDesks) {
        return _json({
          'success': false,
          'error': 'SESSION_SUPERSEDED',
          'message': '账号已在其他地方登录',
        }, status: 401);
      }
      if (desksStatusCode != null) {
        return _json({
          'success': false,
          'message': desksErrorMessage ?? '请求失败',
          if (desksErrorCode != null) 'error': desksErrorCode,
        }, status: desksStatusCode!);
      }
      return _json({
        'success': true,
        'data': {
          'desks': [
            deskJson(id: 4, name: 'A1', gameType: 'BACCARAT'),
            deskJson(id: 5, name: 'A2', gameType: 'BACCARAT'),
            deskJson(id: 6, name: 'L1', gameType: 'LONGHU'),
            if (clocks.containsKey(7))
              deskJson(id: 7, name: 'A3', gameType: 'BACCARAT'),
          ],
        },
      });
    }

    final results = RegExp(r'/user/results_by_desk/(\d+)$').firstMatch(path);
    if (results != null) {
      final deskId = int.parse(results.group(1)!);
      if (holdResultsDeskId == deskId) {
        final gate = holdResults;
        if (gate != null && !gate.isCompleted) {
          resultsHoldEntered = true;
          await gate.future;
        }
      }
      if (failDeskIds.contains(deskId)) {
        return _json({'success': false, 'message': '桌台不可用'}, status: 500);
      }
      return _json({
        'success': true,
        'data': {'results': optionsForDesk(deskId)},
      });
    }

    final status = RegExp(r'/user/last_round_status/(\d+)$').firstMatch(path);
    if (status != null) {
      final deskId = int.parse(status.group(1)!);
      if (holdStatusDeskId == deskId) {
        final gate = holdStatus;
        if (gate != null && !gate.isCompleted) {
          statusHoldEntered = true;
          await gate.future;
        }
      }
      final clock = clocks[deskId];
      return _json({
        'success': true,
        'data': {
          'lastRound': {
            'status': clock?.status ?? 'active',
            'id': clock?.roundId ?? 2,
          },
          'remaining_seconds': clock?.remainingSeconds ?? 0,
        },
      });
    }
    if (path.endsWith('/user/profile')) {
      profileCalls++;
      if (profileFailRemaining > 0) {
        profileFailRemaining--;
        return _json({
          'success': false,
          'message': '会员资料暂时不可用',
        }, status: 500);
      }
      return _json({
        'success': true,
        'data': {
          'user': {'id': 42, 'account': 'member', 'balance': profileBalance},
        },
      });
    }
    if (path.contains('/user/confirm_bets/')) {
      confirmBetsCalls++;
      if (confirmBetsFailRemaining > 0) {
        confirmBetsFailRemaining--;
        return _json({
          'success': false,
          'message': '确认投注暂时不可用',
        }, status: 500);
      }
      if (confirmBetsAlwaysUnfinished || unfinishedConfirmBetsRemaining > 0) {
        if (unfinishedConfirmBetsRemaining > 0) {
          unfinishedConfirmBetsRemaining--;
        }
        return _json({
          'success': true,
          'message': 'Confirmed bets fetched successfully',
          'data': {'confirmedBets': const {}, 'totalBetAmount': 0},
        });
      }
      if (confirmBetsFinished) {
        return _json({
          'success': true,
          'message': 'Round finished',
          'data': {'confirmedBets': const {}, 'totalBetAmount': 0},
        });
      }
      return _json({
        'success': true,
        'data': {'confirmedBets': const {}, 'totalBetAmount': 0},
      });
    }
    final pool = RegExp(r'/user/round_pool_totals/(\d+)$').firstMatch(path);
    if (pool != null) {
      final roundId = int.parse(pool.group(1)!);
      final totals = poolTotalsByRound[roundId] ?? const <String, num>{};
      return _json({
        'success': true,
        'data': {
          'round_id': roundId,
          'pool_type': 'baccarat',
          'totals': totals,
          'display_totals': totals,
        },
      });
    }
    return _json({'success': true, 'data': const <String, dynamic>{}});
  }

  List<Map<String, Object?>> optionsForDesk(int deskId) {
    if (deskId == 6) {
      return const [
        {'id': 11, 'key': 'dragon', 'name': '龙', 'ratio': 0.97, 'position': 1},
        {'id': 12, 'key': 'tie', 'name': '和', 'ratio': 8, 'position': 2},
        {'id': 13, 'key': 'tiger', 'name': '虎', 'ratio': 0.97, 'position': 3},
        {
          'id': 14,
          'key': 'dragonOdd',
          'name': '龙单',
          'ratio': 0.75,
          'position': 4,
        },
        {
          'id': 15,
          'key': 'dragonEven',
          'name': '龙双',
          'ratio': 1.05,
          'position': 5,
        },
        {
          'id': 16,
          'key': 'dragonRed',
          'name': '龙红',
          'ratio': 0.9,
          'position': 6,
        },
        {
          'id': 17,
          'key': 'dragonBlack',
          'name': '龙黑',
          'ratio': 0.9,
          'position': 7,
        },
        {
          'id': 18,
          'key': 'tigerBlack',
          'name': '虎黑',
          'ratio': 0.9,
          'position': 8,
        },
        {'id': 19, 'key': 'tigerRed', 'name': '虎红', 'ratio': 0.9, 'position': 9},
        {
          'id': 20,
          'key': 'tigerEven',
          'name': '虎双',
          'ratio': 1.05,
          'position': 10,
        },
        {
          'id': 21,
          'key': 'tigerOdd',
          'name': '虎单',
          'ratio': 0.75,
          'position': 11,
        },
      ];
    }
    return const [
      {'id': 1, 'key': 'player', 'name': '闲', 'ratio': 1, 'position': 1},
      {'id': 2, 'key': 'banker', 'name': '庄', 'ratio': 0.95, 'position': 2},
      {'id': 3, 'key': 'tie', 'name': '和', 'ratio': 8, 'position': 3},
      {'id': 4, 'key': 'playerPair', 'name': '闲对', 'ratio': 11, 'position': 4},
      {'id': 5, 'key': 'bankerPair', 'name': '庄对', 'ratio': 11, 'position': 5},
    ];
  }

  Map<String, Object?> deskJson({
    required int id,
    required String name,
    required String gameType,
  }) {
    final clock = clocks[id];
    return {
      'id': id,
      'name': name,
      'game_id': gameType == 'LONGHU' ? 9 : 2,
      'game': {
        'id': gameType == 'LONGHU' ? 9 : 2,
        'type': gameType,
        'name': gameType == 'LONGHU' ? '龙虎' : '百家乐',
      },
      'desk_type': 'baccarat',
      'status': clock?.status ?? 'active',
      'online_betting_count_down': clock?.bettingSeconds ?? 20,
      'min_bet': 10,
      'max_bet': 50000,
      'session': {'id': clock?.sessionId ?? 90, 'session_no': 24933},
      'last_round': {
        'id': clock?.roundId ?? 2,
        'round_no': 1,
        'status': clock?.status ?? 'active',
        'remaining_seconds': clock?.remainingSeconds ?? 0,
      },
      'results': [
        {
          'round_id': 1,
          'key': gameType == 'LONGHU' ? 'dragon' : 'banker',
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

class DetailCharStorage extends SecureStorage {
  DetailCharStorage() : super(const FlutterSecureStorage());

  String? token = 'member-jwt';
  String? userId = '42';
  String balance = '2000';

  @override
  Future<String?> getAuthToken() async => token;

  @override
  Future<String?> getCsrfToken() async => 'csrf-token';

  @override
  Future<String?> getUserId() async => userId;

  @override
  Future<String> getBalance() async => balance;

  @override
  Future<bool> getTrialUser() async => false;

  @override
  Future<void> setBalance(String? balance) async {
    if (balance != null) this.balance = balance;
  }

  @override
  Future<void> clearSession() async {
    token = null;
    userId = null;
  }
}

class DetailCharPreload extends LobbyPreloadNotifier {
  DetailCharPreload({required this.includeCameras, this.clocks});

  final bool includeCameras;
  final Map<int, DetailCharDeskClock>? clocks;

  @override
  LobbySnapshot build() => LobbySnapshot(
    games: const [
      {'id': 2, 'type': 'BACCARAT'},
      {'id': 9, 'type': 'LONGHU'},
    ],
    desks: [
      _desk(id: 4, name: 'A1', gameId: 2, type: 'BACCARAT', resultKey: 'banker'),
      _desk(id: 5, name: 'A2', gameId: 2, type: 'BACCARAT', resultKey: 'player'),
      _desk(id: 6, name: 'L1', gameId: 9, type: 'LONGHU', resultKey: 'dragon'),
      if (clocks?.containsKey(7) == true)
        _desk(id: 7, name: 'A3', gameId: 2, type: 'BACCARAT', resultKey: 'tie'),
    ],
    cameras: includeCameras ? detailCharCameras : const [],
    parameterSettings: const [],
    failures: const [],
  );

  Map<String, dynamic> _desk({
    required int id,
    required String name,
    required int gameId,
    required String type,
    required String resultKey,
  }) {
    final clock = clocks?[id];
    return {
      'id': id,
      'game_id': gameId,
      'name': name,
      'game': {'type': type, 'name': type == 'LONGHU' ? '龙虎' : '百家乐'},
      'results': [
        {'round_id': 1, 'key': resultKey},
      ],
      if (clock != null) ...{
        'online_betting_count_down': clock.bettingSeconds,
        'session': {'id': clock.sessionId, 'session_no': 24933},
        'last_round': {
          'id': clock.roundId,
          'round_no': 1,
          'status': clock.status,
          'remaining_seconds': clock.remainingSeconds,
        },
      },
    };
  }
}

class DetailCharSocket implements LobbySocketConnection {
  final Map<String, List<void Function(dynamic)>> _listeners = {};
  final List<void Function(String, dynamic)> _any = [];
  bool _connected = false;
  int connectCalls = 0;

  @override
  bool get connected => _connected;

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

  @override
  void connect() {
    connectCalls++;
    _connected = true;
    trigger('connect', null);
  }

  @override
  void disconnect() {
    _connected = false;
    trigger('disconnect', 'io client disconnect');
  }

  @override
  void dispose() {
    _listeners.clear();
    _any.clear();
  }

  @override
  void emit(String event, [dynamic data]) {}

  void trigger(String event, [dynamic data]) {
    final handlers = List<void Function(dynamic)>.from(
      _listeners[event] ?? const [],
    );
    for (final handler in handlers) {
      handler(data);
    }
    for (final handler in List.of(_any)) {
      handler(event, data);
    }
  }
}
