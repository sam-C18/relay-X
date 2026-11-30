# Mobile application

This Flutter app contains the existing SOS screens and platform communication experiments, plus a new foundation under `lib/foundation/`.

The foundation defines replaceable communication and relay interfaces, a protocol codec, an app-scoped inbound coordinator, SQLite message/outbox persistence, Ed25519 signing, secure key storage, network status monitoring, and in-memory fakes. Confirmed local messages are signed, persisted, and broadcast as the same v1 bytes through BLE and Google Nearby Connections. `NearbyCommunicationAdapter` wraps Google Nearby Connections (the underlying manager retains its historical `wifi_direct_manager.dart` filename), and `BleCommunicationAdapter` wraps the existing BLE manager. `InboundCoordinator` is the sole app-level owner of incoming v1 frames: it validates and authenticates them, deduplicates and persists accepted messages, and delegates relay decisions to `RelayStrategy`. Unsupported legacy frames are rejected at the v1 boundary; screen-level legacy receive listeners are not active. SQLite also persists backend-sync outbox records, but no backend upload worker is implemented. Unknown signing keys are rejected; key enrollment/distribution is not implemented. The default relay strategy defers forwarding, so multi-hop forwarding is not operational. Classic Bluetooth/SPP is out of scope; a future adapter may be added without changing the communication contract. Radio behavior requires physical-device testing.

Run checks from this directory:

```powershell
flutter pub get
flutter analyze
flutter test
```

See the root [development setup](../docs/development-setup.md), [network interface](../docs/network-interface.md), and [architecture](../docs/architecture.md).
