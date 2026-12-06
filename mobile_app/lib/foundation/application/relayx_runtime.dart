import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../adapters/ble_communication_adapter.dart';
import '../adapters/nearby_communication_adapter.dart';
import '../contracts/relay_strategy.dart';
import '../contracts/sos_protocol.dart';
import '../identity/installation_identity_provider.dart';
import '../persistence/sqlite_sos_storage.dart';
import '../security/ed25519_sos_authentication.dart';
import '../../network/ble_manager.dart';
import '../../network/wifi_direct_manager.dart';
import '../../sos/sos_repository.dart';
import 'inbound_coordinator.dart';
import 'local_sos_envelope_factory.dart';
import 'local_sos_publisher.dart';
import 'multi_transport_communication_port.dart';

/// Delays relay behavior until a research-owned strategy is supplied. This is
/// an explicit no-forwarding default, not a selected relay algorithm.
class ResearchPendingRelayStrategy implements RelayStrategy {
  const ResearchPendingRelayStrategy();

  @override
  Future<RelayDecision> decide(RelayContext context) async =>
      const RelayDecision(disposition: RelayDisposition.defer);
}

/// App-scoped composition for the v1 pipeline and the existing radio managers.
class RelayxRuntime {
  RelayxRuntime._({
    required this.storage,
    required this.communication,
    required this.coordinator,
    required this.localPublisher,
    required this.envelopeFactory,
    required this.bleAdapter,
    required this.nearbyAdapter,
    required this.localOriginId,
    required this.keyProvider,
  });

  final SqliteSosStorage storage;
  final MultiTransportCommunicationPort communication;
  final InboundCoordinator coordinator;
  final LocalSosPublisher localPublisher;
  final LocalSosEnvelopeFactory envelopeFactory;
  final BleCommunicationAdapter bleAdapter;
  final NearbyCommunicationAdapter nearbyAdapter;
  final String localOriginId;
  final SecureEd25519KeyProvider keyProvider;

  Future<String> localPublicKeyFingerprint() =>
      keyProvider.publicKeyFingerprint();

  static Future<RelayxRuntime> createDefault({
    RelayStrategy relayStrategy = const ResearchPendingRelayStrategy(),
  }) async {
    const secureStorage = FlutterSecureStorage();
    final secureValues = FlutterSecureValueStore(storage: secureStorage);
    final keyProvider = SecureEd25519KeyProvider(store: secureValues);
    final trustedKeys = FlutterSecureTrustedPublicKeyStore(store: secureValues);
    final identityProvider = InstallationIdentityProvider(
      store: SharedPreferencesInstallationIdentityStore(),
    );
    final originId = await identityProvider.getOriginId();
    final storage = await SqliteSosStorage.open();
    final ble = BleCommunicationAdapter(manager: BleManager());
    final nearby = NearbyCommunicationAdapter(manager: WifiDirectManager());
    final communication = MultiTransportCommunicationPort([ble, nearby]);
    const codec = JsonSosPayloadCodec();
    final authenticator =
        Ed25519SosMessageAuthenticator(trustedKeys: trustedKeys);
    final coordinator = InboundCoordinator(
      communication: communication,
      repository: SosRepository(),
      relayStrategy: relayStrategy,
      codec: codec,
      authenticator: authenticator,
      backendQueue: storage,
      localDeviceId: originId,
    );
    final signer = Ed25519SosMessageSigner(keyProvider: keyProvider);
    return RelayxRuntime._(
      storage: storage,
      communication: communication,
      coordinator: coordinator,
      localPublisher: LocalSosPublisher(
        signer: signer,
        queue: storage,
        communication: communication,
        codec: codec,
      ),
      envelopeFactory: LocalSosEnvelopeFactory(
        identityProvider: identityProvider,
        policy: const SosV1MessagePolicy(
          expiresAfter: Duration(minutes: 5),
          ttlSeconds: 300,
          hopLimit: 8,
        ),
      ),
      bleAdapter: ble,
      nearbyAdapter: nearby,
      localOriginId: originId,
      keyProvider: keyProvider,
    );
  }

  Future<void> start() => coordinator.start();

  Future<void> dispose() async {
    await coordinator.stop();
    await bleAdapter.dispose();
    await nearbyAdapter.dispose();
    await communication.dispose();
    await storage.close();
  }
}
