import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../contracts/communication_port.dart';
import '../../network/wifi_direct_manager.dart';
import '../../network/raw_transport_frame.dart';

/// CommunicationPort adapter for the existing Google Nearby Connections
/// implementation (legacy manager filename: wifi_direct_manager.dart).
class NearbyCommunicationAdapter implements CommunicationPort {
  NearbyCommunicationAdapter({WifiDirectManager? manager})
      : _manager = manager ?? WifiDirectManager() {
    _frameSubscription = _manager.receivedFrames.listen(
      (frame) => _received.add(
        ReceivedFrame(peerId: frame.peerId, payload: frame.payload),
      ),
    );
  }

  final WifiDirectManager _manager;
  final StreamController<ReceivedFrame> _received =
      StreamController<ReceivedFrame>.broadcast();
  final StreamController<TransportState> _states =
      StreamController<TransportState>.broadcast();
  StreamSubscription<RawTransportFrame>? _frameSubscription;
  TransportState _state = TransportState.stopped;

  @override
  Stream<ReceivedFrame> get receivedFrames => _received.stream;

  @override
  Stream<TransportState> get states => _states.stream;

  @override
  TransportState get state => _state;

  @override
  Set<String> get connectedPeerIds =>
      Set.unmodifiable(_manager.connectedDeviceIds);

  @override
  Future<void> start() async {
    _setState(TransportState.starting);
    try {
      final permissions = await requestPermissions();
      if (permissions.values.any((status) => !status.isGranted)) {
        _setState(TransportState.unavailable);
        throw StateError('Nearby Connections permissions were not granted');
      }

      final advertising =
          await _manager.startAdvertising(deviceName: 'RELAYX_Device');
      final discovering = await _manager.startDiscovery();
      if (!advertising || !discovering) {
        _setState(TransportState.failed);
        throw StateError('Nearby Connections failed to start');
      }
      _setState(TransportState.ready);
    } catch (_) {
      if (_state == TransportState.starting) _setState(TransportState.failed);
      rethrow;
    }
  }

  Future<Map<Permission, PermissionStatus>> requestPermissions() async {
    if (!Platform.isAndroid) return <Permission, PermissionStatus>{};
    final sdk = (await DeviceInfoPlugin().androidInfo).version.sdkInt;
    final requested = <Permission>[
      if (sdk >= 31) ...[
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.bluetoothAdvertise,
      ] else
        Permission.bluetooth,
      if (sdk >= 33) Permission.nearbyWifiDevices,
      if (sdk <= 32) Permission.locationWhenInUse,
    ];
    return requested.request();
  }

  @override
  Future<void> sendToPeer(String peerId, Uint8List payload) async {
    _ensureReady();
    if (!await _manager.sendPayloadToPeer(peerId, payload)) {
      throw StateError('Nearby Connections send failed for peer $peerId');
    }
  }

  @override
  Future<void> broadcast(Uint8List payload) async {
    _ensureReady();
    if (!await _manager.broadcastPayload(payload)) {
      throw StateError(
          'Nearby Connections could not send to any connected peer');
    }
  }

  @override
  Future<void> stop() async {
    await _manager.stopAdvertising();
    await _manager.stopDiscovery();
    _setState(TransportState.stopped);
  }

  Future<void> dispose() async {
    await stop();
    await _frameSubscription?.cancel();
    await _received.close();
    await _states.close();
  }

  void _ensureReady() {
    if (_state != TransportState.ready) {
      throw StateError('Nearby Connections adapter is not ready');
    }
  }

  void _setState(TransportState value) {
    _state = value;
    _states.add(value);
  }
}
