import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../contracts/sos_protocol.dart';

/// Trust/key provisioning is an application policy. This API returns a key
/// only after the caller has explicitly trusted its keyId.
abstract interface class TrustedPublicKeyStore {
  Future<SimplePublicKey?> findTrustedPublicKey(String keyId);
}

abstract interface class Ed25519KeyProvider {
  Future<SimpleKeyPair> loadOrCreateKeyPair();
}

abstract interface class SecureValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class FlutterSecureValueStore implements SecureValueStore {
  FlutterSecureValueStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
}

/// Persists an Ed25519 seed in platform secure storage. The seed is generated
/// once and is never derived from installation or device identity.
class SecureEd25519KeyProvider implements Ed25519KeyProvider {
  SecureEd25519KeyProvider({
    required SecureValueStore store,
    Random? secureRandom,
  })  : _store = store,
        _secureRandom = secureRandom ?? Random.secure();

  static const _seedKey = 'relayx.security.ed25519_seed.v1';
  final SecureValueStore _store;
  final Random _secureRandom;
  Future<SimpleKeyPair>? _keyPairFuture;

  @override
  Future<SimpleKeyPair> loadOrCreateKeyPair() {
    final pending = _keyPairFuture;
    if (pending != null) return pending;
    final loading = _loadOrCreate();
    _keyPairFuture = loading;
    return loading.catchError((Object error, StackTrace stackTrace) {
      if (identical(_keyPairFuture, loading)) _keyPairFuture = null;
      Error.throwWithStackTrace(error, stackTrace);
    });
  }

  Future<SimpleKeyPair> _loadOrCreate() async {
    final stored = await _store.read(_seedKey);
    final seed = stored == null
        ? List<int>.generate(32, (_) => _secureRandom.nextInt(256))
        : base64Decode(stored);
    if (seed.length != 32) {
      throw StateError('Stored Ed25519 seed has an invalid length');
    }
    final keyPair = await Ed25519().newKeyPairFromSeed(seed);
    if (stored == null) await _store.write(_seedKey, base64Encode(seed));
    return keyPair;
  }

  Future<String> publicKeyFingerprint() async {
    final publicKey = await (await loadOrCreateKeyPair()).extractPublicKey();
    final digest = await Sha256().hash(publicKey.bytes);
    final fingerprint = digest.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(':');
    return 'SHA-256:$fingerprint';
  }

  Future<String> publicKeyBase64() async => base64Encode(
        (await (await loadOrCreateKeyPair()).extractPublicKey()).bytes,
      );
}

/// Secure storage for keys admitted by an explicit local trust decision.
/// This does not distribute keys or establish trust by itself.
class FlutterSecureTrustedPublicKeyStore implements TrustedPublicKeyStore {
  FlutterSecureTrustedPublicKeyStore({required SecureValueStore store})
      : _store = store;

  static const _prefix = 'relayx.security.trusted_ed25519.';
  final SecureValueStore _store;

  String _storageKey(String keyId) =>
      '$_prefix${base64Url.encode(utf8.encode(keyId))}';

  Future<void> trust(String keyId, List<int> publicKeyBytes) async {
    if (keyId.isEmpty || publicKeyBytes.length != 32) {
      throw ArgumentError('Expected a key ID and 32-byte Ed25519 public key');
    }
    await _store.write(_storageKey(keyId), base64Encode(publicKeyBytes));
  }

  @override
  Future<SimplePublicKey?> findTrustedPublicKey(String keyId) async {
    final encoded = await _store.read(_storageKey(keyId));
    if (encoded == null) return null;
    final bytes = base64Decode(encoded);
    if (bytes.length != 32) return null;
    return SimplePublicKey(bytes, type: KeyPairType.ed25519);
  }
}

class Ed25519SosMessageSigner implements SosMessageSigner {
  Ed25519SosMessageSigner({required Ed25519KeyProvider keyProvider})
      : _keyProvider = keyProvider;

  final Ed25519KeyProvider _keyProvider;

  /// Signs stable origin content. ttlSeconds and hopCount are intentionally
  /// excluded because relays decrease/increment them while preserving origin
  /// authentication. expiresAt and hopLimit remain signed and immutable.
  @override
  Future<SosEnvelope> sign(SosEnvelope message) async {
    final pair = await _keyProvider.loadOrCreateKeyPair();
    final signature = await Ed25519().sign(
      _canonicalOriginBytes(message),
      keyPair: pair,
    );
    return message.withAuthentication({
      'algorithm': 'Ed25519',
      'keyId': message.originId,
      'signature': base64Encode(signature.bytes),
    });
  }
}

class Ed25519SosMessageAuthenticator implements MessageAuthenticator {
  Ed25519SosMessageAuthenticator({required TrustedPublicKeyStore trustedKeys})
      : _trustedKeys = trustedKeys;

  final TrustedPublicKeyStore _trustedKeys;

  @override
  Future<bool> verify(SosEnvelope message) async {
    final authentication = message.authentication;
    if (authentication == null ||
        authentication.length != 3 ||
        authentication['algorithm'] != 'Ed25519' ||
        authentication['keyId'] != message.originId ||
        authentication['signature'] is! String) {
      return false;
    }
    final keyId = authentication['keyId']! as String;
    final publicKey = await _trustedKeys.findTrustedPublicKey(keyId);
    if (publicKey == null) return false;
    try {
      final signatureBytes =
          base64Decode(authentication['signature']! as String);
      if (signatureBytes.length != 64) return false;
      return Ed25519().verify(
        _canonicalOriginBytes(message),
        signature: Signature(signatureBytes, publicKey: publicKey),
      );
    } on FormatException {
      return false;
    }
  }
}

/// Deterministic, ordered JSON representation of signed immutable fields.
List<int> _canonicalOriginBytes(SosEnvelope message) {
  final location = message.payload['location'];
  if (location is! Map<String, Object?>) {
    throw const FormatException('SOS location is required for signing');
  }
  final signedLocation = <String, Object?>{
    'latitude': location['latitude'],
    'longitude': location['longitude'],
    'accuracyMeters': location['accuracyMeters'],
    if (location.containsKey('altitudeMeters'))
      'altitudeMeters': location['altitudeMeters'],
  };
  return utf8.encode(jsonEncode(<String, Object?>{
    'schemaVersion': '1.0',
    'messageId': message.messageId,
    'originId': message.originId,
    'createdAt': message.createdAt.toUtc().toIso8601String(),
    'expiresAt': message.expiresAt.toUtc().toIso8601String(),
    'hopLimit': message.hopLimit,
    'status': message.status,
    'location': signedLocation,
  }));
}
