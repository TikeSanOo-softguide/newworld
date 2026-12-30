import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/core/network/network_connectivity.dart';

void main() {
  test('uses reachability and transport changes, not socket status', () async {
    final source = _FakeNetworkStatusSource()
      ..results = const [ConnectivityResult.wifi];
    final probe = _FakeReachabilityProbe()..reachable = true;
    final container = ProviderContainer(
      overrides: [
        networkStatusSourceProvider.overrideWithValue(source),
        networkReachabilityProbeProvider.overrideWithValue(probe),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await source.dispose();
    });

    container.read(networkConnectivityProvider);
    await Future<void>.delayed(const Duration(milliseconds: 1));
    expect(
      container.read(networkConnectivityProvider).availability,
      NetworkAvailability.online,
    );

    source.emit(const [ConnectivityResult.none]);
    expect(
      container.read(networkConnectivityProvider).availability,
      NetworkAvailability.offline,
    );

    probe.reachable = true;
    source.emit(const [ConnectivityResult.wifi]);
    await Future<void>.delayed(const Duration(milliseconds: 1));
    expect(
      container.read(networkConnectivityProvider).availability,
      NetworkAvailability.online,
    );
    expect(probe.checkCount, greaterThanOrEqualTo(2));
  });

  test('keeps interface connectivity distinct from internet reachability', () async {
    final source = _FakeNetworkStatusSource()
      ..results = const [ConnectivityResult.wifi];
    final probe = _FakeReachabilityProbe()..reachable = false;
    final container = ProviderContainer(
      overrides: [
        networkStatusSourceProvider.overrideWithValue(source),
        networkReachabilityProbeProvider.overrideWithValue(probe),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await source.dispose();
    });

    container.read(networkConnectivityProvider);
    await Future<void>.delayed(const Duration(milliseconds: 1));

    expect(
      container.read(networkConnectivityProvider).availability,
      NetworkAvailability.offline,
    );
    expect(probe.checkCount, 1);
  });
}

class _FakeNetworkStatusSource implements NetworkStatusSource {
  final StreamController<List<ConnectivityResult>> _controller =
      StreamController<List<ConnectivityResult>>.broadcast(sync: true);

  List<ConnectivityResult> results = const [ConnectivityResult.none];

  @override
  Stream<List<ConnectivityResult>> get changes => _controller.stream;

  @override
  Future<List<ConnectivityResult>> check() async => results;

  void emit(List<ConnectivityResult> next) {
    results = next;
    _controller.add(next);
  }

  Future<void> dispose() => _controller.close();
}

class _FakeReachabilityProbe implements NetworkReachabilityProbe {
  bool reachable = false;
  int checkCount = 0;

  @override
  Future<bool> isReachable() async {
    checkCount++;
    return reachable;
  }
}
