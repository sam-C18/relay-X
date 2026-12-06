import '../../models/sos_message.dart';
import '../contracts/sos_protocol.dart';
import '../identity/installation_identity_provider.dart';

/// Protocol lifetime settings. All values must be supplied by composition;
/// this configuration does not choose or encode a relay strategy.
class SosV1MessagePolicy {
  const SosV1MessagePolicy({
    required this.expiresAfter,
    required this.ttlSeconds,
    required this.hopLimit,
  });

  final Duration expiresAfter;
  final int ttlSeconds;
  final int hopLimit;

  void validate() {
    if (expiresAfter <= Duration.zero ||
        expiresAfter.inMilliseconds % Duration.millisecondsPerSecond != 0 ||
        ttlSeconds <= 0 ||
        expiresAfter.inSeconds != ttlSeconds ||
        hopLimit < 0) {
      throw ArgumentError('Invalid SOS v1 lifetime or hop-limit policy');
    }
  }
}

/// Carries the user-confirmed UI model and its one-time v1 representation.
class ConfirmedSosMessage {
  const ConfirmedSosMessage({
    required this.legacyMessage,
    required this.envelope,
  });

  final SosMessage legacyMessage;
  final SosEnvelope envelope;
}

/// Converts a locally originated, user-confirmed legacy model to protocol v1.
class LocalSosEnvelopeFactory {
  LocalSosEnvelopeFactory({
    required InstallationIdentityProvider identityProvider,
    required SosV1MessagePolicy policy,
  })  : _identityProvider = identityProvider,
        _policy = policy {
    _policy.validate();
  }

  final InstallationIdentityProvider _identityProvider;
  final SosV1MessagePolicy _policy;

  Future<ConfirmedSosMessage> createConfirmed(SosMessage message) async {
    final originId = await _identityProvider.getOriginId();
    final createdAt = message.timestamp.toUtc();
    final envelope = SosEnvelope(
      messageId: message.messageId,
      originId: originId,
      createdAt: createdAt,
      expiresAt: createdAt.add(_policy.expiresAfter),
      ttlSeconds: _policy.ttlSeconds,
      hopCount: 0,
      hopLimit: _policy.hopLimit,
      payload: {
        'location': {
          'latitude': message.latitude,
          'longitude': message.longitude,
          'accuracyMeters': message.accuracy,
          'altitudeMeters': message.altitude,
        },
      },
      status: message.isActive ? 'active' : 'cancelled',
    );
    return ConfirmedSosMessage(legacyMessage: message, envelope: envelope);
  }
}
