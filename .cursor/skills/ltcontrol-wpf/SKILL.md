---
name: ltcontrol-wpf
description: Develop and debug the SolutionLTControl WPF app (LTControl.WPF). Use for serial port, dashboard/kanban, MainPanel data flow, LTCore.Manage, ComTest simulator, and MVVM in LTBLL.
---

# MeterHelper / LTControl - Full System Reference

## System Architecture

```
Data Collection Instrument ──serial──► Air780EP Relay ──HTTP/HMAC──► Flask Server (MeterHelper.cn)
         │                                                                │
         ├──serial──► WPF Desktop ──REST API──────────────────────────────┤
         │                   └──WebView2──► Server Dashboard Pages        │
         └──bluetooth──► Flutter Mobile ──REST API────────────────────────┘
                              └──WebView──► Server Dashboard Pages
```

### Components

| Component | Location | Stack |
|-----------|----------|-------|
| WPF Desktop | `LTControlWPF/LTControl.WPF/` | .NET 8 WPF, C# |
| Business Logic | `LTControlWPF/LTBLL/` | ViewModels, services |
| Serial Core | `LTControlWPF/LTCore/` | Serial I/O, protocol parsing |
| Flutter Mobile | `solutionltcontrol/` | Dart, Flutter |
| Python Server | `LTControlServerPy/` | Flask 3.1, MySQL, JWT |
| ComTest Simulator | `ComTest/` | .NET 4.8 WinForms |
| Collector Simulator | `LTControlWPF/CollectorSimulator/` | .NET 8 Console |
| Relay Simulator | `RelaySimulator/` | Python, pyserial |
| Ignored projects | `LTControlServer/`, `SolutionLTControlHelp/` | Legacy/utility |

## Protocol Specification (11 bytes)

All instruments use a fixed 11-byte binary frame:

| Byte | Field | Description |
|------|-------|-------------|
| 0 | `0x10` | Call code (fixed) |
| 1 | `0x08` | Start code (fixed) |
| 2 | DeviceCode | Instrument type (e.g. `0x32` = force gauge) |
| 3 | UnitCode | Measurement unit (e.g. `0x31` = Kgf) |
| 4-8 | Digits[5] | BCD digits; `0x0A` = blank (treated as 0) |
| 9 | DecimalFlag | 0-4: decimal places (positive); 5-9: negative + (flag-5) decimals |
| 10 | Checksum | Sum of bytes[1..9] & 0xFF |

Example: `10 08 32 31 0A 0A 02 04 05 02 6C` → device 0x32, unit 0x31, value **2.45**

Value formula: `sign * (d0*10000 + d1*1000 + d2*100 + d3*10 + d4) / 10^(flag%5)`

Parsers:
- WPF: `LTCore/SerialPortManager.cs` → `DoParse()`
- WPF (refactored): `LTCore/Protocol/DirectProtocolParser.cs`, `LegacyProtocolParser.cs`
- Flutter: `solutionltcontrol/lib/services/communication/parsers/protocol_parser.dart`
- Server: `LTControlServerPy/gateway_ingest/parser.py`

## WPF Solution Layout

Solution file: `LTControlWPF/LTControl.sln`

| Project | Role |
|---------|------|
| `LTControl.WPF` | Views, XAML, dialogs, App entry |
| `LTBLL` | ViewModels (`MainPanelModel`, `Dashboard/*`), services (`AuthService`, `DeviceRegistryService`, `SessionService`) |
| `LTCore` | Serial I/O (`Manage`, `SerialPortManager`), protocol parsers |
| `CollectorSimulator` | Console app simulating data collection instrument |

### Serial Data Pipeline

```
SerialPort → SerialPortManager.ProcessParseRecvData → Manage.FuncDataRecv (throttle)
  → MainPanelModel callback → NewData / AddNewRow / DashboardDataSync
```

- **单包时间** (`Config.Cfg`): when > 0, drops packets per `DeviceId` within interval. Use **0** for testing.
- **ComTest/CollectorSimulator**: opens one end of virtual COM pair; WPF connects the other port.

### Key WPF Views

| View | Purpose |
|------|---------|
| `MainWindow.xaml` | Custom chrome window, title bar, language selector |
| `MainView.xaml` | Left sidebar nav + content area (MainPanel, DataViewPanel, DashboardPanel, UserInfoPanel) |
| `MainPanel.xaml` | Live data display from serial connection |
| `DashboardPanel.xaml` | Two tabs: "Local Direct Connect" (native) + "Server Data" (WebView2) |
| `UserInfoPanel.xaml` | Login, register, device management, server config |
| `LoginWindow.xaml` | Popup login dialog |
| `DataViewPanel.xaml` | Historical data viewer |

### Key LTBLL Services

| Service | Purpose |
|---------|---------|
| `AuthService` | Login/register via `/api/auth/*` |
| `SessionService` | Token persistence, logged-in state |
| `DeviceRegistryService` | Create manual devices, bind relay, list devices via `/api/deviceRegistry/*` |
| `DeviceDataSyncService` | Upload measurement data to `/api/measurement/upload` |
| `DashboardDeviceDbService` | Local SQLite for dashboard device state |
| `LocalDirectDeviceStore` | Local storage for user-created direct-connect devices |

## Server API Reference

Base URL: `http://{server}:6688` (dev) or `https://meterhelper.cn` (prod)

### Auth (`/api/auth`)
- `POST /login` → `{UserCode, UserPwd}` → `{Token, UserCode, UserName}`
- `POST /register` → `{UserCode, UserName, Email, UserPwd}`
- `GET /authToken` → Bearer token validation

### Device Registry (`/api/deviceRegistry`, JWT)
- `GET /myDevices` → list user's bound devices
- `POST /createManualDevice` → `{Name, Description}` → `{BusinessDeviceId, StreamId}`
- `POST /bindRelay` → `{HardwareId, Name}` → bind relay device to account

### Measurement Data (`/api/measurement`, JWT)
- `POST /upload` → `{BusinessDeviceId, Measurements: [{value, show_value, device_code, unit_code, measured_at, raw_packet_hex}]}`
- `GET /stream/<business_device_id>?from=&to=&limit=&offset=` → time-series data
- `GET /export/<business_device_id>?format=csv` → CSV download
- `GET /summary/<business_device_id>` → stats (count, min, max, avg)

### Relay Ingest (`/api/relayIngest`)
- `POST /upload` → `{HardwareId, PayloadHex, Timestamp, Signature}` (HMAC-SHA256)

### Dashboard Pages (server-rendered, for WebView)
- `GET /dashboard/devices?token=xxx` → device list page
- `GET /dashboard/device/<id>?token=xxx` → time-series chart page
- `GET /dashboard/device/<id>/export?token=xxx` → export page
- `GET /dashboard/activate?token=xxx` → activation code page
- `GET /dashboard/payment?token=xxx` → payment page

### Other APIs
- `/api/dataSync/*` → collection/inspection data sync
- `/api/entitlement/*` → activation codes, grant device access
- `/api/billing/*` → create orders, mock payment
- `/api/dashboard/streams` (JWT) → device stream summary
- `/api/dashboard/board` → SSE real-time dashboard

## Device-Account Binding Model

1. **Relay device**: Hardware has IMEI/SN (`hardware_id`). User calls `POST /bindRelay` to associate it with their account. Relay uploads data via `/api/relayIngest/upload` using this `hardware_id`.

2. **Manual device** (direct connect): User creates a virtual device via `POST /createManualDevice` with a custom name. Server generates `business_device_id`. WPF/Flutter connects serial/BLE and uploads data tagged with this `business_device_id`.

3. **Reinstall recovery**: All devices persist on server. After reinstall, user logs in and `GET /myDevices` returns all previously created/bound devices.

4. **Permissions**: Device owner can grant access to others via `/api/entitlement/grantDeviceAccess` with fine-grained permissions (view, measure, delete, download).

## Data Model

One device = one continuous data stream. No "session" concept. Data keyed by `(device_id, measured_at)`. The `MeasurementData` table stores parsed values; `RelayIngressRecord` stores raw relay payloads.

## Conventions

- Dashboard logic in `LTBLL.Dashboard.DashboardPanelModel`; UI in `Views/Dashboard/`.
- Use `RunOnUiThread` / dispatcher checks when updating observables from serial callbacks.
- Do not show dashboard live data from `SyncDeviceFromMain` before explicit user connect.
- Match existing naming (Chinese comments OK in legacy code).
- New modules should not modify existing logic; add new files/classes.

## Build Commands

```powershell
# WPF Desktop
dotnet build LTControlWPF\LTControl.WPF\LTControl.WPF.csproj

# Collector Simulator
dotnet build LTControlWPF\CollectorSimulator\CollectorSimulator.csproj

# Server
cd LTControlServerPy && python run.py

# Relay Simulator
cd RelaySimulator && python relay_simulator.py --port COM4 --server http://localhost:6688
```
