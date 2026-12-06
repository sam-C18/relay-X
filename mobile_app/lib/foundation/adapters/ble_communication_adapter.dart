import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../contracts/communication_port.dart';
import '../../network/ble_manager.dart';
import '../../network/raw_transport_frame.dart';

/// CommunicationPort adapter around the existing flutter_reactive_ble manager.
class BleCommunicationAdapter implements CommunicationPort {
  BleCommunicationAdapter({BleManager? manager})
      : _manager = manager ?? BleManager() {
    _frameSubscription = _manager.receivedFrames.listen(
      (frame) => _received.add(
        ReceivedFrame(peerId: frame.peerId, payload: frame.payload),
      ),
    );
    _statusSubscription = _manager.bluetoothStatusStream.listen(_onBleStatus);
  }

  final BleManager _manager;
  final StreamController<ReceivedFrame> _received =
      StreamController<ReceivedFrame>.broadcast();
  final StreamController<TransportState> _states =
      StreamController<TransportState>.broadcast();
  StreamSubscription<BleStatus>? _statusSubscription;
  StreamSubscription<RawTransportFrame>? _frameSubscription;
  TransportState _state = TransportState.stopped;
  bool _isRunning = false;

  bool get bluetoothEnabled => _manager.bluetoothStatus == BleStatus.ready;
  Stream<BleStatus> get bluetoothStatusStream => _manager.bluetoothStatusStream;

  @override
  Stream<ReceivedFrame> get receivedFrames => _received.stream;

  @override
  Stream<TransportState> get states => _states.stream;

  @override
  TransportState get state => _state;

  @override
  Set<String> get connectedPeerIds => _manager.connectedDeviceIds;

  @override
  Future<void> start() async {
    _setState(TransportState.starting);
    try {
      final requested = await requestPermissions();
      if (requested.values.any((status) => !status.isGranted)) {
        _setState(TransportState.unavailable);
        throw StateError('BLE permissions were not granted');
      }
      if (!bluetoothEnabled) {
        _setState(TransportState.unavailable);
        throw StateError('BLE is not ready: ${_manager.bluetoothStatus}');
      }
      if (!await _manager.startScanning()) {
        _setState(TransportState.failed);
        throw StateError('BLE scanning failed to start');
      }
      _isRunning = true;
      _setState(TransportState.ready);
    } catch (_) {
      if (_state == TransportState.starting) _setState(TransportState.failed);
      rethrow;
    }
  }

  Future<Map<Permission, PermissionStatus>> requestPermissions() async {
    if (Platform.isAndroid) {
      final sdk = (await DeviceInfoPlugin().androidInfo).version.sdkInt;
      final requested = <Permission>[
        if (sdk >= 31) ...[
          Permission.bluetoothScan,
          Permission.bluetoothConnect,
          Permission.bluetoothAdvertise,
        ] else ...[
          Permission.bluetooth,
          Permission.locationWhenInUse,
        ],
      ];
      return requested.request();
    }
    if (Platform.isIOS) return <Permission>[Permission.bluetooth].request();
    return <Permission, PermissionStatus>{};
  }

  @override
  Future<void> sendToPeer(String peerId, Uint8List payload) async {
    _ensureReady();
    if (!await _manager.sendPayloadToPeer(peerId, payload)) {
      throw StateError('BLE send failed for peer $peerId');
    }
  }

  @override
  Future<void> broadcast(Uint8List payload) async {
    _ensureReady();
    if (!await _manager.broadcastPayload(payload)) {
      throw StateError('BLE could not send to any discovered peer');
    }
  }

  @override
  Future<void> stop() async {
    _isRunning = false;
    await _manager.stopScanning();
    _setState(TransportState.stopped);
  }

  Future<void> dispose() async {
    await _statusSubscription?.cancel();
    await _frameSubscription?.cancel();
    await _received.close();
    await _states.close();
  }

  void _onBleStatus(BleStatus status) {
    if (!_isRunning) return;
    _setState(
      status == BleStatus.ready
          ? TransportState.ready
          : TransportState.unavailable,
    );
  }

  void _ensureReady() {
    if (_state != TransportState.ready) {
      throw StateError('BLE adapter is not ready');
    }
  }

  void _setState(TransportState value) {
    _state = value;
    _states.add(value);
  }
}
