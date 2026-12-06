import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import '../models/sos_message.dart';
import 'raw_transport_frame.dart';

/// Manages Bluetooth Low Energy (BLE) fallback for mesh networking.
/// Provides BLE scanning and advertising as a secondary mesh transport.
class BleManager {
  static final BleManager _instance = BleManager._internal();

  factory BleManager() {
    return _instance;
  }

  BleManager._internal();

  final _flutterReactiveBle = FlutterReactiveBle();
  final StreamController<SosMessage> _incomingMessagesController =
      StreamController<SosMessage>.broadcast();
  final StreamController<RawTransportFrame> _receivedFramesController =
      StreamController<RawTransportFrame>.broadcast();

  // BLE Service/Characteristic UUIDs for SOS
  static final sosServiceUuid = Uuid.parse('12345678-1234-1234-1234-123456789012');
  static final sosCharacteristicUuid = Uuid.parse('87654321-4321-4321-4321-210987654321');

  final List<DiscoveredDevice> _nearbyDevices = [];
  final Set<String> _connectedDeviceIds = {};
  final Map<String, StreamSubscription<dynamic>> _connectionSubscriptions = {};
  final Map<String, StreamSubscription<List<int>>>
      _characteristicSubscriptions = {};
  StreamSubscription<DiscoveredDevice>? _scanSubscription;
  bool _isScanning = false;
  bool _isAdvertising = false;

  /// Stream of incoming SOS messages received via BLE
  Stream<SosMessage> get incomingMessages => _incomingMessagesController.stream;
  Stream<RawTransportFrame> get receivedFrames => _receivedFramesController.stream;
  BleStatus get bluetoothStatus => _flutterReactiveBle.status;
  Stream<BleStatus> get bluetoothStatusStream => _flutterReactiveBle.statusStream;

  /// List of discovered nearby devices
  List<DiscoveredDevice> get nearbyDevices => _nearbyDevices;
  Set<String> get connectedDeviceIds => Set.unmodifiable(_connectedDeviceIds);

  /// Start BLE scanning for nearby devices
  Future<bool> startScanning() async {
    if (_isScanning) return true;

    try {
      _scanSubscription = _flutterReactiveBle.scanForDevices(
        withServices: [sosServiceUuid],
        scanMode: ScanMode.balanced,
      ).listen(
        (device) {
          if (!_nearbyDevices.any((d) => d.id == device.id)) {
            _nearbyDevices.add(device);
            print('[BLE] Device found: ${device.name} (${device.id})');
          }
        },
        onError: (err) {
          print('[BLE] Scanning error: $err');
        },
      );

      _isScanning = true;
      print('[BLE] Scanning started');
      return true;
    } catch (e) {
      print('[BLE] Scanning start failed: $e');
      return false;
    }
  }

  /// Stop BLE scanning
  Future<bool> stopScanning() async {
    try {
      await _scanSubscription?.cancel();
      _scanSubscription = null;
      _isScanning = false;
      print('[BLE] Scanning stopped');
      return true;
    } catch (e) {
      print('[BLE] Scanning stop failed: $e');
      return false;
    }
  }

  /// Attempt to connect to a BLE device and subscribe to characteristic
  Future<bool> connectToDevice(DiscoveredDevice device) async {
    // sendPayloadToPeer may request a connection more than once. Keep one
    // receive-producing connection listener per peer while it is active.
    if (_connectionSubscriptions.containsKey(device.id)) return true;
    try {
      final subscription = _flutterReactiveBle.connectToDevice(
        id: device.id,
        connectionTimeout: const Duration(seconds: 10),
      ).listen(
        (connectionState) {
          if (connectionState.connectionState == DeviceConnectionState.connected) {
            _connectedDeviceIds.add(device.id);
            print('[BLE] Connected to: ${device.name}');
            _subscribeToCharacteristic(device.id);
          } else if (connectionState.connectionState ==
              DeviceConnectionState.disconnected) {
            _connectedDeviceIds.remove(device.id);
            _cancelDeviceSubscriptions(device.id);
          }
        },
        onError: (err) {
          _cancelDeviceSubscriptions(device.id);
          print('[BLE] Connection error: $err');
        },
        onDone: () {
          _connectionSubscriptions.remove(device.id);
          _cancelCharacteristicSubscription(device.id);
          _connectedDeviceIds.remove(device.id);
        },
      );
      _connectionSubscriptions[device.id] = subscription;

      return true;
    } catch (e) {
      _cancelDeviceSubscriptions(device.id);
      print('[BLE] Connection attempt failed: $e');
      return false;
    }
  }

  /// Subscribe to SOS characteristic for incoming messages
  void _subscribeToCharacteristic(String deviceId) {
    if (_characteristicSubscriptions.containsKey(deviceId)) return;
    try {
      final subscription = _flutterReactiveBle
          .subscribeToCharacteristic(
        QualifiedCharacteristic(
          serviceId: sosServiceUuid,
          characteristicId: sosCharacteristicUuid,
          deviceId: deviceId,
        ),
      )
          .listen(
        (data) {
          try {
            final bytes = Uint8List.fromList(data);
            _receivedFramesController.add(RawTransportFrame(peerId: deviceId, payload: bytes));
            final jsonString = utf8.decode(bytes);
            final json = jsonDecode(jsonString) as Map<String, dynamic>;
            final message = SosMessage.fromJson(json);
            print('[BLE] Received SOS: ${message.messageId}');
            _incomingMessagesController.add(message);
          } catch (e) {
            print('[BLE] Failed to parse message: $e');
          }
        },
        onError: (err) {
          _characteristicSubscriptions.remove(deviceId);
          print('[BLE] Subscription error: $err');
        },
        onDone: () => _characteristicSubscriptions.remove(deviceId),
      );
      _characteristicSubscriptions[deviceId] = subscription;
    } catch (e) {
      _characteristicSubscriptions.remove(deviceId);
      print('[BLE] Subscription failed: $e');
    }
  }

  void _cancelDeviceSubscriptions(String deviceId) {
    final connection = _connectionSubscriptions.remove(deviceId);
    if (connection != null) unawaited(connection.cancel());
    _cancelCharacteristicSubscription(deviceId);
  }

  void _cancelCharacteristicSubscription(String deviceId) {
    final characteristic = _characteristicSubscriptions.remove(deviceId);
    if (characteristic != null) unawaited(characteristic.cancel());
  }

  /// Broadcast a SOS message via BLE to all nearby devices
  Future<bool> broadcastMessage(SosMessage message) async {
    try {
      if (_nearbyDevices.isEmpty) {
        print('[BLE] No devices to broadcast to');
        return false;
      }

      return broadcastPayload(
        Uint8List.fromList(utf8.encode(jsonEncode(message.toJson()))),
      );
    } catch (e) {
      print('[BLE] Broadcast failed: $e');
      return false;
    }
  }

  /// Sends an opaque transport frame to one device already discovered by BLE.
  Future<bool> sendPayloadToPeer(String deviceId, Uint8List payload) async {
    DiscoveredDevice? device;
    for (final candidate in _nearbyDevices) {
      if (candidate.id == deviceId) {
        device = candidate;
        break;
      }
    }
    if (device == null) return false;

    try {
      await connectToDevice(device);
      await _flutterReactiveBle.writeCharacteristicWithoutResponse(
        QualifiedCharacteristic(
          serviceId: sosServiceUuid,
          characteristicId: sosCharacteristicUuid,
          deviceId: deviceId,
        ),
        value: payload,
      );
      return true;
    } catch (e) {
      print('[BLE] Failed to send to ${device.name}: $e');
      return false;
    }
  }

  Future<bool> broadcastPayload(Uint8List payload) async {
    var sent = false;
    for (final device in List<DiscoveredDevice>.from(_nearbyDevices)) {
      sent = await sendPayloadToPeer(device.id, payload) || sent;
    }
    return sent;
  }

  /// Start advertising this device as a BLE peripheral (for receiving)
  Future<bool> startAdvertising({
    required String deviceName,
  }) async {
    if (_isAdvertising) return true;

    try {
      // Note: Direct BLE advertising API varies by platform.
      // This is a placeholder for cross-platform approach.
      _isAdvertising = true;
      print('[BLE] Advertising started as: $deviceName');
      return true;
    } catch (e) {
      print('[BLE] Advertising start failed: $e');
      return false;
    }
  }

  /// Stop advertising
  Future<bool> stopAdvertising() async {
    try {
      _isAdvertising = false;
      print('[BLE] Advertising stopped');
      return true;
    } catch (e) {
      print('[BLE] Advertising stop failed: $e');
      return false;
    }
  }

  /// Cleanup resources
  Future<void> dispose() async {
    await stopScanning();
    await stopAdvertising();
    for (final subscription in _connectionSubscriptions.values.toList()) {
      await subscription.cancel();
    }
    for (final subscription in _characteristicSubscriptions.values.toList()) {
      await subscription.cancel();
    }
    _connectedDeviceIds.clear();
    _connectionSubscriptions.clear();
    _characteristicSubscriptions.clear();
    await _incomingMessagesController.close();
    await _receivedFramesController.close();
    print('[BLE] Disposed');
  }
}
