# 数据看板测量会话与报告设计实现文档

## 背景

现有数据看板的数据链路是“设备数据包持续入库”：

- 本地连接：端侧收到包后写本地历史，并按 3 秒周期通过 `/api/monitorBoard/uploadLocalRelayData` 同步到服务器。
- 远程中转：HTTP/TCP 中转收到包后，服务端直接写 `relay_ingress_records` 和 `measurement_data`。
- 设备详情：按设备读取历史数据，历史不是按一次测量分组。

新需求要求“点击开始到结束”为一次测量。结束后用户保存才生成报告；放弃则丢弃这次测量数据。远程中转设备还必须先由手机端/电脑端/网页端启动测量，服务器才接收该设备数据。

## 目标

1. 每次测量有独立生命周期：`running`、`paused`、`ended`、`saved`、`discarded`。
2. 保存后生成一份报告，报告包含名称、时间范围、统计值、记录数、历史表格、历史曲线。
3. 本地连接设备只在本地连接页签开始测量；保存时如开启同步，再提交服务器保存。
4. 远程中转设备由服务器保存会话状态；未处于运行中时，中转数据直接丢弃，不写历史。
5. 手机端、电脑端、网页端共用同一套服务端会话 API。
6. 已保存报告可按设备查看列表和详情。

## 数据模型

新增表：`monitor_measurement_sessions`

字段：

- `id` / `uid`：主键与业务唯一标识。
- `device_id`：关联 `devices.id`。
- `user_id`：创建测量的用户。
- `source_type`：`local` 或 `relay`。
- `report_name`：保存报告时输入的名称。
- `status`：`running`、`paused`、`ended`、`saved`、`discarded`。
- `started_at`、`paused_at`、`ended_at`、`saved_at`。
- `packet_count`、`min_value`、`max_value`、`avg_value`：保存或写入时维护的统计快照。

扩展现有数据表：

- `relay_ingress_records.session_id`
- `measurement_data.session_id`

设计约束：

- 每个设备同一时间只能有一个 `running` 或 `paused` 会话。
- 服务端远程中转只写入当前 `running` 会话；`paused`、`ended`、无会话均丢弃。
- 报告详情只读取 `saved` 会话下的数据。
- 旧数据中 `session_id` 为空，保留兼容，但新链路不再向旧的无会话历史追加数据。

## 服务端 API

新增 `/api/monitorBoard/measurement/*`：

- `POST /measurement/start`
  - 入参：`DeviceId` 或 `BusinessDeviceId`，可选 `SourceType`
  - 行为：创建或恢复一个测量会话，状态为 `running`。
  - 限制：本地同步到服务器的 `source_type=local` 设备不允许在服务器页签启动远程测量。

- `POST /measurement/pause`
  - 入参：`SessionId`
  - 行为：会话从 `running` 切到 `paused`。

- `POST /measurement/resume`
  - 入参：`SessionId`
  - 行为：会话从 `paused` 切回 `running`。

- `POST /measurement/finish`
  - 入参：`SessionId`
  - 行为：结束接收，会话从 `running/paused` 切到 `ended`。

- `POST /measurement/save`
  - 入参：`SessionId`、`ReportName`
  - 行为：校验名称，统计本会话数据，状态改为 `saved`。

- `POST /measurement/discard`
  - 入参：`SessionId`
  - 行为：软删除本会话下 `relay_ingress_records` 和 `measurement_data`，会话状态改为 `discarded`。

- `GET /measurement/active/<device_id>`
  - 返回当前设备的 `running/paused/ended` 会话，用于多端刷新状态。

- `GET /reports/<device_id>`
  - 返回该设备所有已保存报告列表。

- `GET /report/<session_id>`
  - 返回报告详情、统计值、历史表格和曲线点。

扩展现有接口：

- `POST /uploadLocalRelayData`
  - 新增可选 `ReportName`。
  - 本地连接保存报告后一次性上传本次测量的数据；服务端创建 `saved` 会话并把包关联到该报告。
  - 若未传 `ReportName`，按新逻辑不入库，返回 `Accepted=0`，避免旧的周期同步继续污染历史。

- `GET /history/<device_id>`
  - 新增可选 `SessionId`。
  - 有 `SessionId` 时返回该报告数据；无 `SessionId` 时返回该设备已保存报告的数据。

## 中转数据写入逻辑

HTTP 中转和 TCP 中转共用判定规则：

1. 校验协议、绑定、激活、限流。
2. 查询设备当前 `running` 会话。
3. 如果不存在运行中会话：返回成功丢弃或 TCP 静默丢弃，不写数据库。
4. 如果存在：写入 `RelayIngressRecord(session_id=...)` 和 `MeasurementData(session_id=...)`。
5. 更新 `DeviceStreamMeta` 与会话统计快照。
6. 通知看板刷新。

暂停状态下数据不写入。结束后用户保存，已缓存数据保留；用户放弃则删除。

## Flutter 端设计

### 本地连接页签

端侧新增本地会话状态：

- `idle`：未测量。
- `running`：接收并追加到当前会话。
- `paused`：暂停接收，不追加新数据。
- `ended`：结束接收，等待保存或放弃。

操作：

- 开始：如未设置设备名先弹设备名；创建本地会话 ID，清空当前会话数据，启动接收。
- 暂停：暂停设备接收，状态为 `paused`。
- 继续：恢复接收，状态为 `running`。
- 结束：暂停接收，弹出报告名保存框。
- 保存：报告名非空时将本次数据保存为本地报告；如启用同步且已登录，调用 `uploadLocalRelayData(ReportName, Packets)` 上传。
- 放弃保存：二次确认；确认后删除本次会话数据。

设备详情页：

- 点击设备后首先展示该设备所有已保存的测量报告列表。
- 报告列表项展示报告名称、保存时间、记录数、最大值、最小值、平均值。
- 点击报告进入报告详情，详情展示统计、历史表格、历史曲线，并支持导出。
- 如果设备存在 `running/paused/ended` 会话，设备详情页展示“当前测量详情”入口；点击后展示当前会话的实时统计、历史表格和历史曲线。

### 服务器页签

设备卡片新增测量按钮：

- 无会话：启动测量。
- `running`：暂停、结束。
- `paused`：继续、结束。
- `ended`：保存或放弃。

结束后保存弹报告名；放弃保存二次确认。点击设备默认进入报告列表，报告列表从 `/reports/<device_id>` 加载，报告详情从 `/report/<session_id>` 加载。测量过程中的详情从 `/measurement/detail/<session_id>` 加载。

### 网页端

网页端使用同一套 API：

- 设备列表展示当前测量状态，并提供启动、暂停、继续、结束、保存/放弃、激活记录等按钮。
- 点击设备后进入报告列表，不直接展示设备级聚合历史。
- 点击某个报告后展示该报告详情，包括最大值、最小值、平均值、记录数、历史表格、历史曲线。
- 测量过程中提供“当前测量详情”入口，展示未保存会话的实时统计和曲线。
- 已保存报告支持 CSV 下载。

## WPF 端设计

WPF 当前已有本地 `StartRecording/StopRecording` 和服务端监听 API 客户端。改造原则：

- 本地录制从“停止即结束”调整为“暂停/继续/结束保存”。
- `DeviceDataSyncService` 不再在录制中逐包上传，改为保存报告后批量上传。
- `MonitorBoardApiService` 增加会话与报告接口，供服务器连接页和本地保存同步调用。
- 设备详情页应与手机端保持一致：设备 -> 报告列表 -> 报告详情；当前测量单独入口；报告详情支持导出。

## 兼容与迁移

- `db.create_all()` 会创建新表；`_migrate_schema()` 给旧表补 `session_id`。
- 新数据全部带 `session_id`。
- 旧 `session_id` 为空的数据保留，不在新测量报告列表中展示。
- 未升级客户端继续调用旧 `uploadLocalRelayData` 时不会写入历史，返回成功但 `Accepted=0`，避免形成无报告数据。

## 验收点

1. 本地设备开始、暂停、继续、结束、保存后生成一份报告。
2. 本地设备放弃保存后，本次数据不出现在报告列表，不同步服务器。
3. 开启同步时，本地保存后服务器生成同名报告。
4. 远程中转设备未启动测量时，上报数据不入库。
5. 远程中转设备启动后数据入当前会话；暂停后不再入库；继续后恢复入库。
6. 结束后保存生成报告；放弃删除临时数据。
7. 手机端、电脑端、网页端读取同一份报告列表和报告详情。
