import 'dart:async';

enum Reachability { unknown, offline, localOnly, internet }

class NetworkStatus {
  const NetworkStatus({
    required this.reachability,
    required this.availableTransports,
  });

  final Reachability reachability;
  final Set<String> availableTransports;
}

abstract interface class NetworkStatusMonitor {
  NetworkStatus get current;
  Stream<NetworkStatus> get changes;
  Future<NetworkStatus> refresh();
}

/// Deterministic status source for unit tests and local development.
class MockNetworkStatusMonitor implements NetworkStatusMonitor {
  MockNetworkStatusMonitor(
      [this._current = const NetworkStatus(
        reachability: Reachability.unknown,
        availableTransports: {},
      )]);

  NetworkStatus _current;
  final StreamController<NetworkStatus> _controller =
      StreamController<NetworkStatus>.broadcast();

  @override
  NetworkStatus get current => _current;

  @override
  Stream<NetworkStatus> get changes => _controller.stream;

  void setStatus(NetworkStatus status) {
    _current = status;
    _controller.add(status);
  }

  @override
  Future<NetworkStatus> refresh() async => _current;

  Future<void> dispose() => _controller.close();
}
