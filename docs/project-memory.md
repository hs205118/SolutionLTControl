# SolutionLTControl Project Memory

## Scope
- Active projects:
  - `solutionltcontrol` (mobile, Android/HarmonyOS/iOS)
  - `LTControlServerPy` (server, Flask + MySQL)
- Ignored for implementation:
  - `LTControlWPF` (recorded 2026-07-06: user has deleted the desktop code; do not process or plan WPF logic in future work unless explicitly reintroduced)
  - `LTControlServer` (legacy)
  - `SolutionLTControlHelp` (auxiliary tool)

## User Terminology Mapping
- 记录时间：2026-06-28  记录原因：用户明确要求后续对话中统一识别三端简称，避免“手机端/服务端/电脑端”指代不清。
- 手机端 = `solutionltcontrol` Flutter app。
- 服务端 = `LTControlServerPy` Flask/Python server。
- 电脑端 = `LTControlWPF` desktop app, mainly `LTControlWPF/LTControl.WPF`, `LTControlWPF/LTBLL`, and `LTControlWPF/LTCore`.
- “本地采集、精简采集、巡检采集、远程采集、数据报告、个人中心”默认指手机端底部页签及其对应代码，除非用户明确说明是服务端后台或电脑端页面。

## Required Comment Rule
- 记录时间：2026-06-28  记录原因：用户再次强调，后续任何修改都需要在代码中增加详细注释，注释必须包含时间和详细原因。
- 后续改动代码时，在改动点附近添加适合当前语言的注释，格式优先使用：`修改时间：YYYY-MM-DD  修改原因：...`。
- 需要说明的不只是“改了什么”，还要说明“为什么改、避免什么问题、关联哪个业务入口或用户要求”。
- 注释示例：
  - Dart/C#/JavaScript: `// 修改时间：2026-06-28  修改原因：...`
  - Python/Shell: `# 修改时间：2026-06-28  修改原因：...`
  - XAML/HTML/XML: `<!-- 修改时间：2026-06-28  修改原因：... -->`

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

## Mobile Tab Code Map
- 记录时间：2026-06-28  记录原因：用户要求梳理手机端页签与代码对应关系，方便后续直接定位。
- 手机端主入口：`solutionltcontrol/lib/main.dart`, `solutionltcontrol/lib/app.dart`, `solutionltcontrol/lib/app_initializer.dart`。
- 手机端底部导航组装：`solutionltcontrol/lib/presentation/home_page.dart`。
- 本地采集：
  - 页签来源：`HomePage` 中 `appConfig.getShowLocalMonitorFeatures()` 分支。
  - 页面代码：`solutionltcontrol/lib/presentation/monitor_board/widgets/local_connection_tab.dart`。
  - 关联报告：`solutionltcontrol/lib/presentation/report/widgets/monitor_board_report_widget.dart` 的 `localAll/localReports`。
  - 关联本地库：`solutionltcontrol/lib/services/database/daos/monitor_board_local_relay_dao.dart`。
  - 关联接口：`solutionltcontrol/lib/services/api/monitor_board_api.dart`, 服务端 `/api/monitorBoard/upsertLocalRelay`, `/api/monitorBoard/uploadLocalRelayData`。
- 远程采集：
  - 页签来源：`HomePage` 中 `appConfig.getShowServerMonitorFeatures()` 分支，内部 `_RemoteCollectionPage`。
  - 页面代码：`solutionltcontrol/lib/presentation/monitor_board/widgets/server_native_tab.dart`，旧 Web 页签为 `server_web_tab.dart`。
  - 关联接口：`solutionltcontrol/lib/services/api/monitor_board_api.dart`, 服务端 `LTControlServerPy/api/monitor_board.py`。
  - 登录/同步开关：`UserProvider.isLoggedIn`, `UserConfigProvider.getSyncData()`。
- 精简采集：
  - 页签来源：`HomePage` 中 `appConfig.getUseLiteMode()` 分支。
  - 页面代码：`solutionltcontrol/lib/presentation/collection/lite_collection_page.dart`。
  - 数据展示：`raw_data_monitor_screen.dart`, `raw_data_monitor_view_model.dart`, `widgets/raw_device_card_widget.dart`。
  - 连接入口：`ScanBluetoothWidget` with `CommManagerUsage.liteCollection`。
  - 本地数据：`RawDataCollectionRecord/Packet` entities and `raw_data_collection_dao.dart`。
- 巡检采集：
  - 页签来源：`HomePage` 中 `appConfig.getShowDataInspectionFeatures()` 分支。
  - 页面代码：`solutionltcontrol/lib/presentation/inspection/inspection_page.dart`, `inspection_view_model.dart`。
  - 子组件：`inspection/widgets/*`。
  - 本地数据：`DataInspectionRecord/Point/Packet` entities and `data_inspection_dao.dart`。
  - 报告展示：`solutionltcontrol/lib/presentation/report/widgets/data_inspection_widget.dart`, `data_inspection_detail_page.dart`。
- 数据报告：
  - 页签来源：`HomePage` 中 `appConfig.getShowReportFeatures()` 分支。
  - 页面代码：`solutionltcontrol/lib/presentation/report/report_page.dart`。
  - 报告子页：本地/远程采集报告 `monitor_board_report_widget.dart`，精简采集报告 `raw_data_report_widget.dart`，巡检报告 `data_inspection_widget.dart`。
  - 导出：`solutionltcontrol/lib/services/export/word_export_service.dart`, `word_style_manager.dart`。
- 个人中心：
  - 页签来源：`HomePage` 固定加入 `ProfilePage`。
  - 页面代码：`solutionltcontrol/lib/presentation/profile/profile_page.dart`。
  - 主要子页：`feature_enable_settings_page.dart`, `widgets/account_security_page.dart`, `setting_config_page.dart`, `upgrade_language_page.dart`, `upgrade_config_page.dart`, `url_setting_dialog.dart`。
  - 登录注册：`solutionltcontrol/lib/presentation/common/login_page.dart`, `register_page.dart`, `forgot_password_page.dart`。

## Important Project Structure
- 记录时间：2026-06-28  记录原因：补充仓库级结构索引，减少后续定位成本。
- `solutionltcontrol/lib/config`: 语言包、主题、用户配置、运行区段、服务器 URL 等 Provider。
- `solutionltcontrol/lib/data`: entity/model/repository and communication datasource definitions。
- `solutionltcontrol/lib/services/communication`: `MultiCommManager`, `GenericCommManager`, communication factory and protocol parser。
- `solutionltcontrol/lib/services/data`: 数据处理流水线、内存/数据库存储、`SimpleDataProcessor`。
- `solutionltcontrol/lib/services/database`: SQLite database, DAO mixins, table helper。
- `solutionltcontrol/lib/services/api`: 手机端 HTTP API clients, including auth/data sync/monitor board/device registry。
- `LTControlServerPy/api`: 服务端 REST API blueprints; registered in `LTControlServerPy/api/__init__.py`。
- `LTControlServerPy/models`: SQLAlchemy models for users, data, devices, membership, measurement, logs。
- `LTControlServerPy/dashboard`, `device_registry`, `gateway_ingest`, `membership`, `billing`: 服务端业务服务模块。
- `LTControlServerPy/templates`, `static`: 服务端后台和看板页面资源。
- `LTControlServerPy/tests`: 服务端 pytest regression tests。
- `LTControlWPF/LTCore`: 电脑端串口连接、协议解析、数据分发 core layer。
- `LTControlWPF/LTBLL`: 电脑端业务模型、SQLite 保存、认证、设备绑定、看板服务。
- `LTControlWPF/LTControl.WPF/Views`: 电脑端 Avalonia/WPF UI views, including main, login, dashboard, data view, settings。
- `LTControlWPF/LTControl.WPF/Views/Dashboard`: 电脑端本地连接、服务端连接、设备详情、看板控件。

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
