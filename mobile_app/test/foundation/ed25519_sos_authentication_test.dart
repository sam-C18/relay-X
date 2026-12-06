import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signallost/foundation/contracts/sos_protocol.dart';
import 'package:signallost/foundation/security/ed25519_sos_authentication.dart';

const _seed = <int>[
  0,
  1,
  2,
  3,
  4,
  5,
  6,
  7,
  8,
  9,
  10,
  11,
  12,
  13,
  14,
  15,
  16,
  17,
  18,
  19,
  20,
  21,
  22,
  23,
  24,
  25,
  26,
  27,
  28,
  29,
  30,
  31,
];
const _originId = 'test-origin-installation';

class _MemorySecureValues implements SecureValueStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}

class _TrustedKeys implements TrustedPublicKeyStore {
  final Map<String, SimplePublicKey> keys = {};

  @override
  Future<SimplePublicKey?> findTrustedPublicKey(String keyId) async =>
      keys[keyId];
}

void main() {
  test('signs and verifies Ed25519 known test key', () async {
    final pair = await Ed25519().newKeyPairFromSeed(_seed);
    final publicKey = await pair.extractPublicKey();
    final keyProvider = SecureEd25519KeyProvider(
      store: _MemorySecureValues()
        ..values['relayx.security.ed25519_seed.v1'] = base64Encode(_seed),
    );
    final signer = Ed25519SosMessageSigner(keyProvider: keyProvider);
    final trusted = _TrustedKeys()..keys[_originId] = publicKey;
    final authenticator = Ed25519SosMessageAuthenticator(trustedKeys: trusted);
    final signed = await signer.sign(_message());

    expect(signed.authentication?['algorithm'], 'Ed25519');
    expect(signed.authentication?['keyId'], _originId);
    expect(await authenticator.verify(signed), isTrue);
  });

  test('signature remains valid when relay-mutables change', () async {
    final signed = await _signedMessage();
    final forwarded = SosEnvelope(
      messageId: signed.messageId,
      originId: signed.originId,
      createdAt: signed.createdAt,
      expiresAt: signed.expiresAt,
      ttlSeconds: signed.ttlSeconds - 1,
      hopCount: signed.hopCount + 1,
      hopLimit: signed.hopLimit,
      payload: signed.payload,
      status: signed.status,
      authentication: signed.authentication,
    );

    expect(await (await _authenticator()).verify(forwarded), isTrue);
  });

  test('rejects tampered immutable fields and unknown trusted keys', () async {
    final signed = await _signedMessage();
    final location = Map<String, Object?>.from(
      signed.payload['location']! as Map<String, Object?>,
    )..['latitude'] = 23.5;
    final changed = SosEnvelope(
      messageId: signed.messageId,
      originId: signed.originId,
      createdAt: signed.createdAt,
      expiresAt: signed.expiresAt,
      ttlSeconds: signed.ttlSeconds,
      hopCount: signed.hopCount,
      hopLimit: signed.hopLimit,
      payload: {'location': location},
      status: signed.status,
      authentication: signed.authentication,
    );

    expect(await (await _authenticator()).verify(changed), isFalse);
    expect(
      await Ed25519SosMessageAuthenticator(trustedKeys: _TrustedKeys())
          .verify(signed),
      isFalse,
    );
  });

  test('secure key provider retains the same key across recreation', () async {
    final storage = _MemorySecureValues();
    final first =
        await SecureEd25519KeyProvider(store: storage).loadOrCreateKeyPair();
    final recreated =
        await SecureEd25519KeyProvider(store: storage).loadOrCreateKeyPair();

    expect(
      (await first.extractPublicKey()).bytes,
      (await recreated.extractPublicKey()).bytes,
    );
    expect(storage.values, contains('relayx.security.ed25519_seed.v1'));
  });

  test('public fingerprint is stable and contains no private seed material',
      () async {
    final storage = _MemorySecureValues()
      ..values['relayx.security.ed25519_seed.v1'] = base64Encode(_seed);
    final provider = SecureEd25519KeyProvider(store: storage);

    final fingerprint = await provider.publicKeyFingerprint();

    expect(fingerprint, matches(RegExp(r'^SHA-256(:[A-F0-9]{2}){32}$')));
    expect(fingerprint, isNot(contains(base64Encode(_seed))));
    expect(await provider.publicKeyFingerprint(), fingerprint);
  });
}

Future<SosEnvelope> _signedMessage() async => Ed25519SosMessageSigner(
      keyProvider: SecureEd25519KeyProvider(
        store: _MemorySecureValues()
          ..values['relayx.security.ed25519_seed.v1'] = base64Encode(_seed),
      ),
    ).sign(_message());

Future<Ed25519SosMessageAuthenticator> _authenticator() async {
  final trusted = _TrustedKeys();
  final pair = await Ed25519().newKeyPairFromSeed(_seed);
  trusted.keys[_originId] = await pair.extractPublicKey();
  return Ed25519SosMessageAuthenticator(trustedKeys: trusted);
}

SosEnvelope _message() => SosEnvelope(
      messageId: 'SOS-known-key',
      originId: _originId,
      createdAt: DateTime.utc(2026, 10, 1, 10),
      expiresAt: DateTime.utc(2026, 10, 1, 10, 5),
      ttlSeconds: 300,
      hopCount: 0,
      hopLimit: 8,
      payload: const {
        'location': {
          'latitude': 12.5,
          'longitude': 77.5,
          'accuracyMeters': 3.0,
          'altitudeMeters': 900.0,
        },
      },
    );
