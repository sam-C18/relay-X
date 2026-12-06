# RELAYX

RELAYX is an offline emergency SOS communication project exploring device-to-device communication and multi-hop forwarding. This repository contains a Flutter mobile application, a FastAPI backend foundation, a static dashboard foundation, and shared protocol contracts.

## Current status

- The Flutter app preserves its existing SOS UI, GPS, Google Nearby Connections manager, and BLE implementation. `CommunicationPort` adapters now wrap the existing Nearby and BLE managers; physical-device radio behavior remains unverified. Classic Bluetooth/SPP is out of scope (a future replaceable adapter is possible).
- `mobile_app/lib/foundation/` contains communication, relay strategy, network status, repository, payload codec, security, queue contracts, an inbound coordinator, and test fakes. The relay algorithm is intentionally unselected.
- `backend/app/` provides a versioned API, SQLite-default persistence configuration, SOS schemas, and health and SOS endpoints.
- `dashboard/` provides a decoupled API client, SOS list, UI states, and a vendor-neutral map adapter seam.
- `contracts/` defines the v1 SOS envelope and delivery states.

This is a development foundation, not a claim of production readiness. The app-scoped `InboundCoordinator` owns the v1 receive path, validates and authenticates frames, and uses SQLite to deduplicate accepted message IDs and persist backend-sync outbox records. Confirmed local SOS messages are converted to v1, signed, persisted, and sent through the same protocol boundary. A backend upload worker, peer key enrollment/distribution, physical-device radio verification, and a real map SDK adapter are not complete. Unknown signing keys are rejected. The default `RelayStrategy` defers forwarding; multi-hop forwarding is not operational.

## Architecture and team workflow

See [architecture](docs/architecture.md), [network interface specification](docs/network-interface.md), [SOS protocol and acknowledgements](docs/protocol.md), [API specification](docs/openapi.yaml), and [contribution guide](CONTRIBUTING.md). Ownership is divided across four developers: mobile application, connectivity/security/research, backend/protocol, and dashboard/integration.

## Development setup

See [development setup](docs/development-setup.md) for mobile, API, and dashboard commands.

## Shared SOS protocol

The v1 JSON Schema is [contracts/sos-message.schema.json](contracts/sos-message.schema.json), with shared fixtures under `contracts/fixtures/`. Message identity is stable across transports and is the deduplication key. The coordinator rejects expired, invalid, unauthenticated, and legacy-format incoming frames; accepted v1 messages are deduplicated and stored with a durable backend-sync outbox record. The outbox does not currently have an upload worker. Delivery status distinguishes peer/link state from backend synchronization; neither means emergency responders have acted.

## Important safety and privacy note

SOS data contains sensitive location information. Mobile Ed25519 signing and secure private-key storage are implemented, but production trust enrollment, key distribution, rotation, revocation, and recovery are not. Do not use real personal location data in development fixtures or log raw SOS payloads.
