import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signallost/foundation/application/local_sos_envelope_factory.dart';
import 'package:signallost/foundation/identity/installation_identity_provider.dart';
import 'package:signallost/models/sos_message.dart';

class _MemoryIdentityStore implements InstallationIdentityStore {
  String? value;

  @override
  Future<String?> readOriginId() async => value;

  @override
  Future<void> writeOriginId(String value) async {
    this.value = value;
  }
}

void main() {
  final uuidV4 = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  test('installation UUID is stable across provider recreation', () async {
    final store = _MemoryIdentityStore();
    final firstProvider = InstallationIdentityProvider(store: store);
    final first = await firstProvider.getOriginId();
    final recreatedProvider = InstallationIdentityProvider(store: store);

    expect(await recreatedProvider.getOriginId(), first);
    expect(first, matches(uuidV4));
  });

  test('generates and persists UUID v4 when identity does not exist', () async {
    final store = _MemoryIdentityStore();

    final originId =
        await InstallationIdentityProvider(store: store).getOriginId();

    expect(originId, matches(uuidV4));
    expect(store.value, originId);
  });

  test('shared preferences store survives provider recreation', () async {
    SharedPreferences.setMockInitialValues({});
    final firstProvider = InstallationIdentityProvider(
      store: SharedPreferencesInstallationIdentityStore(),
    );
    final first = await firstProvider.getOriginId();
    final recreatedProvider = InstallationIdentityProvider(
      store: SharedPreferencesInstallationIdentityStore(),
    );

    expect(await recreatedProvider.getOriginId(), first);
  });

  test('maps local SOS to v1 without using legacy device identity', () async {
    final store = _MemoryIdentityStore();
    final message = SosMessage(
      messageId: 'SOS-A1B2C3D4',
      latitude: 12.9716,
      longitude: 77.5946,
      altitude: 920.5,
      accuracy: 6.25,
      timestamp: DateTime.parse('2026-05-06T07:08:09+05:30'),
      relayCount: 0,
      isActive: true,
      deviceId: 'PHONE_BRAND_MODEL',
    );
    final factory = LocalSosEnvelopeFactory(
      identityProvider: InstallationIdentityProvider(store: store),
      policy: const SosV1MessagePolicy(
        expiresAfter: Duration(minutes: 7),
        ttlSeconds: 420,
        hopLimit: 11,
      ),
    );

    final confirmed = await factory.createConfirmed(message);
    final envelope = confirmed.envelope;
    final location = envelope.payload['location']! as Map<String, Object?>;

    expect(envelope.messageId, message.messageId);
    expect(confirmed.legacyMessage, same(message));
    expect(envelope.originId, isNot(message.deviceId));
    expect(envelope.originId, matches(uuidV4));
    expect(envelope.createdAt, message.timestamp.toUtc());
    expect(envelope.expiresAt, DateTime.utc(2026, 5, 6, 1, 45, 9));
    expect(envelope.ttlSeconds, 420);
    expect(envelope.hopCount, 0);
    expect(envelope.hopLimit, 11);
    expect(envelope.status, 'active');
    expect(location, {
      'latitude': message.latitude,
      'longitude': message.longitude,
      'accuracyMeters': message.accuracy,
      'altitudeMeters': message.altitude,
    });
  });
}
