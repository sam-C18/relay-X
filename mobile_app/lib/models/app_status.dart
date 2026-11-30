// Represents the connectivity and permission status of the device
class AppStatus {
  final bool bluetoothEnabled;
  final bool locationEnabled;

  /// Nearby Connections availability (legacy field name retained for callers).
  /// Android: ACCESS_WIFI_STATE + CHANGE_WIFI_STATE + ACCESS_FINE_LOCATION
  /// iOS: requires NetworkExtension entitlement (MultipeerConnectivity)
  final bool wifiDirectEnabled;

  const AppStatus({
    required this.bluetoothEnabled,
    required this.locationEnabled,
    required this.wifiDirectEnabled,
  });

  /// SOS can be triggered when BLE OR Nearby Connections is available,
  /// AND Location is granted (needed to embed GPS in the SOS payload).
  bool get canSendSos =>
      (bluetoothEnabled || wifiDirectEnabled) && locationEnabled;

  /// True when both mesh transports are active — maximum relay coverage
  bool get isDualMesh => bluetoothEnabled && wifiDirectEnabled;

  AppStatus copyWith({
    bool? bluetoothEnabled,
    bool? locationEnabled,
    bool? wifiDirectEnabled,
  }) {
    return AppStatus(
      bluetoothEnabled: bluetoothEnabled ?? this.bluetoothEnabled,
      locationEnabled: locationEnabled ?? this.locationEnabled,
      wifiDirectEnabled: wifiDirectEnabled ?? this.wifiDirectEnabled,
    );
  }
}
