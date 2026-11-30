# SOS Protocol v1

The canonical JSON shape is `contracts/sos-message.schema.json`; delivery states are `contracts/delivery-status.schema.json`. Field names on the wire are camelCase. Timestamps must include a timezone and are normalized to UTC by the API.

The shared fixture `contracts/fixtures/sos-message-v1-active.json` is the cross-language compatibility example used by Dart and backend tests. Its `originId` is an opaque installation identity: generate a random UUID v4 once per app installation and persist it in app-private storage so it survives process restarts. Never derive it from device brand/model, Bluetooth address, or another hardware identifier. Reinstallation creates a new installation identity. An opaque ID alone does not authenticate a sender. Mobile now signs v1 origin fields with Ed25519 and stores the private seed in platform secure storage. A receiver accepts a signature only when `keyId` equals `originId` and that key is explicitly present in its trusted-key store. Key distribution, peer enrollment, rotation, revocation, and recovery are not implemented, so production trust is incomplete and unknown keys are rejected.

Legacy mobile messages have no trustworthy `originId` or v1 envelope metadata. A future adapter may map a locally created legacy SOS to v1 using the current installation identity. It must not infer identity for a received legacy frame from its `deviceId`; until a safe legacy migration policy exists, such a frame must not be forwarded or uploaded as an authenticated v1 message.

## Identity and duplicate detection

- `messageId` is assigned once by the origin, remains unchanged across relays/transports/backend sync, and is the deduplication key. Do not use relay count, peer ID, or payload hash as a substitute.
- Receivers validate schema, expiry, bounds, and origin authentication before accepting an SOS.
- Claiming a message ID in a local seen-message store must be atomic across simultaneous BLE/P2P arrivals. Duplicate frames must not fan out multiple peer relays.
- Retain seen IDs for at least the maximum message lifetime plus the documented clock-skew allowance. Persist across process restarts where the product reliability target requires it.
- The local MessageStore is limited to deduplication metadata (message ID, origin ID, and expiry); it does not retain a second general-purpose copy of every SOS payload. The durable backend sync queue is the separate persisted payload owner until backend acknowledgement. This does not decide whether peer relay sends need their own durable queue; that remains outside this protocol step.
- Backend ingestion is idempotent on `messageId`; retries must return a duplicate acknowledgement instead of creating another record.
- Deduplication state and relay policy are separate concerns. A seen-message store does not choose which peers receive a relay.

## Lifetime and hops

- `createdAt` is the origin creation time; `expiresAt` is the absolute validity deadline.
- `ttlSeconds` is remaining message lifetime and must never increase as a message moves through the system. Expired messages are discarded and are not relayed or listed as active.
- `hopCount` is the number of forwarding hops already taken. A forward must increment it, and no message may be forwarded when `hopCount >= hopLimit`.
- `hopLimit` is an envelope safety bound, not a routing/relay algorithm. The research-selected policy remains behind `RelayStrategy`.

## Acknowledgements and delivery status

`delivery-status.schema.json` defines two independent status vocabularies. `peerDeliveryStatus` describes link/local acceptance and peer relay (`received`, `accepted`, `duplicate`, `relay_queued`, `failed`, `expired`). `backendSyncStatus` describes backend queue/upload (`pending`, `queued`, `syncing`, `duplicate`, `delivered_to_backend`, `failed`, `expired`).

### Legacy Delivery Status Compatibility

The previous API emitted two `deliveryStatus` values: `delivered_to_backend` after persistence (HTTP 201), and `duplicate` when the `messageId` already existed (HTTP 200). Their migration mapping is:

| Previous API `deliveryStatus` | `backendSyncStatus` | `duplicate` |
|---|---|---|
| `delivered_to_backend` | `delivered_to_backend` | `false` |
| `duplicate` | `duplicate` | `true` |

The old shared Pydantic enum also listed `received`, `accepted`, `relay_queued`, `failed`, and `expired`, but the legacy API response route did not emit them. `received`, `accepted`, and `relay_queued` are peer/link states and have no backend-sync mapping. `failed` and `expired` lack a reliable backend-versus-peer context when found in an old generic status value, so they must not be mechanically converted; the producing subsystem must be known. New states `pending`, `queued`, and `syncing` have no legacy equivalent.

The API now exposes `backendSyncStatus` as its sole response status field. The legacy `deliveryStatus` field has been removed. `backendSyncStatus` represents backend synchronization only and does not prove peer delivery. The response model rejects a response if the `duplicate` boolean disagrees with whether `backendSyncStatus` is `duplicate`. Peer/link state belongs in its separate status dimension and cannot be inferred from the backend response.

No delivery status means emergency responders have received, acknowledged, or acted on the SOS. The current API supports backend-persisted and duplicate responses. Transport and mobile durable-queue acknowledgements remain interface-level work.

## Authentication extension

The v1 `authentication` object used by the mobile implementation has `algorithm: "Ed25519"`, `keyId` (equal to the message `originId`), and a base64 Ed25519 `signature`. The signature covers a deterministic JSON representation of `schemaVersion`, `messageId`, `originId`, `createdAt`, `expiresAt`, `hopLimit`, `status`, and the complete `location` object. Relays may decrement `ttlSeconds` and increment `hopCount`; those two mutable fields are excluded. The signature is preserved unchanged during forwarding.

The implementation provides Ed25519 signing, verification, secure private-seed persistence, and a secure trusted-public-key store. The backend currently validates the authentication field shape but does not cryptographically verify it. The mobile implementation does not establish trust or distribute public keys. The default app trust store is empty, therefore messages from unknown peers fail authentication and are not persisted or relayed. Test fixtures use deterministic known keys; this does not constitute production key provisioning or a completed identity system.
