# Development Setup

## Prerequisites

- Flutter SDK compatible with the constraint in `mobile_app/pubspec.yaml`.
- Python 3.11 or newer for the current backend typing and dependency set.
- A modern browser for the static dashboard.
- Android/iOS development tools only when working with physical device transports.

## Mobile

```powershell
cd mobile_app
flutter pub get
flutter analyze
flutter test
```

To let an internet-connected Android gateway upload queued SOS messages and
load the shared SOS feed, set `RELAYX_API_BASE_URL` at launch/build time to
the team's reachable HTTPS API URL ending in `/api/v1`.

Without this value, peer relays and the local SOS queue still run, but the
gateway cannot sync with or load the backend.

The mock communication port and mock network status monitor run without radios. Existing plugin-backed transport code still needs device permissions and device testing.

## Backend

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
uvicorn app.main:app --reload
```

Set `RELAYX_DATABASE_URL` to choose the SQLAlchemy database URL. The default is a local SQLite file. Run tests with `cd backend; python -m pytest`.

## Dashboard

Start the API, then serve the `dashboard` directory from a local HTTP server whose origin is allowed by the backend development CORS configuration. For example:

```powershell
cd dashboard
python -m http.server 5500
```

Open `http://127.0.0.1:5500`. The API client defaults to `http://127.0.0.1:8000/api/v1`; set `window.RELAYX_API_BASE_URL` before the module loads to override it. The map SDK is intentionally not selected; inject an adapter implementing `render(messages)` and optional `dispose()`.

## Shared protocol

The v1 SOS schema is `contracts/sos-message.schema.json`, with cross-language examples in `contracts/fixtures/`. A locally confirmed SOS is mapped to a v1 envelope, signed, and persisted in SQLite with a backend-sync outbox record before the same canonical bytes are sent through BLE and Google Nearby Connections. Incoming v1 frames from those adapters are owned by the app-scoped `InboundCoordinator`, which validates expiry and protocol fields, verifies authentication against explicitly trusted keys, and atomically deduplicates/persists accepted messages and their outbox records. Unsupported legacy-format incoming frames are rejected rather than promoted to v1. The default relay strategy defers forwarding, so multi-hop forwarding is not operational. The outbox is durable, but a backend upload worker and production key enrollment/distribution are not implemented. BLE and Nearby radio behavior still requires physical-device testing.
