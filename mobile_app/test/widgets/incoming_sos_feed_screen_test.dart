import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signallost/foundation/contracts/sos_protocol.dart';
import 'package:signallost/foundation/persistence/sqlite_sos_storage.dart';
import 'package:signallost/foundation/testing/mock_backend_sync_outbox.dart';
import 'package:signallost/screens/incoming_sos_feed_screen.dart';

const _localOriginId = 'synthetic-local-origin';
const _remoteOriginId = 'synthetic-remote-origin';

void main() {
  late Map<String, Object?> sanitizedFixture;

  setUpAll(() async {
    sanitizedFixture = await _loadSanitizedFixture();
  });

  testWidgets('deduplicates message IDs and filters expired alerts',
      (tester) async {
    final now = DateTime.now().toUtc();
    final activeJson = Map<String, Object?>.from(sanitizedFixture)
      ..['messageId'] = 'synthetic-incoming-fixture-active'
      ..['originId'] = _remoteOriginId
      ..['createdAt'] =
          now.subtract(const Duration(minutes: 1)).toIso8601String()
      ..['expiresAt'] = now.add(const Duration(minutes: 5)).toIso8601String();
    final duplicateJson = Map<String, Object?>.from(activeJson)
      ..['hopCount'] = 1;
    final expiredJson = Map<String, Object?>.from(activeJson)
      ..['messageId'] = 'synthetic-incoming-fixture-expired'
      ..['expiresAt'] =
          now.subtract(const Duration(seconds: 1)).toIso8601String();

    final outbox = MockBackendSyncOutbox([
      _item(SosEnvelope.fromJson(activeJson), now),
      _item(SosEnvelope.fromJson(duplicateJson), now),
      _item(SosEnvelope.fromJson(expiredJson), now),
    ]);

    await tester.pumpWidget(MaterialApp(
      home: IncomingSosFeedScreen(
        outbox: outbox,
        localOriginId: _localOriginId,
        loadMapTiles: false,
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Active incoming alert'), findsOneWidget);
    expect(find.text('synthetic-incoming-fixture-active'), findsOneWidget);
    expect(find.text('synthetic-incoming-fixture-expired'), findsNothing);
    expect(find.text('1 prior hops'), findsNothing);
    expect(
      find.textContaining('A reachable HTTPS backend is required'),
      findsOneWidget,
    );
    expect(_coordinatePairFinder, findsNothing);
  });
}

BackendSyncOutboxItem _item(SosEnvelope message, DateTime enqueuedAt) =>
    BackendSyncOutboxItem(
      message: message,
      attemptCount: 0,
      nextAttemptAt: null,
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
