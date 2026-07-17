# 数据看板三端实现设计与后续 AI 执行计划

> **文档状态**：历史归档  
> **评审日期**：2026-07-17  
> **适用范围**：历史范围  
> **整理说明**：旧方案把 WPF 作为主线。  

> 用途：指导后续 AI / 开发者继续实现“数据看板”功能。
>
> 来源：`docs/需求.txt`、用户后续补充需求、当前 `LTControlServerPy` 服务端 `monitor_board`、手机端 `solutionltcontrol`、WPF 端 `LTControlWPF/LTControl.WPF` 代码审查结果。
>
> 当前结论：服务端数据看板基本可用；手机端和 WPF 端已有部分实现，但仍需解决通信隔离、数据可靠性、同步一致性、安全鉴权和 WPF 原生服务端数据页等问题。

---

## 1. 项目范围与边界

### 1.1 项目组成

- **服务端**：`LTControlServerPy`
  - 负责用户、设备绑定、激活、共享、测量数据存储、数据看板、导出、API。
- **手机端**：`solutionltcontrol`
  - Flutter 跨平台；需支持 Android、鸿蒙、iOS、Windows/电脑端 Flutter。
- **WPF 电脑端**：`LTControlWPF/LTControl.WPF`
  - .NET 8 WPF；负责串口直连采集设备、本地展示、本地保存、同步服务端、查看服务端设备数据。
- **数据采集设备**：已存在。
  - WPF 协议解析参考：`LTControlWPF/LTCore/Manage.cs` 及 `LTCore/Protocol`。
  - 手机端协议解析参考：`solutionltcontrol/lib/services/communication/parsers/protocol_parser.dart`。
- **数据中转设备**：计划使用 Air780ep 等 4G DTU。
  - 无用户登录能力，需要先将中转设备硬件 ID 绑定到用户账号，再接收/上传数据。

### 1.2 必须保护的既有功能

后续实现数据看板时，不得破坏：

- 手机端扫描链接、数据采集、数据报告、个人中心。
- WPF 现有串口采集、历史数据查询与导出。
- 服务端已有后台页面、API、登录、注册、激活、共享逻辑。

尤其注意：手机端“数据看板 > 本地连接”不能把本地测试数据误写入普通数据采集/数据报告链路，除非后续明确设计允许。

---

## 2. 用户需求整理

### 2.1 服务端设备查看

用户登录后，可在手机端和 WPF 端进入“数据看板”，查看自己有权限的服务端设备：

- 自己绑定的真实中转设备。
- 自己创建的本地虚拟中转设备。
- 他人共享给自己的设备。
- 已激活或需要激活的设备。
- 设备实时值、历史曲线、历史记录、数据导出。
- 设备共享、共享邀请处理、解绑。

### 2.2 手机端数据看板三个子页签

手机端需新增底部页签“数据看板”，包含三个子页签：

1. **服务端设备本地控件版**
   - 通过 API 请求服务端数据，用 Flutter 控件实现。
   - 需实现服务端 `monitor_board` 主要功能：3 秒刷新设备列表、共享、邀请、激活、解绑、详情、实时数据、历史曲线、历史记录、导出。
2. **服务端设备网页版**
   - 直接加载服务端 `monitor_board` 子页面。
   - 必须只加载子页面/嵌入模式，不能把后台完整左侧菜单加载进手机端。
3. **本地连接**
   - 手机端通过蓝牙直接连接采集设备。
   - 接收设备数据并本地显示，协议兼容已有数据接收。
   - 不影响已有扫描、采集、报告等功能。
   - 用户先创建本地虚拟设备配置，再连接设备。
   - 本地创建的设备/接收任务需要支持上传到服务器。
   - 卸载重装后，已同步到服务端的本地虚拟设备应能恢复并继续追加数据。

### 2.3 WPF 端需求

WPF 端也需要与手机端一致：

- 可创建本地直连设备配置。
- 通过串口连接采集设备。
- 本地实时显示、本地保存、可同步到服务端。
- 可查看服务端已有设备配置和数据。
- 可查看实时数据、历史曲线、历史记录、导出。
- 应支持通过 API 实现原生页面查看服务端数据。
- 可保留 WebView 加载服务端 `monitor_board` 嵌入页，但不能只依赖 WebView。

### 2.4 本地虚拟设备行为设计

当手机端或 WPF 端直接连接采集设备时，没有真实中转设备硬件 ID，因此需要：

1. 用户人为创建设备名称。
2. 客户端生成本地虚拟中转设备 ID。
3. 服务端记录该设备为“本地虚拟设备”，区别于真实硬件中转设备。
4. 后续本地直连数据归属于该虚拟设备。
5. 用户卸载重装后，登录账号可重新同步该虚拟设备并继续追加数据。

服务端字段建议区分：

- `RelayType`: `physical` / `local_virtual`
- `HardwareId`: 真实中转硬件 ID，仅真实硬件使用。
- `LocalRelayId`: 客户端本地虚拟 ID。
- `BusinessDeviceId`: 服务端业务设备 ID。

---

## 3. 当前代码状态

### 3.1 服务端 `LTControlServerPy`

状态：**基本功能已具备，只需校验 bug、补齐客户端友好接口与安全机制。**

关键位置：

- `LTControlServerPy/admin/views.py`
  - `/monitor_board`
  - `/api/admin/monitor_snapshot`
  - `/api/admin/monitor_stream`
  - `/api/admin/device_history/<device_id>`
  - `/api/admin/device_export/<device_id>`
  - `/api/admin/device_live/<device_id>`
  - 绑定、解绑、迁移、共享、共享邀请等后台接口。
- `LTControlServerPy/templates/monitor_board.html`
  - 服务端数据看板页面。
- `LTControlServerPy/api/monitor_board.py`
  - `/api/monitorBoard/snapshot`
  - `/api/monitorBoard/history/<device_id>`
  - `/api/monitorBoard/export/<device_id>`
  - `/api/monitorBoard/activate`
  - `/api/monitorBoard/bindRelay`
  - `/api/monitorBoard/upsertLocalRelay`
  - `/api/monitorBoard/uploadLocalRelayData`
  - `/api/monitorBoard/unbind/<binding_id>`
  - `/api/monitorBoard/share`
  - `/api/monitorBoard/invitations`
- `LTControlServerPy/api/measurement.py`
  - `/api/measurement/upload`
  - `/api/measurement/stream/<business_device_id>`
  - `/api/measurement/export/<business_device_id>`
  - `/api/measurement/summary/<business_device_id>`
- `LTControlServerPy/api/device_registry.py`
  - `/api/deviceRegistry/myDevices`
  - `/api/deviceRegistry/createManualDevice`
  - `/api/deviceRegistry/bindRelay`
  - `/api/deviceRegistry/syncLocalDevice`
  - 共享、邀请、权限相关接口。
- `LTControlServerPy/api/dashboard.py`
  - `/api/dashboard/wpf`
  - WPF WebView bridge。

已完成能力：服务端数据看板页面、设备列表、在线状态、最新值、总包数、绑定、解绑、迁移、共享、邀请、激活、详情、历史曲线、历史记录、CSV 导出、3 秒快照刷新、部分 SSE/revision 通知、WPF WebView 嵌入入口、JWT API 基础。

主要问题：

1. Admin API 与 JWT API 返回结构不统一。
2. `/api/admin/*` 与 `/api/monitorBoard/*` 存在重复业务逻辑。
3. WebView token 放 URL query 有安全风险。
4. `/api/dashboard/board` 疑似旧页面且存在乱码。
5. `/api/dashboard/wpf` 中存在不可达旧 HTML。
6. 单设备 SSE `/api/admin/device_live` 仍是固定 2 秒轮询。
7. 缺少统一客户端配置/能力查询 API。
8. 数据变更后的 `notify_dashboard_users` 覆盖可能不完整。

### 3.2 手机端 `solutionltcontrol`

状态：**数据看板功能雏形已存在，但关键可靠性与隔离问题未解决。**

关键位置：

- `solutionltcontrol/lib/presentation/home_page.dart`
  - 已新增 `_TabKey.monitor` 和底部“数据看板”入口。
- `solutionltcontrol/lib/presentation/monitor_board/monitor_board_page.dart`
  - 数据看板主页面，包含三个子页签。
- `solutionltcontrol/lib/presentation/monitor_board/widgets/server_native_tab.dart`
  - 服务端设备本地控件版。
- `solutionltcontrol/lib/presentation/monitor_board/widgets/server_web_tab.dart`
  - 服务端设备网页版。
- `solutionltcontrol/lib/presentation/monitor_board/widgets/local_connection_tab.dart`
  - 本地连接。
- `solutionltcontrol/lib/services/api/monitor_board_api.dart`
  - 数据看板 API 封装。

已完成能力：底部数据看板页签、三个子页签、服务端控件版基础功能、WebView 入口、本地连接配置/蓝牙连接/实时接收/简易历史曲线/定时上传雏形。

主要问题：

1. WebView 当前加载 `/api/dashboard/wpf?token=...`，未明确加载 `monitor_board` 子页面。
2. token 放 URL query，有泄露风险。
3. 本地连接复用全局 `MultiCommManager`，会污染已有采集链路。
4. 全局 `DataPipeline` 同样监听该通信流，数据看板数据可能进入普通采集/报告。
5. 本地连接使用 `getManagerNotDisconnect().first`，可能绑定错设备。
6. 本地历史和待上传数据没有持久化。
7. 上传绕开既有 `SyncService`。
8. 暂停/恢复只改 UI 状态，没有控制底层蓝牙接收。
9. 蓝牙 notify/write 特征选择不可靠。
10. 多处 `as int` / `as Map` 强转，容易运行时崩溃。
11. 大量中文硬编码，未国际化。
12. 全局信任所有 HTTPS 证书，安全风险高。

### 3.3 WPF 端 `LTControlWPF`

状态：**已有较完整本地直连看板与 WebView 服务端看板，但需统一策略、增强同步可靠性、补齐原生服务端数据页。**

关键位置：

- `LTControlWPF/LTControl.WPF/Views/DashboardPanel.xaml`
  - WPF 数据看板主页面。
- `LTControlWPF/LTControl.WPF/Views/Dashboard/DashboardLocalPage.xaml`
  - 本地直连页。
- `LTControlWPF/LTBLL/Dashboard/DashboardPanelModel.cs`
  - 看板业务模型。
- `LTControlWPF/LTBLL/Services/DeviceRegistryService.cs`
  - 设备注册、绑定、共享 API。
- `LTControlWPF/LTBLL/Services/DeviceDataSyncService.cs`
  - 测量数据上传。
- `LTControlWPF/LTBLL/Services/ServerDashboardService.cs`
  - 服务端 SSE。
- `LTControlWPF/LTBLL/Services/DashboardWebViewPolicy.cs`
  - WebView 导航策略。
- `LTControlWPF/LTCore/Manage.cs`
  - 串口管理和协议解析入口。

已完成能力：登录/注册/忘记密码、token 保存、服务器地址设置、串口直连、协议解析、本地数据保存、历史查询/导出、数据看板、本地直连设备配置、本地看板 SQLite、服务器同步、设备注册/同步服务端、测量数据上传、WebView2 嵌入服务端数据看板、服务端 SSE 服务类雏形。

主要问题：

1. WPF 有 WebView 服务端看板，也有原生 SSE 服务，策略重复。
2. 上传队列是内存队列，断网、退出、崩溃会丢失。
3. 失败上传未可靠重试。
4. 服务器配置查看/诊断能力弱。
5. `DashboardUrl` 默认指向旧 `/api/dashboard/board`，实际 WebView 不使用它。
6. 串口协议解析存在新旧多套代码，需统一。
7. WPF 原生“通过 API 查看服务端数据”的页面尚不完整。

---

## 4. 后续任务清单

后续 AI 完成任务后，应在本节更新状态、补充改动文件和验证结果。

状态标记：`[已完成]`、`[部分完成]`、`[未完成]`、`[需验证]`。

### 4.1 P0 必须优先处理的架构与安全任务

#### P0-1 确认并修正 WebView 数据看板子页面

状态：`[部分完成]`

目标：手机端和 WPF WebView 必须加载服务端 `monitor_board` 嵌入页面，不加载后台完整左侧菜单。

建议：

- 服务端提供明确入口：
  - `/monitor_board?embed=1&platform=mobile`
  - `/monitor_board?embed=1&platform=wpf`
- 或新增：`/api/dashboard/monitor-board?ticket=...`
- 手机端 `server_web_tab.dart` 不应硬编码 `/api/dashboard/wpf?token=...`。
- WPF `DashboardWebViewPolicy` 统一使用嵌入看板入口。

验收：手机端/WPF WebView 只出现数据看板内容；没有后台左侧菜单；未登录可提示登录；token/ticket 过期可重新登录。

#### P0-2 WebView 与导出鉴权安全改造

状态：`[未完成]`

问题：当前 token 放 URL query，导出链接可能带长期 token，有日志、历史记录、分享链接泄露风险。

建议：

1. 服务端新增短期票据：`POST /api/auth/webview-ticket`。
2. WebView 加载：`/monitor_board?embed=1&ticket=xxx`。
3. 导出使用短期下载 ticket。
4. 服务端日志脱敏：`token`、`ticket`、`Authorization`。

验收：WebView/导出 URL 不包含长期 JWT；ticket 短期有效，过期后不可用。

#### P0-3 手机端本地连接与原采集链路隔离

状态：`[部分完成]`

这是手机端最高风险问题。

已完成改动（2026-06-13）：

- 新增 `CommManagerUsage.normalCollection` / `monitorBoardLocal`，默认普通采集。
- `GenericCommManager`、`ScanBaseWidget`、`ScanBluetoothWidget` 支持指定连接用途。
- `DataPipeline` 只处理 `normalCollection`，数据看板本地连接数据由本地页签自行处理。
- `LocalConnectionTab` 只接收和展示 `monitorBoardLocal` manager，防止普通扫描连接被误绑定。

验证结果：

- 已执行 `flutter analyze ...`，但当前本机 Flutter SDK Dart 版本为 `2.19.6`，项目要求 `>=3.6.2 <4.0.0`，`pub get` 阶段失败，需升级/切换 Flutter SDK 后复验。

现状：数据看板本地连接复用全局 `MultiCommManager`，全局 `DataPipeline` 也监听同一数据流，可能影响扫描、采集、报告。

建议：

1. 给通信 manager 增加用途字段：`normalCollection`、`monitorBoardLocal`。
2. `DataPipeline` 只处理 `normalCollection`。
3. `LocalConnectionTab` 只处理 `monitorBoardLocal`。
4. 或新增独立 `MonitorBoardLocalCommManager`。
5. `ScanBluetoothWidget` 支持指定连接用途。

涉及文件：

- `solutionltcontrol/lib/services/communication/multi_comm_manager.dart`
- `solutionltcontrol/lib/services/data/data_pipeline.dart`
- `solutionltcontrol/lib/presentation/monitor_board/widgets/local_connection_tab.dart`
- `solutionltcontrol/lib/presentation/scan/widgets/scan_bluetooth_widget.dart`

验收：数据看板连接设备后普通采集页不显示该数据；普通扫描连接设备后数据看板不会误绑定；数据报告不会混入数据看板本地数据；断开/暂停数据看板连接不影响普通采集。

### 4.2 P1 数据可靠性与同步任务

#### P1-1 修复手机端本地连接绑定错 manager

状态：`[已完成]`

已完成改动（2026-06-13）：

- `ScanBluetoothWidget` 新增 `onConnected(manager)` 回调。
- 数据看板连接页通过 `Navigator.pop(context, manager)` 返回刚连接的 manager。
- `_openConnectPage` 不再使用 `getManagerNotDisconnect().first`；同时保留连接前后新增 manager 的兜底判断，只接受 `monitorBoardLocal` manager。

验证结果：

- 已执行 `flutter analyze ...`，但当前本机 Flutter SDK Dart 版本为 `2.19.6`，项目要求 `>=3.6.2 <4.0.0`，`pub get` 阶段失败，需升级/切换 Flutter SDK 后复验。

现状：`local_connection_tab.dart` 使用 `getManagerNotDisconnect().first`，多设备场景可能绑定错。

建议：打开蓝牙连接页前记录已有 manager IDs，返回后只选择新增 manager；更好方案是 `ScanBluetoothWidget` 增加 `onConnected(manager)` 或 `Navigator.pop(context, manager)` 返回刚连接设备。

验收：多个蓝牙设备连接时，每个本地配置绑定正确设备；已有扫描页连接不会被数据看板误绑定。

#### P1-2 手机端本地监听数据持久化

状态：`[已完成]`

已完成改动（2026-06-13）：

- 在手机端本地 SQLite 数据库新增 `MonitorBoardLocalRelayConfig` 和 `MonitorBoardLocalRelayPacket` 表，数据库版本升级到 v3。
- 新增 `MonitorBoardLocalRelayDaoMixin`，封装本地监听配置、历史包、待上传包查询、同步成功/失败状态更新。
- `LocalConnectionTab` 从 SQLite 加载本地连接配置、历史数据和待上传队列；兼容迁移旧 `SharedPreferences` 配置。
- 本地连接收到数据后立即持久化配置摘要和数据包，App 重启后可恢复历史曲线、历史记录和待上传包。
- 上传成功后将本地包标记为 `synced`；上传失败保留 `pending`，记录 `retryCount` 和 `lastError`，下次定时同步继续重试。

改动文件：

- `solutionltcontrol/lib/services/database/daos/database_table_helper.dart`
- `solutionltcontrol/lib/services/database/daos/monitor_board_local_relay_dao.dart`
- `solutionltcontrol/lib/services/database/app_database.dart`
- `solutionltcontrol/lib/presentation/monitor_board/widgets/local_connection_tab.dart`

验证结果：

- 已执行 `dart format`，格式化通过。
- 已执行 `flutter analyze ...`，但当前本机 Flutter SDK Dart 版本为 `2.19.6`，项目要求 `>=3.6.2 <4.0.0`，`pub get` 阶段失败，需升级/切换 Flutter SDK 后复验。

现状：配置保存在 SharedPreferences，历史数据与待上传数据只在内存，App 重启会丢。

建议新增 SQLite 表：

- `MonitorBoardLocalRelayConfig`
  - `id`、`name`、`serverDeviceId`、`syncToServer`、`createdAt`、`connectionName`、`relayType`
- `MonitorBoardLocalRelayPacket`
  - `id`、`configId`、`rawPayloadHex`、`parsedValue`、`showValue`、`deviceCode`、`unitCode`、`measuredAt`、`syncStatus`、`retryCount`、`lastError`

验收：App 重启后本地配置和历史仍存在；断网期间采集的数据恢复后能继续上传；上传成功后本地标记 synced。

#### P1-3 手机端数据看板上传纳入统一同步体系

状态：`[未完成]`

现状：数据看板本地上传独立写在 `local_connection_tab.dart`，未纳入 `SyncService`，无统一失败日志。

建议：新增数据看板同步类型，复用或扩展 `SyncService`，支持自动同步、手动同步、失败重试、同步日志、上传状态展示。上传接口优先使用：

- 已解析数据：`POST /api/measurement/upload`
- 原始包转发：`POST /api/monitorBoard/uploadLocalRelayData`

验收：数据看板上传失败可见；失败数据不丢；可手动重试；同步状态与原数据采集/巡检一致。

#### P1-4 WPF 上传队列持久化

状态：`[未完成]`

现状：`DeviceDataSyncService` 使用内存队列，程序退出、崩溃、断网会丢待上传数据。

建议：在 WPF 本地 `dashboard.db` 增加同步状态字段或新表，记录 packet id、serverDeviceId、payload/value、syncStatus、retryCount、lastError；上传成功标记 synced；失败保留并指数退避；服务端支持 `ClientMeasurementId` 幂等去重。

验收：WPF 断网采集后联网自动补传；WPF 重启后未上传数据仍在；重复上传不会产生重复记录。

### 4.3 P2 服务端 API 与数据模型任务

#### P2-1 统一客户端 API 返回结构

状态：`[未完成]`

现状：Admin API 使用 `flag/data/msg`；JWT API 使用 `Success/Data/Message`。

建议新客户端 API 统一为：

```json
{
  "Success": true,
  "Code": "OK",
  "Message": "",
  "Data": {}
}
```

注意：老 `/api/admin/*` 保持兼容；手机端/WPF 原生只调用 JWT API。

验收：手机端不需要为同类业务写多套解析；WPF 不再混用 Admin API；文档明确各接口字段。

#### P2-2 抽服务端公共业务层

状态：`[未完成]`

现状：`/api/admin/*` 与 `/api/monitorBoard/*` 业务重复，后续容易逻辑分叉。

建议新增：`MonitorBoardService`、`DeviceAccessService`、`MeasurementService`、`DeviceShareService`。Controller 只负责认证、参数解析、调用 service、格式转换。

验收：Admin 页面和 JWT API 查询同一业务层；权限判断一致；共享、解绑、激活逻辑一致。

#### P2-3 新增客户端配置/能力接口

状态：`[未完成]`

建议新增：

- `GET /api/client/health`
- `GET /api/client/config`
- `GET /api/client/capabilities`

返回：服务端版本、当前用户信息、上传频率限制、会员/激活策略、可用设备数量、是否支持 WebView ticket、是否支持 SSE、是否支持 monitorBoard API、WebView 嵌入入口。

验收：手机端/WPF 可在设置页显示服务端状态；版本不兼容时能提示用户；后续功能开关不需要硬编码。

### 4.4 P3 手机端 UI/产品完善任务

#### P3-1 服务端本地控件版 DTO 化与容错

状态：`[部分完成]`

现状：UI 中大量 `as int` / `as Map` 强转，服务端字段稍变会崩溃。

建议：新增 DTO：`MonitorSnapshot`、`MonitorDevice`、`MonitorHistoryItem`、`ShareInvitation`、`ActivationResult`；新增 `safeInt`、`safeString`、`safeBool`、`safeDateTime`；UI 不直接解析原始 Map。

验收：服务端返回字段缺失不会崩溃；ID 是字符串或数字都兼容；非 JSON 错误响应能正常提示。

#### P3-2 完善服务端本地控件版功能体验

状态：`[部分完成]`

待补：历史分页、日期筛选、曲线坐标轴、单位显示、缩放/横屏、导出下载到本地文件、共享输入校验、激活码输入校验、解绑强确认、按权限隐藏按钮、空态/错误态/加载态优化。

验收：功能体验接近服务端 `monitor_board`；普通用户/共享用户只能看到允许操作；历史数据多时不卡顿。

#### P3-3 手机端暂停/恢复接收语义修复

状态：`[未完成]`

现状：暂停只改 `localReceiving=false`，底层蓝牙仍接收。

可选语义：

1. 真正暂停接收：暂停调用 `manager.pauseReceivingData()`，恢复调用 `manager.resumeReceivingData()`。
2. 只停止记录：底层继续收，UI 文案改成“停止记录”，数据不写入该配置历史。

验收：UI 文案与实际行为一致；暂停后不会继续写入本地历史；如果选择真正暂停，底层通信状态也暂停。

#### P3-4 蓝牙特征选择可靠化

状态：`[未完成]`

现状：第一个 notify 特征就订阅，第一个 write 特征就写入。

建议：支持配置 service UUID、notify characteristic UUID、write characteristic UUID；连接后校验设备协议；扫描过滤目标设备。

验收：多服务 BLE 设备不会接错通道；Android/iOS/鸿蒙行为一致；连接失败有明确原因。

#### P3-5 国际化

状态：`[未完成]`

现状：数据看板大量中文硬编码。

涉及：`home_page.dart`、`monitor_board_page.dart`、`server_native_tab.dart`、`server_web_tab.dart`、`local_connection_tab.dart`。

建议：加入 `assets/languages/zh_CN.json`、`assets/languages/en_US.json`，使用项目已有语言 provider。

验收：中文环境显示中文；英文环境显示英文；无新增硬编码中文 UI。

### 4.5 P4 WPF 原生能力完善任务

#### P4-1 明确 WPF 看板策略

状态：`[部分完成]`

当前双轨：WebView2 加载服务端数据看板；`ServerDashboardService` 原生 SSE 服务存在。

建议：WebView 用于快速复用服务端完整功能；原生 API 页面用于 WPF 风格查看服务端数据；两者入口清晰，不要逻辑混乱。

验收：用户知道当前在哪个模式；WebView 与原生页入口清晰；不再存在不可达/废弃入口误导。

#### P4-2 WPF 原生服务端设备页

状态：`[部分完成]`

目标：WPF 像手机端“服务端设备本地控件版”一样，通过 API 查看服务端数据。

应实现：设备列表、实时刷新或 SSE、设备详情、历史记录、历史曲线、导出、激活、共享、共享邀请、解绑。

可复用：

- `/api/monitorBoard/snapshot`
- `/api/monitorBoard/history/<device_id>`
- `/api/monitorBoard/export/<device_id>`
- `/api/deviceRegistry/*`
- `/api/measurement/*`

验收：不依赖 WebView 也能查看服务端设备和数据；权限与手机端一致；历史曲线可用。

#### P4-3 WPF 服务器配置与诊断页

状态：`[未完成]`

现状：服务器设置入口弱，只配置 `ServerUrl`，缺少诊断。

建议新增：当前服务器地址、当前登录用户、token 状态、API 健康检查、WebView 入口、最近同步结果、最近上传错误、配置文件路径、测试连接按钮。

验收：用户能明确知道连接的是哪个服务器；服务器不可用时有清晰提示；token 失效能引导重新登录。

#### P4-4 统一 WPF 协议解析

状态：`[部分完成]`

现状：`SerialPortManager` 内有手写解析，`LTCore/Protocol` 下也有解析器，存在多套未完全使用的解析逻辑。

建议：抽统一解析器；主采集与看板本地直连都使用同一解析入口；支持严格配置模式和宽松直连模式；保证与手机端协议解析一致。

验收：同一设备数据在 WPF 与手机端解析结果一致；新设备协议只需改一处；看板和普通采集不会解析分叉。

---

## 5. 推荐执行顺序

### 第一阶段：架构、安全、数据隔离

1. `P0-3` 手机端通信隔离。
2. `P1-1` 修复本地连接绑定错设备。
3. `P1-2` 手机端本地数据持久化。
4. `P0-1` WebView 正确加载 `monitor_board` 嵌入页。
5. `P0-2` WebView/ticket 安全改造。

### 第二阶段：同步可靠性

1. `P1-3` 手机端同步纳入统一同步体系。
2. `P1-4` WPF 上传队列持久化。
3. 服务端支持幂等 `ClientMeasurementId`。
4. 服务端统一设备数据变更通知。

### 第三阶段：服务端 API 与结构

1. `P2-1` 统一客户端 API 返回结构。
2. `P2-2` 抽服务端公共业务层。
3. `P2-3` 客户端配置/能力接口。

### 第四阶段：产品体验

1. 手机端 DTO 与容错。
2. 手机端历史分页、曲线、导出。
3. WPF 原生服务端设备页。
4. WPF 配置诊断页。
5. 国际化。
6. 蓝牙特征配置。

---

## 6. 端到端测试清单

### 6.1 服务端

- 启动 `LTControlServerPy`。
- 登录后台。
- 打开 `/monitor_board`。
- 打开 `/monitor_board?embed=1`，确认无左侧菜单。
- 调用 `/api/monitorBoard/snapshot`。
- 上传测量数据 `/api/measurement/upload`。
- 查看设备列表刷新、历史记录、历史曲线、导出 CSV。
- 测试激活、共享、邀请、解绑。
- token 过期后接口返回正确错误。

### 6.2 手机端

- 未登录进入数据看板，本地连接可用，服务端页签提示登录。
- 登录后服务端控件版加载设备，设备列表约 3 秒刷新。
- 设备详情、历史记录、曲线、导出正常。
- WebView 加载嵌入页面且无后台菜单。
- 创建本地连接配置，蓝牙连接采集设备，实时数据显示。
- 暂停/恢复行为正确。
- App 重启后本地配置和历史仍存在。
- 断网采集后不丢数据，联网后自动补传。
- 普通扫描页、数据采集页、数据报告不受数据看板本地连接污染。
- Android、iOS、鸿蒙分别验证蓝牙权限和连接。
- Windows Flutter 如果不支持蓝牙，应隐藏入口或明确提示。

### 6.3 WPF

- 登录、配置服务器、测试连接。
- 创建本地直连设备，连接串口，实时数据显示。
- 开始/停止记录，开启服务器同步。
- 断网采集、重启 WPF、联网后补传。
- 打开 WebView 服务端看板，确认无后台菜单。
- 打开原生服务端设备页，查看设备列表、历史曲线、导出。
- 共享、邀请、解绑权限正确。
- token 过期处理正确。

---

## 7. 后续 AI 执行要求

1. 不要破坏已有扫描、采集、报告、个人中心、WPF 串口采集、服务端后台功能。
2. 每个任务完成后更新本文件任务状态。
3. 实现前先确认影响范围。
4. 涉及通信链路必须做回归测试。
5. 涉及服务端接口必须同步更新手机端/WPF 调用方。
6. 涉及上传必须考虑断网、重启、重复上传。
7. WebView 不允许长期 token 出现在 URL。
8. 本地连接必须防止污染普通数据采集链路。
9. 任务完成后在本文件补充：改动文件、验证命令/手工测试结果、遗留问题。

---

## 8. 总体结论

当前不是从零开始：

- 服务端 `monitor_board` 已基本具备完整功能。
- 手机端数据看板已有雏形。
- WPF 本地直连看板和服务端 WebView 已有较多实现。

但距离最终需求仍有关键缺口：

1. 手机端本地连接与已有采集链路未隔离。
2. 本地数据未可靠持久化。
3. 上传同步体系不统一。
4. WebView 路由和鉴权方式需要修正。
5. WPF 需要补齐原生 API 方式查看服务端数据。
6. 服务端客户端 API 需要统一和文档化。

后续建议先按 P0/P1 任务解决架构、安全、数据可靠性，再继续完善 UI 和体验。
