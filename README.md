# RELAYX

RELAYX is an offline emergency SOS communication project exploring device-to-device communication and multi-hop forwarding. This repository contains a Flutter mobile application, a FastAPI backend foundation, a static dashboard foundation, and shared protocol contracts.

## Current status

- The Flutter app creates signed SOS envelopes and stores them locally before attempting peer delivery. Google Nearby Connections searches for peers, and the active relay strategy forwards accepted messages to other connected peers until expiry or the hop limit. BLE advertising is not active; Classic Bluetooth/SPP is out of scope.
- Receivers verify Ed25519 signatures against manually enrolled peer keys. Every relay and gateway device must trust the SOS origin key before accepting and forwarding it.
- `backend/app/` provides a versioned API, SQLite-default persistence configuration, SOS schemas, and health and SOS endpoints.
- `dashboard/` provides a decoupled API client, SOS list, UI states, and a vendor-neutral map adapter seam.
- `contracts/` defines the v1 SOS envelope and delivery states.

An internet-connected gateway uploads queued SOS records while the app is open when built with `RELAYX_API_BASE_URL` set to a reachable HTTPS API ending in `/api/v1`. The mobile Feed loads active backend SOS records and plots their locations on OpenStreetMap tiles. These radio, gateway, and map flows still require validation on the review phones and backend. Messages with unknown signing keys are rejected.

## Architecture and team workflow

See [architecture](docs/architecture.md), [network interface specification](docs/network-interface.md), [SOS protocol and acknowledgements](docs/protocol.md), [API specification](docs/openapi.yaml), and [contribution guide](CONTRIBUTING.md). Ownership is divided across four developers: mobile application, connectivity/security/research, backend/protocol, and dashboard/integration.

## Development setup

See [development setup](docs/development-setup.md) for mobile, API, and dashboard commands.

## Shared SOS protocol

The v1 JSON Schema is [contracts/sos-message.schema.json](contracts/sos-message.schema.json), with shared fixtures under `contracts/fixtures/`. Message identity is stable across transports and is the deduplication key. The coordinator rejects expired, invalid, unauthenticated, and legacy-format incoming frames; accepted v1 messages are deduplicated and stored with a durable backend-sync outbox record. The outbox does not currently have an upload worker. Delivery status distinguishes peer/link state from backend synchronization; neither means emergency responders have acted.

## Important safety and privacy note

SOS data contains sensitive location information. Mobile Ed25519 signing and secure private-key storage are implemented, but production trust enrollment, key distribution, rotation, revocation, and recovery are not. Do not use real personal location data in development fixtures or log raw SOS payloads.
