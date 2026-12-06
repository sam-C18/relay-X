import 'package:connectivity_plus/connectivity_plus.dart';

import 'network_status_monitor.dart';

/// Adapts the existing connectivity_plus dependency to the domain contract.
/// A non-none transport means a network is present, not that the public
/// internet or SOS API is reachable.
class ConnectivityStatusMonitor implements NetworkStatusMonitor {
  ConnectivityStatusMonitor({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;
  NetworkStatus _current = const NetworkStatus(
    reachability: Reachability.unknown,
    availableTransports: {},
  );

  @override
  NetworkStatus get current => _current;

  @override
  Stream<NetworkStatus> get changes =>
      _connectivity.onConnectivityChanged.map(_recordStatus);

  @override
  Future<NetworkStatus> refresh() async {
    return _recordStatus(await _connectivity.checkConnectivity());
  }

  NetworkStatus _recordStatus(List<ConnectivityResult> results) {
    _current = _toNetworkStatus(results);
    return _current;
  }

  NetworkStatus _toNetworkStatus(List<ConnectivityResult> results) {
    final active = results.where((result) => result != ConnectivityResult.none);
    return NetworkStatus(
      reachability:
          active.isEmpty ? Reachability.offline : Reachability.localOnly,
      availableTransports: active.map((result) => result.name).toSet(),
    );
  }
}
