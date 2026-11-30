# RELAYX Architecture

## System boundary

The repository is a monorepo with independently runnable mobile, API, and dashboard applications. The shared protocol is the integration boundary; application modules do not import another application's implementation.

```mermaid
flowchart LR
  subgraph Mobile[Mobile application]
    UI[Presentation] --> UC[SOS use cases]
    UC --> GPS[Location provider]
    UC --> OUTBOX[Durable backend sync queue]
    T[Transport registry] --> IN[App-scoped inbound coordinator]
    IN --> AUTH[Identity and message authentication]
    IN --> SEEN[Seen-message repository]
    IN --> STRATEGY[RelayStrategy interface]
    STRATEGY --> PEER[Peer relay dispatch]
    PEER --> T
    IN --> OUTBOX
    T --> ADAPTERS[BLE / Nearby / future adapters]
  end
  T <--> PEERS[Nearby devices]
  OUTBOX --> GW[Gateway worker]
  GW --> API[Versioned FastAPI]
  API --> DB[(Database)]
  API --> DASH[Dashboard API client]
  CONTRACT[Shared versioned protocol] -.-> T
  CONTRACT -.-> API
  CONTRACT -.-> DASH
```

Peer relay and backend delivery are separate paths. Relay decisions schedule peer sends directly through the transport registry; backend synchronization uses a durable queue and retrying gateway. Backend availability must not gate peer forwarding.

The inbound coordinator owns the app-scoped receive → authenticate → deduplicate → enqueue → relay-decision loop. Screens present state and invoke use cases; they do not own transport subscriptions.

## Mobile module boundaries

- `foundation/contracts`: communication, relay strategy, repository, network status, protocol codec, authentication, and backend queue seams.
- `foundation/application`: app-scoped inbound orchestration. Dependencies are constructor-injected.
- `foundation/testing`: deterministic fakes. No radio plugins are needed for contract tests.
- `foundation/adapters`: `NearbyCommunicationAdapter` wraps Google Nearby Connections through the legacy `WifiDirectManager`; `BleCommunicationAdapter` wraps `flutter_reactive_ble`. Both expose opaque frames through `CommunicationPort`. The legacy typed-message listeners remain active for existing screens until a separately approved single-path receive cutover. Neither adapter chooses a relay policy. Classic Bluetooth/SPP is out of scope; a future adapter could be added against the same contract.
- `network`, `services`, `sos`, `gateway`: preserved existing implementation areas. Adapter presence does not mean hardware behavior has been verified; BLE and Nearby radio testing on physical devices remains outstanding.

Confirmed local SOS messages cross the application mapper into v1, are signed and persisted with their backend outbox record before transport broadcast. BLE and Nearby receive opaque v1 bytes into the app-scoped coordinator. Legacy typed receive listeners remain active for legacy frames; the coordinator rejects legacy payloads rather than promoting them to authenticated v1.

## Backend boundaries

`backend/app/api/v1` owns HTTP routes, `schemas` own request/response validation, `db` owns persistence models, and `core` owns configuration and sessions. `/healthz` is unversioned operational health; application resources are under `/api/v1`.

## Dashboard boundaries

`dashboard/src/api-client.js` owns HTTP access. `sos-list.js` renders message summaries. `map-view.js` defines an injected map-provider seam without selecting an SDK. Loading, empty, and error states are presented independently of API behavior.

## Dependency and security rules

- Domain contracts do not depend on Flutter plugins, FastAPI, a map SDK, or a relay strategy implementation.
- Transport adapters deliver frames; they do not decide which messages to relay.
- Relay strategy implementations are selected through dependency injection. No final algorithm is selected by this foundation.
- SOS payloads are untrusted until Ed25519 verification succeeds against an explicitly trusted public key. Private key persistence and signature verification are implemented; key distribution, enrollment, rotation, and revocation remain unresolved, so production authentication is incomplete.
- Avoid logging coordinates or raw payloads. Establish retention, privacy, and operational access rules before production use.
