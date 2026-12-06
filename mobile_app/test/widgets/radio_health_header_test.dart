import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signallost/foundation/contracts/network_status_monitor.dart';
import 'package:signallost/foundation/testing/mock_communication_port.dart';
import 'package:signallost/widgets/radio_health_header.dart';

void main() {
  testWidgets('shows offline, zero-peer, and missing-permission states',
      (tester) async {
    final ble = MockCommunicationPort();
    final nearby = MockCommunicationPort();
    final network = MockNetworkStatusMonitor(const NetworkStatus(
      reachability: Reachability.offline,
      availableTransports: {},
    ));

    await tester.pumpWidget(_app(
      ble: ble,
      nearby: nearby,
      network: network,
      bluetoothAvailable: false,
      locationAvailable: false,
    ));
    await tester.pump();

    expect(find.text('0 connected'), findsOneWidget);
    expect(find.text('NETWORK  OFFLINE'), findsOneWidget);
    expect(find.text('Bluetooth unavailable or permission missing'),
        findsOneWidget);
    expect(find.text('Location permission missing or service off'),
        findsOneWidget);
    expect(find.text('No connected peers in range'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await ble.dispose();
    await nearby.dispose();
    await network.dispose();
  });

  testWidgets('shows active transports and connected peer count',
      (tester) async {
    final ble = MockCommunicationPort()..addConnectedPeer('peer-a');
    final nearby = MockCommunicationPort()..addConnectedPeer('peer-b');
    await ble.start();
    await nearby.start();
    final network = MockNetworkStatusMonitor(const NetworkStatus(
      reachability: Reachability.localOnly,
      availableTransports: {'wifi'},
    ));

    await tester.pumpWidget(_app(
      ble: ble,
      nearby: nearby,
      network: network,
      bluetoothAvailable: true,
      locationAvailable: true,
    ));
    await tester.pump();

    expect(find.text('ACTIVE'), findsOneWidget);
    expect(find.text('READY'), findsOneWidget);
    expect(find.text('2 connected'), findsOneWidget);
    expect(find.text('NETWORK  LOCAL ONLY'), findsOneWidget);
    expect(find.text('BLE ADV OFF'), findsOneWidget);
    expect(find.text('No connected peers in range'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await ble.dispose();
    await nearby.dispose();
    await network.dispose();
  });
}

Widget _app({
  required MockCommunicationPort ble,
  required MockCommunicationPort nearby,
  required MockNetworkStatusMonitor network,
  required bool bluetoothAvailable,
  required bool locationAvailable,
}) {
  return MaterialApp(
    home: Scaffold(
      body: RadioHealthHeader(
        blePort: ble,
        nearbyPort: nearby,
        networkStatusMonitor: network,
        bluetoothAvailable: bluetoothAvailable,
        locationAvailable: locationAvailable,
      ),
    ),
  );
}
