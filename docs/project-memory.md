# SolutionLTControl Project Memory

## Scope
- Active projects:
  - `solutionltcontrol` (mobile, Android/HarmonyOS/iOS)
  - `LTControlWPF/LTControl.WPF` (desktop WPF)
  - `LTControlServerPy` (server, Flask + MySQL)
- Ignored for implementation:
  - `LTControlServer` (legacy)
  - `SolutionLTControlHelp` (auxiliary tool)

## Non-Regression Constraint
- Existing data acquisition, parsing, display, and sync logic must remain unchanged.
- New capabilities must be added as isolated modules and opt-in flows.

## Protocol Facts
- Mobile parser entry: `solutionltcontrol/lib/services/communication/parsers/protocol_parser.dart`, `SimpleProtocolParser.parseBytes`.
- WPF parser entry: `LTControlWPF/LTCore/SerialPortManager.cs`, `DoParse`.
- WPF `Manage.FuncDataRecv` is a throttling/dispatch layer, not the packet parser.
- Shared frame format (11 bytes):
  - Byte0: `0x10`
  - Byte1: `0x08`
  - Byte2: device type code
  - Byte3: unit/function code
  - Byte4-8: five data digits (`0x0A` as blank)
  - Byte9: decimals/sign metadata
  - Byte10: checksum (sum from index 1 to n-2 modulo 256)

## Architecture Snapshot
- Mobile:
  - Communication parse: `protocol_parser.dart`
  - Data pipeline: `lib/services/data/data_pipeline.dart`
  - Existing auth/sync: `lib/services/api/api_client_http.dart`, `lib/services/sync/sync_service.dart`
- WPF:
  - Device input: `LTControlWPF/LTCore/SerialPortManager.cs`
  - Dispatch/throttle: `LTControlWPF/LTCore/Manage.cs`
  - Main layout/nav: `LTControlWPF/LTControl.WPF/Views/MainView.xaml`
- Server:
  - App bootstrap: `LTControlServerPy/app.py`
  - Existing API modules: `LTControlServerPy/api/auth.py`, `LTControlServerPy/api/data_sync.py`
  - Model base: `LTControlServerPy/models/base.py`

## Device Concept Dictionary
- Data collector device:
  - Physical instrument that outputs measurement packets.
- Relay device:
  - Air780EP-based DTU bridge that forwards collector data to server.
- Manual device:
  - User-defined logical device for direct PC/mobile collection scenarios.
- Business device id:
  - Server-level stable id used across reinstall/login/sync for ownership and data stream identity.
- Hardware id:
  - Physical identifier (for relay device binding), for example IMEI/SN/module id.
- Local platform device id:
  - Client runtime id (phone/PC id) used by old sync API; must not be confused with business device id.

## ID Naming Rules (Required)
- `hardware_id`: immutable relay hardware identity.
- `business_device_id`: primary id for ownership/data stream.
- `stream_id`: optional logical continuous stream identity per business device.
- `client_installation_id`: app installation/runtime client id.
- Keep old fields unchanged in legacy APIs; use new fields in new modules.

## New Incremental Module Targets
- Server (`LTControlServerPy`):
  - `gateway_ingest`: relay device ingest endpoint and decode entry
  - `device_registry`: device and binding lifecycle
  - `entitlement`: activation and cross-account permission
  - `billing`: payment order/callback placeholder
  - `dashboard`: realtime board endpoint/page
- WPF:
  - Add user module entry on left nav
  - Add login/session service and dashboard web view entry
- Mobile:
  - Add device registry service
  - Add activation/payment entry page
  - Add dashboard web view page

## Data Semantics
- One device corresponds to one continuously growing dataset over time.
- No run-count/session-count as primary user concept.
- Queries and charts are timeline-first (`business_device_id` + time range).

## Delivery Sequence
1. Project memory document and terminology rules.
2. Server module skeleton and unified device model.
3. WPF user info + login + dashboard entry.
4. Mobile device management + activation/payment + dashboard entry.
5. Relay protocol and security specification.
6. End-to-end validation checklist.

## Implementation Progress Snapshot
- Completed baseline modules:
  - Server: `models/device.py`, `api/device_registry.py`, `api/entitlement.py`, `api/billing.py`, `api/dashboard.py`, `api/relay_ingest.py`
  - WPF: user panel and dashboard window under `LTControlWPF/LTControl.WPF/Views`
  - WPF local direct connect dashboard: `DashboardPanel`, `LocalDirectConnectService`, doc `docs/wpf-local-direct-connect.md`
  - Mobile: device registry, activation/payment, dashboard pages under `solutionltcontrol/lib/presentation`
- In-progress hardening:
  - Realtime dashboard streaming (SSE/Web) and board auto refresh
  - WPF login window flow and device binding operations
  - Mobile bootstrap sync of bound devices for reinstall scenarios
