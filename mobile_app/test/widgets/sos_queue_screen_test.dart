import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signallost/foundation/contracts/sos_protocol.dart';
import 'package:signallost/foundation/persistence/sqlite_sos_storage.dart';
import 'package:signallost/foundation/testing/mock_backend_sync_outbox.dart';
import 'package:signallost/screens/sos_queue_screen.dart';

const _localOriginId = 'synthetic-local-origin';

void main() {
  late Map<String, Object?> sanitizedFixture;

  setUpAll(() async {
    sanitizedFixture = await _loadSanitizedFixture();
  });

  testWidgets('shows outbound and relayed entries with independent states',
      (tester) async {
    final fixtureJson = Map<String, Object?>.from(sanitizedFixture);
    final now = DateTime.now().toUtc();
    fixtureJson['createdAt'] =
        now.subtract(const Duration(minutes: 1)).toIso8601String();
    fixtureJson['expiresAt'] =
        now.add(const Duration(minutes: 5)).toIso8601String();
    fixtureJson['messageId'] = 'synthetic-outbound-record';
    fixtureJson['originId'] = _localOriginId;
    final outbound = SosEnvelope.fromJson(fixtureJson);

    final relayedJson = Map<String, Object?>.from(fixtureJson)
      ..['messageId'] = 'synthetic-relayed-record'
      ..['originId'] = 'synthetic-remote-origin'
      ..['hopCount'] = 2;
    final relayed = SosEnvelope.fromJson(relayedJson);
    final outbox = MockBackendSyncOutbox([
      _item(outbound, now),
      _item(
        relayed,
        now,
        attemptCount: 1,
        nextAttemptAt: now.add(const Duration(minutes: 2)),
      ),
    ]);

    await tester.pumpWidget(_app(outbox));
    await tester.pumpAndSettle();

    expect(
        find.textContaining(
            'Peer delivery or backend queueing does not mean emergency responders have been dispatched.'),
        findsOneWidget);
    expect(find.text('Outbound from this device'), findsOneWidget);
    expect(find.text('Accepted inbound via relay'), findsOneWidget);
    expect(
        find.text('Saved locally; peer receipt not recorded'), findsOneWidget);
    expect(
        find.text('Accepted here; forwarded to connected peers when available'),
        findsOneWidget);
    expect(find.text('Queued for backend sync'), findsNWidgets(2));
    expect(find.text('1'), findsOneWidget);
    expect(_coordinatePairFinder, findsNothing);
    expect(find.textContaining('Synced'), findsNothing);
  });

  testWidgets('shows an explicit empty queue state and safety disclaimer',
      (tester) async {
    await tester.pumpWidget(_app(MockBackendSyncOutbox()));
    await tester.pumpAndSettle();

    expect(find.text('No queued SOS records'), findsOneWidget);
    expect(find.textContaining('does not mean emergency responders'),
        findsOneWidget);
  });
}

Widget _app(MockBackendSyncOutbox outbox) => MaterialApp(
      home: SosQueueScreen(
        outbox: outbox,
        localOriginId: _localOriginId,
      ),
    );

BackendSyncOutboxItem _item(
  SosEnvelope message,
  DateTime enqueuedAt, {
  int attemptCount = 0,
  DateTime? nextAttemptAt,
}) =>
    BackendSyncOutboxItem(
      message: message,
      attemptCount: attemptCount,
      nextAttemptAt: nextAttemptAt,
      lastErrorCode: null,
      enqueuedAt: enqueuedAt,
    );

Future<Map<String, Object?>> _loadSanitizedFixture() async {
  final source = await File(
    '../contracts/fixtures/sos-message-v1-active.json',
  ).readAsString();
  final json = Map<String, Object?>.from(jsonDecode(source) as Map);
  final location = Map<String, Object?>.from(json['location']! as Map)
    ..['latitude'] = 0.0
    ..['longitude'] = 0.0
    ..['accuracyMeters'] = 0.0;
  json['location'] = location;
  return json;
}

final _coordinatePairFinder = find.byWidgetPredicate(
  (widget) =>
      widget is Text &&
      RegExp(r'-?\d{1,3}\.\d{3,}\s*,\s*-?\d{1,3}\.\d{3,}')
          .hasMatch(widget.data ?? ''),
);
