import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import 'api_client.dart';

const _reachabilityCheckInterval = Duration(seconds: 5);
const _reachabilityTimeout = Duration(seconds: 4);

enum NetworkAvailability { unknown, online, offline }

class NetworkConnectivityState {
  const NetworkConnectivityState({
    this.availability = NetworkAvailability.unknown,
    this.transitionId = 0,
  });

  final NetworkAvailability availability;
  final int transitionId;

  bool get isOnline => availability == NetworkAvailability.online;
  bool get isOffline => availability == NetworkAvailability.offline;
}

abstract interface class NetworkStatusSource {
  Stream<List<ConnectivityResult>> get changes;

  Future<List<ConnectivityResult>> check();
}

class ConnectivityPlusStatusSource implements NetworkStatusSource {
  ConnectivityPlusStatusSource([Connectivity? connectivity])
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  @override
  Stream<List<ConnectivityResult>> get changes =>
      _connectivity.onConnectivityChanged;

  @override
  Future<List<ConnectivityResult>> check() =>
      _connectivity.checkConnectivity();
}

abstract interface class NetworkReachabilityProbe {
  Future<bool> isReachable();
}

class ApiReachabilityProbe implements NetworkReachabilityProbe {
  ApiReachabilityProbe({required this.client, required this.baseUrl});

  final http.Client client;
  final String baseUrl;

  @override
  Future<bool> isReachable() async {
    final uri = Uri.parse(baseUrl);
    await client
        .head(uri, headers: const {'Accept': '*/*'})
        .timeout(_reachabilityTimeout);
    return true;
  }
}

final networkStatusSourceProvider = Provider<NetworkStatusSource>(
  (ref) => ConnectivityPlusStatusSource(),
);

final networkReachabilityProbeProvider = Provider<NetworkReachabilityProbe>(
  (ref) => ApiReachabilityProbe(
    client: ref.watch(httpClientProvider),
    baseUrl: AppConfig.apiBaseUrl,
  ),
);

final networkConnectivityProvider = NotifierProvider<
  NetworkConnectivityNotifier,
  NetworkConnectivityState
>(NetworkConnectivityNotifier.new);

class NetworkConnectivityNotifier
    extends Notifier<NetworkConnectivityState> {
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  Timer? _timer;
  bool _checking = false;
  bool _checkQueued = false;
  int _networkGeneration = 0;

  @override
  NetworkConnectivityState build() {
    final source = ref.read(networkStatusSourceProvider);
    _subscription = source.changes.listen(
      _onConnectivityChanged,
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Connectivity stream failed: ${error.runtimeType}');
        _setAvailability(NetworkAvailability.unknown);
      },
    );
    _timer = Timer.periodic(
      _reachabilityCheckInterval,
      (_) => unawaited(refreshNow()),
    );
    ref.onDispose(() {
      _networkGeneration++;
      _timer?.cancel();
      unawaited(_subscription?.cancel());
    });
    scheduleMicrotask(() => unawaited(refreshNow()));
    return const NetworkConnectivityState();
  }

  Future<void> refreshNow() async {
    if (_checking) {
      _checkQueued = true;
      return;
    }

    _checking = true;
    try {
      do {
        _checkQueued = false;
        final generation = _networkGeneration;
        late final List<ConnectivityResult> results;
        try {
          results = await ref.read(networkStatusSourceProvider).check();
        } catch (error) {
          if (generation == _networkGeneration) {
            debugPrint('Connectivity check failed: ${error.runtimeType}');
            _setAvailability(NetworkAvailability.unknown);
          }
          continue;
        }

        if (!_hasNetworkInterface(results)) {
          if (generation == _networkGeneration) {
            _setAvailability(NetworkAvailability.offline);
          }
          continue;
        }

        try {
          final reachable = await ref
              .read(networkReachabilityProbeProvider)
              .isReachable();
          if (generation == _networkGeneration) {
            _setAvailability(reachable
                ? NetworkAvailability.online
                : NetworkAvailability.offline);
          }
        } catch (error) {
          if (generation == _networkGeneration) {
            debugPrint('Internet reachability check failed: ${error.runtimeType}');
            _setAvailability(NetworkAvailability.offline);
          }
        }
      } while (_checkQueued);
    } finally {
      _checking = false;
      if (_checkQueued) unawaited(refreshNow());
    }
  }

  void _onConnectivityChanged(List<ConnectivityResult> results) {
    _networkGeneration++;
    if (!_hasNetworkInterface(results)) {
      _setAvailability(NetworkAvailability.offline);
      return;
    }
    unawaited(refreshNow());
  }

  bool _hasNetworkInterface(List<ConnectivityResult> results) =>
      results.any((result) => result != ConnectivityResult.none);

  void _setAvailability(NetworkAvailability availability) {
    if (state.availability == availability) return;
    state = NetworkConnectivityState(
      availability: availability,
      transitionId: state.transitionId + 1,
    );
  }
}
