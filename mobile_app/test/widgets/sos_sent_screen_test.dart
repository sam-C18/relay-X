import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signallost/foundation/application/local_sos_envelope_factory.dart';
import 'package:signallost/foundation/contracts/sos_protocol.dart';
import 'package:signallost/models/sos_message.dart';
import 'package:signallost/screens/sos_sent_screen.dart';

void main() {
  testWidgets('successful publish shows green tick and independent states',
      (tester) async {
    final confirmed = _confirmedMessage();
    var publishCalls = 0;

    await tester.pumpWidget(MaterialApp(
      home: SosSentScreen(
        message: confirmed.legacyMessage,
        protocolEnvelope: confirmed,
        onConfirmedSos: (_) async => publishCalls++,
      ),
    ));
    await tester.pumpAndSettle();

    expect(publishCalls, 1);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.text('SOS SAVED LOCALLY'), findsOneWidget);
    expect(find.text('Saved locally'), findsOneWidget);
    expect(find.text('Peer receipt unconfirmed'), findsOneWidget);
    expect(find.text('Queued for backend sync'), findsOneWidget);
    expect(find.textContaining('does not mean responders have been dispatched'),
        findsOneWidget);
    expect(find.textContaining('123.456'), findsNothing);
  });

  testWidgets('saved SOS shows short grounding tips', (tester) async {
    final confirmed = _confirmedMessage();

    await tester.pumpWidget(MaterialApp(
      home: SosSentScreen(
        message: confirmed.legacyMessage,
        protocolEnvelope: confirmed,
        onConfirmedSos: (_) async {},
      ),
    ));
    await tester.pumpAndSettle();
    final tips = [
      'Breathe slowly: inhale 4 seconds, hold 4, exhale 4.',
      'Drop your shoulders and unclench your jaw.',
      'If safe, move to a visible, sheltered spot and conserve phone battery.',
      'Keep Bluetooth & Nearby on so nearby RELAYX devices can receive your packet.',
      'Sending or queueing does not mean emergency responders have dispatched.',
    ];
    for (final tip in tips) {
      expect(find.text(tip), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    }
  });
}

ConfirmedSosMessage _confirmedMessage() {
  final createdAt = DateTime.utc(2026, 12, 6, 12);
  final legacyMessage = SosMessage(
    messageId: 'synthetic-sos-message',
    latitude: 0,
    longitude: 0,
    altitude: 0,
    accuracy: 0,
    timestamp: createdAt,
    relayCount: 0,
    isActive: true,
  );
  return ConfirmedSosMessage(
    legacyMessage: legacyMessage,
    envelope: SosEnvelope(
      messageId: legacyMessage.messageId,
      originId: 'synthetic-origin-id',
      createdAt: createdAt,
      expiresAt: createdAt.add(const Duration(minutes: 5)),
      ttlSeconds: 300,
      hopCount: 0,
      hopLimit: 8,
      payload: const {
        'location': {
          'latitude': 0.0,
          'longitude': 0.0,
          'accuracyMeters': 0.0,
          'altitudeMeters': 0.0,
        },
      },
    ),
  );
}
