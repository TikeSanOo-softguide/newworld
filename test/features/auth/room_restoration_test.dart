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
import 'package:newsworld/core/storage/secure_storage.dart';
import 'package:newsworld/features/auth/authenticated_session_host.dart';
import 'package:newsworld/features/auth/no_bet_auto_logout_watcher.dart';
import 'package:newsworld/features/lobby/realtime/lobby_socket_service.dart';

void main() {
  test('room restoration follows the visible route', () {
    expect(roomForVisibleRoute(path: AppRoutes.lobby, activeDeskId: 7), 'home');
    expect(roomForVisibleRoute(path: '/lobby/desk/4', activeDeskId: 8), '8');
    expect(
      roomForVisibleRoute(path: '/lobby/desk/4', activeDeskId: null),
      'home',
    );
    expect(
      roomForVisibleRoute(path: AppRoutes.agreement, activeDeskId: 7),
      isNull,
    );
  });

  testWidgets('lobby recovery restores home even if a desk is still stored', (
    tester,
  ) async {
    final harness = await _openHost(tester, location: AppRoutes.lobby);
    harness.container
        .read(noBetAutoLogoutWatcherProvider.notifier)
        .startSession(token: 'member-jwt', memberUserId: 42);
    harness.container
        .read(noBetAutoLogoutWatcherProvider.notifier)
        .setActiveDesk(7);
    await tester.pump();

    await _recoverNetwork(tester, harness);

    expect(harness.client.rooms, contains('home'));
    expect(harness.client.rooms, isNot(contains('7')));
  });

  testWidgets('detail recovery restores the current loaded desk', (
    tester,
  ) async {
    final harness = await _openHost(
      tester,
      location: '${AppRoutes.baccaratDetail}/4',
    );
    harness.container
        .read(noBetAutoLogoutWatcherProvider.notifier)
        .startSession(token: 'member-jwt', memberUserId: 42);
    harness.container
        .read(noBetAutoLogoutWatcherProvider.notifier)
        .setActiveDesk(8);
    await tester.pump();

    await _recoverNetwork(tester, harness);

    expect(harness.client.rooms, contains('8'));
    expect(harness.client.rooms, isNot(contains('4')));
  });
}

Future<void> _recoverNetwork(WidgetTester tester, _HostHarness harness) async {
  harness.network.setAvailability(NetworkAvailability.offline);
  await tester.pump();
  harness.client.rooms.clear();
  harness.network.setAvailability(NetworkAvailability.online);
  await tester.pump();
  await tester.pump();
}

Future<_HostHarness> _openHost(
  WidgetTester tester, {
  required String location,
}) async {
  final socket = _HostSocket();
  final service = LobbySocketService(
    apiBaseUrl: 'https://api.example.test/api',
    socketFactory: (_, _) => socket,
  );
  final client = _RoomClient();
  final network = _ControlledNetworkNotifier(NetworkAvailability.online);
  final router = GoRouter(
    initialLocation: location,
    routes: [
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
            builder: (context, state) => const Text('Detail'),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  addTearDown(service.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(
          ApiClient(client: client, baseUrl: 'https://api.example.test/api'),
        ),
        secureStorageProvider.overrideWithValue(_HostStorage()),
        lobbySocketServiceProvider.overrideWithValue(service),
        networkConnectivityProvider.overrideWith(() => network),
        appRouterProvider.overrideWithValue(router),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(AuthenticatedSessionHost)),
  );
  return _HostHarness(client: client, container: container, network: network);
}

class _HostHarness {
  const _HostHarness({
    required this.client,
    required this.container,
    required this.network,
  });

  final _RoomClient client;
  final ProviderContainer container;
  final _ControlledNetworkNotifier network;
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

class _RoomClient extends http.BaseClient {
  final rooms = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.method == 'PATCH' &&
        request.url.path.endsWith('/user/room') &&
        request is http.Request) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      rooms.add('${body['room']}');
    }
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode('{"success":true}')),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}

class _HostStorage extends SecureStorage {
  _HostStorage() : super(const FlutterSecureStorage());

  @override
  Future<String?> getAuthToken() async => 'member-jwt';

  @override
  Future<String?> getCsrfToken() async => 'csrf-token';

  @override
  Future<String?> getUserId() async => '42';
}

class _HostSocket implements LobbySocketConnection {
  bool _connected = false;

  @override
  bool get connected => _connected;

  @override
  void connect() => _connected = true;

  @override
  void disconnect() => _connected = false;

  @override
  void dispose() {}

  @override
  void emit(String event, [dynamic data]) {}

  @override
  void on(String event, void Function(dynamic) handler) {}

  @override
  void off(String event, void Function(dynamic) handler) {}

  @override
  void onAny(void Function(String event, dynamic payload) handler) {}

  @override
  void offAny(void Function(String event, dynamic payload) handler) {}

  @override
  void onManagerEvent(String event, void Function(dynamic) handler) {}

  @override
  void offManagerEvent(String event, void Function(dynamic) handler) {}
}
