# 数据同步与监听看板问题审计及修复指南

更新时间：2026-06-17

## 目标

本指南用于后续逐项修复数据同步和监听看板相关问题，核心关注：

- 性能：同步批次、查询分页、重试频率、避免无意义服务器请求。
- 稳定性：接口异常不应导致 UI 崩溃或循环刷错。
- 正确性：未启用同步时不得获取服务器数据；详情页实时数据、历史曲线、历史数据应一致可用。
- 可观测性：客户端和服务端都要记录足够定位问题的日志，尤其是 HTTP 状态码、接口路径、响应类型、错误正文摘要。

## 当前已确认问题

### P0：监听看板历史接口没有返回 JSON

位置：

- `LTControlServerPy/api/monitor_board.py:155`
- `LTControlServerPy/api/monitor_board.py:183`

现象：

- 手机端进入监听看板，点击设备详情后，历史曲线和历史数据为空。
- 前端可能显示 `FormatException: Unexpected character '<!doctype html>'`。

根因：

- `/api/monitorBoard/history/<device_id>` 完成分页查询后没有 `return jsonify(...)`。
- 构造历史数据的代码被误放到 `/activationRecords/<device_id>` 的 `return` 后面，成为不可达代码。
- Flask 对无返回值视图会产生 500 错误；部署在反向代理或调试环境时，前端可能收到 HTML 错误页。

修复建议：

1. 将 `items` 构造逻辑移动回 `history()`，在 `pagination` 后立即返回：
   - `Success=True`
   - `Data=items`
   - `ChartPoints=sorted(items, key=lambda x: x['TimeIso'])`
   - `Total`
   - `Pages`
   - `DeviceName`
   - `HardwareId`
2. 删除 `activation_records()` 中 `return` 后不可达的历史数据代码。
3. 新增或修复测试：登录用户绑定设备、写入 `RelayIngressRecord`，请求 `/api/monitorBoard/history/<id>`，断言 HTTP 200、`Content-Type` 为 JSON、`Data` 和 `ChartPoints` 有数据。

验收标准：

- 详情页历史曲线和历史记录能显示。
- 历史接口无数据时返回空数组，而不是 500/HTML。
- 测试覆盖有数据、无数据、无权限三种路径。

### P0：前端把 HTML 错误页直接当 JSON 解析

位置：

- `solutionltcontrol/lib/services/api/monitor_board_api.dart:166`

现象：

- 只看到 `FormatException`，无法知道真实 HTTP 状态、接口路径或响应正文。
- 这些错误没有进入日志文件，难以定位是登录失效、路由错误、服务端 500，还是代理返回了 HTML。

根因：

- `_decode()` 先 `jsonDecode()`，再检查 HTTP 状态。
- 未检查 `Content-Type`。
- 没有使用 `Log.e` 记录接口、状态码、响应头、响应摘要和堆栈。
- `snapshot/history/activationRecords` 等调用方 catch 后只显示 UI 文本，没有写日志。

修复建议：

1. `MonitorBoardApi` 引入 `Log`。
2. 增加统一请求/解析方法，至少记录：
   - method/path/full uri
   - statusCode
   - content-type
   - body 前 300 到 1000 字符
   - token 是否存在，不记录 token 原文
3. `_decode()` 先判断状态码和响应类型；非 JSON 时抛出更明确错误，例如：
   - `服务器返回非 JSON 响应: HTTP 500, content-type=text/html, body=...`
4. 捕获 `FormatException` 并写入 `Log.e`，不要让用户只看到 Dart 原始解析异常。
5. 对 `activate/bind/share/uploadLocalRelayData` 这类 POST 也加 timeout 和日志。

验收标准：

- 再遇到 HTML 响应时，日志能看到具体 URL、状态码、响应类型和正文摘要。
- UI 显示友好错误，不出现裸 `Unexpected character`。

### P0：未启用数据同步时，服务器监听仍会请求服务器

位置：

- `solutionltcontrol/lib/presentation/monitor_board/monitor_board_page.dart:23`
- `solutionltcontrol/lib/config/user_config_provider.dart:339`
- `solutionltcontrol/lib/presentation/monitor_board/widgets/server_native_tab.dart:35`

现象：

- 用户未启用“数据同步”时，监听看板仍可显示服务器连接页并周期性请求 `/api/monitorBoard/snapshot`。
- 这不符合期望：未启用同步时，看板应只提示“当前未启用同步功能，将不会获取服务器数据”。

根因：

- `getShowServerMonitorFeatures()` 只检查监听看板大类、登录状态、服务器监听开关，不检查 `_syncData`。
- `ServerNativeMonitorTab.initState()` 立即 `_reload()`，随后每 3 秒自动请求一次。

修复建议：

1. 在 `MonitorBoardPage` 层增加同步开关判断：
   - 未启用同步时，不创建 `ServerNativeMonitorTab`。
   - 展示静态提示页面，不启动 timer，不请求服务器。
2. 或新增同步感知的 `getShowServerMonitorFeaturesWhenSyncEnabled()`，避免全局语义突然变化。
3. 页面文案明确：“当前未启用同步功能，将不会获取服务器数据。”
4. 切换同步开关后通过 `UserConfigProvider.notifyListeners()` 自动刷新页面。

验收标准：

- 关闭数据同步后进入监听看板，不产生 `/api/monitorBoard/*` 请求。
- 打开数据同步后服务器监听恢复正常。

### P1：详情页实时数据不会刷新

位置：

- `solutionltcontrol/lib/presentation/monitor_board/widgets/server_native_tab.dart:523`
- `solutionltcontrol/lib/presentation/monitor_board/widgets/server_native_tab.dart:548`

现象：

- 列表卡片每 3 秒刷新，但进入设备详情后，“实时数据”仍使用进入页面时传入的 `widget.device`。
- 详情页只加载历史和激活记录，没有刷新设备摘要。

根因：

- `DeviceDetailPage` 没有定时刷新快照，也没有根据 `DeviceId` 重新获取当前设备状态。
- `_buildSummary()` 使用 `widget.device`，不会随服务器数据变化。

修复建议：

1. 详情页维护 `_device` 状态，初始为 `widget.device`。
2. 新增 `_reloadDetail()`：
   - 调用 `snapshot()`，按 `DeviceId` 找当前设备，更新 `_device`。
   - 调用 `history()` 和 `activationRecords()`。
3. 增加 3 秒或 5 秒定时刷新，退出页面时取消。
4. 手动刷新按钮调用同一个刷新方法。
5. 后续可优化为 SSE/WebSocket，避免全量 snapshot 轮询。

验收标准：

- 设备详情页停留时，当前值、总包数、在线状态、最近时间会自动变化。
- 退出详情页后不再请求服务器。

### P1：同步上传异常可能被吞掉，调用方误判成功

位置：

- `solutionltcontrol/lib/services/sync/sync_service.dart`
- `solutionltcontrol/lib/services/api/api_client_http.dart`

风险：

- `ErrorHandler.safeExecute(defaultValue: UploadResponse(success:false))` 会把网络/解析异常转换为普通失败结果。
- `performFullSync()` 无论 `performSync()` 内部步骤失败与否，最终都返回 `success: true`。
- `_uploadLocalData()` catch 后只 `Log.i`，没有向外表达失败状态。

修复建议：

1. 同步流程引入结构化结果：每张表上传/下载成功数、失败数、最后错误。
2. `performFullSync()` 根据实际结果返回 `success=false` 或 `partial=true`。
3. 重要异常使用 `Log.e`，带 stackTrace。
4. 对可重试错误和不可重试错误分类，避免无限重试同一批坏数据。

验收标准：

- 断网、401、500、JSON 解析失败时，同步页面和日志都能体现失败原因。
- 自动同步不会把失败周期记录成“同步完成”。

### P1：本地监听同步失败每 3 秒全量重试，存在性能与稳定性风险

位置：

- `solutionltcontrol/lib/presentation/monitor_board/widgets/local_connection_tab.dart:41`
- `solutionltcontrol/lib/presentation/monitor_board/widgets/local_connection_tab.dart:91`

风险：

- 每 3 秒检查所有配置的待同步包。
- 失败后立即进入下一轮 3 秒重试，没有指数退避。
- 单次上传的 pending 包数量未在 UI 层限流，堆积后可能产生大请求。
- catch 使用 `debugPrint` 或 UI 状态，日志文件不完整。

修复建议：

1. 每个本地配置维护 `nextRetryAt`、`failureCount`。
2. 上传按批次限制，例如每次 100 到 500 包。
3. 失败后指数退避，成功后清零。
4. 所有失败写 `Log.e`，包含 configId、pending 数、HTTP 状态和错误。

验收标准：

- 服务端不可用时不会每 3 秒持续打满请求。
- 恢复网络后能继续上传积压数据。

### P1：服务端监听看板查询仍有性能风险

位置：

- `LTControlServerPy/api/monitor_board.py:31`
- `LTControlServerPy/api/monitor_board.py:60`

风险：

- `_build_payload()` 对设备列表查询后，再查询所有 `DeviceStreamMeta`、最新测量、逐设备查询会员状态。
- 设备多时 `get_device_membership(device.id)` 可能形成 N+1 查询。
- 最新测量用 `max(measured_at)` join；如果同一设备同一时间有多条数据，可能出现重复行覆盖不确定。

修复建议：

1. 批量查询 `DeviceMembership`，构建 `membership_by_device`。
2. 确认数据库索引：
   - `measurement_data(device_id, is_deleted, measured_at)`
   - `relay_ingress_records(device_id, is_deleted, parse_ok, recv_time)`
   - `device_bindings(user_id, device_id, is_deleted)`
3. 最新数据优先从 `DeviceStreamMeta` 或专门 latest 表读取，减少扫描历史表。
4. 对 dashboard snapshot 增加服务端耗时日志，超过阈值记录设备数、查询耗时。

验收标准：

- 100/1000 设备规模下 snapshot 响应时间有基准数据。
- 慢请求日志能定位卡在哪一步。

### P2：服务端错误日志覆盖不足

位置：

- `LTControlServerPy/app.py`
- `LTControlServerPy/logging_config.py`
- `LTControlServerPy/api/monitor_board.py`

现状：

- 已有 request/response 日志和 root logger 文件输出。
- 但 HTTPException 直接返回，404/405/401/403 等不会包含响应体摘要。
- monitor board 业务分支缺少结构化日志，尤其是 history/snapshot/uploadLocalRelayData。

修复建议：

1. `after_request` 对 `/api/monitorBoard`、`/api/dataSync`、`/api/measurement` 记录更详细字段：
   - user id
   - endpoint
   - status
   - duration ms
   - response content type
2. `history()`、`snapshot()`、`uploadLocalRelayData()` 增加 info/warn/error 日志。
3. HTTPException 处理保留状态码，同时对 API 路径返回 JSON，不返回 HTML。
4. 为 API 统一错误处理：`/api/*` 任何异常都返回 JSON `{Success:false, Message, Code}`。

验收标准：

- API 404/405/500 对 Flutter 都返回 JSON。
- 服务端 `logs/server.log` 能定位一次失败请求的路径、用户、状态码和堆栈。

## 建议修复顺序

1. 修复 `/api/monitorBoard/history` 无返回值和不可达代码。
2. 强化 `MonitorBoardApi` 的非 JSON 响应处理和日志。
3. 修复未启用同步时服务器监听仍请求服务器的问题。
4. 修复设备详情页实时数据不刷新。
5. 补齐前后端日志和 API JSON 错误处理。
6. 优化同步结果上报、批次重试和本地监听退避策略。
7. 做服务端 snapshot/history 查询性能优化和索引核查。

## 回归测试清单

- 同步关闭：进入监听看板，只显示未启用提示；抓日志确认没有 `/api/monitorBoard/*` 请求。
- 同步开启且未登录：服务器监听提示先登录，不请求需要 token 的数据。
- 同步开启且登录：服务器监听每 3 秒刷新列表。
- 点击设备详情：当前值自动刷新；历史曲线和历史数据有数据；无数据时空态正常。
- 服务端返回 401/403/404/500：客户端日志包含 URL、状态码、响应类型、正文摘要。
- 服务端返回 HTML：客户端不抛裸 `FormatException`，日志能看到 HTML 摘要。
- 本地监听同步：服务器不可用时进入退避；恢复后继续上传。
- 数据同步：上传/下载部分失败时，同步页面显示失败或部分成功，不显示完全成功。

## 后续实施记录

后续每修复一项，请在这里追加：

- 日期
- 修改文件
- 修复项编号
- 测试命令
- 测试结果

### 2026-06-17 第一轮修复

- 修改文件：
  - `LTControlServerPy/api/monitor_board.py`
  - `LTControlServerPy/app.py`
  - `solutionltcontrol/lib/services/api/monitor_board_api.dart`
  - `solutionltcontrol/lib/presentation/monitor_board/monitor_board_page.dart`
  - `solutionltcontrol/lib/presentation/monitor_board/widgets/server_native_tab.dart`
  - `solutionltcontrol/assets/languages/zh_CN.json`
  - `solutionltcontrol/assets/languages/en_US.json`
- 修复项：
  - P0：监听看板历史接口没有返回 JSON。
  - P0：前端把 HTML 错误页直接当 JSON 解析。
  - P0：未启用数据同步时，服务器监听仍会请求服务器。
  - P1：详情页实时数据不会刷新。
  - P2：`/api/*` HTTPException 默认返回 HTML。
- 测试命令：
  - `dart format lib/services/api/monitor_board_api.dart lib/presentation/monitor_board/monitor_board_page.dart lib/presentation/monitor_board/widgets/server_native_tab.dart lib/config/user_config_provider.dart`
  - `dart analyze lib/services/api/monitor_board_api.dart lib/presentation/monitor_board/monitor_board_page.dart lib/presentation/monitor_board/widgets/server_native_tab.dart`
  - `python3 -m json.tool assets/languages/zh_CN.json >/dev/null && python3 -m json.tool assets/languages/en_US.json >/dev/null`
  - `./venv/bin/python -m py_compile app.py api/monitor_board.py`
  - `./venv/bin/python - <<'PY' ... PY` 临时 Flask test client 验证 history JSON 与 `/api/*` 404 JSON。
- 测试结果：
  - Dart 格式化通过。
  - Dart 分析通过，无 issue。
  - 语言 JSON 校验通过。
  - Python 编译检查通过。
  - 临时 Flask 验证通过：`/api/monitorBoard/history/<id>` 返回 200 JSON，`Data/ChartPoints` 有数据；`/api/not-found-for-json-check` 返回 404 JSON。
  - `pytest` 未运行：系统 Python 与仓库 `venv` 均未安装 pytest。

### 2026-06-17 第二轮修复与测试补齐

- 修改文件：
  - `LTControlServerPy/app.py`
  - `LTControlServerPy/tests/test_monitor_board_api.py`
  - `solutionltcontrol/lib/presentation/monitor_board/widgets/local_connection_tab.dart`
- 修复项：
  - P1：本地监听同步失败每 3 秒全量重试，改为每轮最多 200 条，并按 5s/10s/20s...最高 300s 指数退避。
  - P2：服务端对 `/api/monitorBoard`、`/api/dataSync`、`/api/measurement` 增加结构化耗时日志，包含 method/path/status/duration_ms/user_id/content_type。
  - 增加监听看板 API 回归测试，覆盖 history 有数据、history 空数据、`/api/*` 404 JSON。
- 测试命令：
  - `./venv/bin/python -m pip install -r requirements-dev.txt`
  - `./venv/bin/python -m pytest tests/test_monitor_board_api.py -q`
  - `./venv/bin/python -m py_compile app.py api/monitor_board.py`
  - `dart analyze lib/presentation/monitor_board/widgets/local_connection_tab.dart lib/services/api/monitor_board_api.dart lib/presentation/monitor_board/monitor_board_page.dart lib/presentation/monitor_board/widgets/server_native_tab.dart`
  - `python3 -m json.tool assets/languages/zh_CN.json >/dev/null && python3 -m json.tool assets/languages/en_US.json >/dev/null`
  - `./venv/bin/python -m pytest -q`
- 测试结果：
  - 已安装 `pytest`、`pytest-flask`、`requests` 等开发测试依赖。
  - `tests/test_monitor_board_api.py` 通过：3 passed。
  - Python 编译检查通过。
  - Dart 局部分析通过，无 issue。
  - 语言 JSON 校验通过。
  - 全量 pytest 可执行，结果为 113 passed / 26 failed。失败集中在旧测试预期未更新：
    - `tests/test_auth.py` 仍断言中文消息，但当前接口返回英文消息。
    - `tests/test_measurement.py`、`tests/test_dashboard.py`、`tests/test_relay_ingest.py`、`tests/test_membership_sync_workflow.py` 等仍按旧的“账号会员激活”流程上传数据；当前代码已改为设备级激活，未激活设备会返回 `DEVICE_MEMBERSHIP_REQUIRED`/403。

### 2026-06-17 第三轮修复：账号激活迁移为设备激活

- 修改文件：
  - `LTControlServerPy/tests/conftest.py`
  - `LTControlServerPy/tests/test_measurement.py`
  - `LTControlServerPy/tests/test_dashboard.py`
  - `LTControlServerPy/tests/test_relay_ingest.py`
  - `LTControlServerPy/tests/test_permissions.py`
  - `LTControlServerPy/tests/test_e2e_flow.py`
  - `LTControlServerPy/tests/test_membership_sync_workflow.py`
  - `LTControlServerPy/tests/test_auth.py`
- 结论：
  - 生产代码的数据上传、直连测量、中转上报已经按设备级激活拦截，这是正确方向，不应回退为账号会员绕过。
  - `/api/entitlement/activateCode`、`/api/membership/activateCard` 仍代表旧账号会员/卡密状态；同步上传链路必须显式激活具体设备。
  - 测试新增 `activate_device()`，统一通过 `/api/monitorBoard/activate` 激活 `BusinessDeviceId`。
- 修复项：
  - 将测量上传、看板数据、中转上报、权限、E2E、会员同步流程测试从账号激活迁移到设备激活。
  - 未激活同步拦截断言改为 `DEVICE_MEMBERSHIP_REQUIRED`。
  - 认证测试兼容 i18n 的中文/英文消息，避免与当前默认语言 `en` 冲突。
- 测试命令：
  - `./venv/bin/python -m pytest tests/test_measurement.py tests/test_dashboard.py tests/test_relay_ingest.py tests/test_permissions.py tests/test_e2e_flow.py tests/test_membership_sync_workflow.py -q`
  - `./venv/bin/python -m pytest -q`
  - `dart analyze lib/presentation/monitor_board/widgets/local_connection_tab.dart lib/services/api/monitor_board_api.dart lib/presentation/monitor_board/monitor_board_page.dart lib/presentation/monitor_board/widgets/server_native_tab.dart`
  - `./venv/bin/python -m py_compile app.py api/monitor_board.py api/auth.py`
- 测试结果：
  - 设备激活相关后端测试通过：84 passed。
  - 全量后端测试通过：139 passed。
  - Dart 局部分析通过，无 issue。
  - Python 编译检查通过。

### 2026-06-17 第四轮修复：采集/巡检/同步链路健壮性

- 范围：
  - 不再局限监听看板，扩展到数据采集、巡检数据同步、删除同步、设备注册和通用 API 客户端。
- 新发现风险：
  - 通用同步 API 客户端仍直接 `jsonDecode`，服务端/反代返回 HTML 时会再次出现裸 `FormatException`。
  - 设备注册 API 缺少超时和非 JSON 响应诊断，绑定/创建设备失败时不利于定位。
  - 同步上传遇到整批 HTTP/API 失败时，旧逻辑会把本批每条业务记录累计失败次数并继续翻页，短暂网络故障可能导致大量本地记录被错误排除。
  - `/api/dataSync/*/upload` 未校验 `Records` 类型，字符串等非法输入会进入循环并产生不可预测错误。
  - 同步上传和直连测量上传缺少批次上限，异常客户端可能一次提交超大数组拖慢服务。
  - 同步下载 `PageSize` 非数字时可能触发服务端异常。
  - `ApiResponse` 只读取小写 `success/message/data`，而部分服务端接口返回 `Success/Message/Data`，会导致误判失败。
- 修改文件：
  - `solutionltcontrol/lib/services/api/api_client_http.dart`
  - `solutionltcontrol/lib/services/api/api_response.dart`
  - `solutionltcontrol/lib/services/api/device_registry_api.dart`
  - `solutionltcontrol/lib/services/sync/sync_service.dart`
  - `LTControlServerPy/api/data_sync.py`
  - `LTControlServerPy/api/measurement.py`
  - `LTControlServerPy/tests/test_data_sync_robustness.py`
  - `LTControlServerPy/tests/test_measurement.py`
- 修复项：
  - 通用 API 客户端增加 content-type/正文形态检查、响应摘要日志和 JSON 根节点校验。
  - 删除 ID 下载、删除通知响应兼容大小写字段。
  - 设备注册 API 增加 10 秒超时、非 JSON 检测和错误摘要日志。
  - 同步批处理遇到整批失败时停止本轮同步，等待下一轮重试；只有服务端明确返回失败记录 ID 时才累计业务记录失败次数。
  - `Records` 必须是数组，上传批次限制为 500 条，超限返回 `BATCH_TOO_LARGE`/413。
  - 直连测量上传批次限制为 1000 条，超限返回 `BATCH_TOO_LARGE`/413。
  - 同步下载 `PageSize` 必须可转整数，并限制在 1 到 500。
- 测试命令：
  - `dart format lib/services/api/api_client_http.dart lib/services/api/api_response.dart lib/services/api/device_registry_api.dart lib/services/sync/sync_service.dart`
  - `dart analyze lib/services/api/api_client_http.dart lib/services/api/api_response.dart lib/services/api/device_registry_api.dart lib/services/sync/sync_service.dart lib/services/api/monitor_board_api.dart lib/presentation/monitor_board/widgets/local_connection_tab.dart`
  - `./venv/bin/python -m py_compile api/data_sync.py api/measurement.py app.py`
  - `./venv/bin/python -m pytest tests/test_data_sync_robustness.py tests/test_measurement.py -q`
  - `./venv/bin/python -m pytest -q`
- 测试结果：
  - Dart 格式化完成。
  - Dart 局部分析通过，无 issue。
  - Python 编译检查通过。
  - 新增/相关测试通过：17 passed。
  - 全量后端测试通过：143 passed。

## 仍建议继续排查的风险清单

- 采集入库：本地 `DataProcessor`/DAO 中部分异常只打印 `debugPrint`，建议逐步改为 `Log.e`，并带上用户、巡检 ID、测试点 ID、连接类型。
- 巡检数据体积：照片/原始包可能让单条巡检记录过大，建议增加客户端分包或服务端请求体大小限制与友好提示。
- 下载分页：当前同步下载主要依赖 `LastSyncTime`，建议确认同一时间戳多条记录时不会漏同步，可考虑增加稳定排序键或游标。
- 上传幂等：服务端按 `UId + Version` upsert，建议补充同 UID 低版本、高版本、同版本重复上传测试。
- 中转 TCP：重放缓存按请求清理，极端高并发下可能有 O(n) 清理成本，后续可改为定期清理或容量上限。
- 日志一致性：服务端部分 `logger.error` 还未带 `exc_info=True`，客户端部分页面仍直接 `debugPrint`，建议逐步统一到文件日志。

### 2026-06-17 第五轮修复：分页游标/大照片/幂等/重放缓存/日志

- 修改文件：
  - `LTControlServerPy/api/data_sync.py`
  - `LTControlServerPy/gateway_ingest/service.py`
  - `LTControlServerPy/tests/test_data_sync_robustness.py`
  - `LTControlServerPy/tests/test_relay_ingest.py`
  - `solutionltcontrol/lib/services/api/api_client_http.dart`
  - `solutionltcontrol/lib/services/api/paged_response.dart`
  - `solutionltcontrol/lib/services/sync/sync_service.dart`
  - `solutionltcontrol/lib/services/data/data_pipeline.dart`
- 修复项：
  - 下载分页从单一 `LastSyncTime` 改为 `LastSyncTime + LastRecordUId` 稳定游标，服务端按 `server_update_time, uid` 排序，避免同一时间戳超过一页时漏同步。
  - 客户端下载过程中只使用临时游标推进，整张表本轮下载完成后才写入本地同步版本；中途断网会重复拉取部分已保存数据，但不会漏数据。
  - `_parse_datetime` 支持 `+00:00`/`Z` 等标准 ISO 格式，避免客户端时间字符串无法被服务端正确解析。
  - 巡检照片增加单条 16MB 解码大小校验，超限返回 `PHOTO_TOO_LARGE`/413；客户端巡检上传批次从 50 降到 5。
  - 补充上传幂等测试：同 UID 同版本重复上传跳过，高版本上传更新。
  - 中转重放缓存增加 `MAX_REPLAY_SIGNATURES=10000` 容量上限，超过后淘汰最早签名，防止 TTL 内有效签名堆积。
  - `PagedResponse`、`DataPipeline` 的底层采集/同步日志从 `debugPrint` 迁移到 `Log`，便于进入文件日志定位。
- 测试命令：
  - `./venv/bin/python -m pytest tests/test_data_sync_robustness.py tests/test_relay_ingest.py -q`
  - `./venv/bin/python -m pytest -q`
  - `./venv/bin/python -m py_compile api/data_sync.py gateway_ingest/service.py`
  - `dart format lib/services/api/api_client_http.dart lib/services/api/paged_response.dart lib/services/sync/sync_service.dart lib/services/data/data_pipeline.dart`
  - `dart analyze lib/services/api/api_client_http.dart lib/services/api/api_response.dart lib/services/api/device_registry_api.dart lib/services/api/paged_response.dart lib/services/sync/sync_service.dart lib/services/data/data_pipeline.dart lib/presentation/monitor_board/widgets/local_connection_tab.dart`
- 测试结果：
  - 分页/照片/幂等/中转相关测试通过：24 passed。
  - 全量后端测试通过：147 passed。
  - Python 编译检查通过。
  - Dart 局部分析通过，无 issue。

## 下一步建议

- 继续把 `data_database_storage.dart`、巡检 ViewModel、扫描页面中的关键 `debugPrint` 分批迁移到 `Log`，优先处理 catch 分支和数据丢弃分支。
- 针对巡检照片，后续可做真正的分块上传或对象存储化；当前修复是服务端保护和小批次降载。
- 为同步下载增加“中途失败后重复拉取但不漏数据”的集成测试，覆盖客户端本地同步版本延迟提交策略。

### 2026-06-18 第六轮修复：三端横向排查与监听详情分页改造

- 范围：
  - 手机端 `solutionltcontrol`
  - 电脑端 `LTControlWPF`
  - 服务端 `LTControlServerPy`
- 新发现风险：
  - 手机端监听看板设备详情一次加载较多历史记录，并同时展示曲线和激活记录；历史数据大时容易卡顿或请求过大。
  - 设备激活记录放在详情页，会让“实时数据/历史数据”页面承担不相关数据，且每次进详情都会多请求一次激活记录。
  - 服务端 `/api/monitorBoard/history` 只支持 page/per_page，不支持“先 20 条，再从第 21 条开始取 50 条”的精确懒加载。
  - WPF 多个 HTTP 服务直接 `ReadAsStringAsync + JsonConvert.DeserializeObject`，遇到反向代理 HTML/非 JSON 错误页时会出现与手机端类似的裸解析异常。
  - 手机端采集/通信底层仍有关键 `debugPrint`，采集丢包、连接断开、巡检测试点更新等问题不一定进入文件日志。
- 修改文件：
  - `LTControlServerPy/api/monitor_board.py`
  - `LTControlServerPy/tests/test_monitor_board_api.py`
  - `solutionltcontrol/lib/services/api/monitor_board_api.dart`
  - `solutionltcontrol/lib/presentation/monitor_board/widgets/server_native_tab.dart`
  - `solutionltcontrol/assets/languages/zh_CN.json`
  - `solutionltcontrol/assets/languages/en_US.json`
  - `solutionltcontrol/lib/services/communication/generic_comm_manager.dart`
  - `solutionltcontrol/lib/services/communication/multi_comm_manager.dart`
  - `solutionltcontrol/lib/services/data/data_processor.dart`
  - `solutionltcontrol/lib/services/data/data_database_storage.dart`
  - `solutionltcontrol/lib/app_initializer.dart`
  - `solutionltcontrol/lib/config/user_provider.dart`
  - `solutionltcontrol/lib/presentation/profile/widgets/account_security_page.dart`
  - `LTControlWPF/LTBLL/Services/HttpJsonHelper.cs`
  - `LTControlWPF/LTBLL/Services/AuthService.cs`
  - `LTControlWPF/LTBLL/Services/MonitorBoardApiService.cs`
  - `LTControlWPF/LTBLL/Services/DeviceRegistryService.cs`
  - `LTControlWPF/LTBLL/Services/DeviceDataSyncService.cs`
  - `LTControlWPF/LTBLL/Services/LocalDirectDeviceStore.cs`
  - `LTControlWPF/LTBLL/Services/MembershipService.cs`
  - `LTControlWPF/LTBLL/Services/BillingService.cs`
  - `LTControlWPF/LTBLL/Services/ServerDashboardService.cs`
- 修复项：
  - `/api/monitorBoard/history` 新增 `offset/limit` 参数，按 `recv_time desc, id desc` 稳定排序；保留原有 `page/per_page` 兼容。
  - 手机端设备详情历史记录改为横向表格，首次只加载最近 20 条；滚动到底部后每次追加 50 条。
  - 设备详情移除激活记录请求和展示。
  - 设备卡片操作菜单新增“激活记录”按钮，点击进入独立激活记录页面。
  - WPF 新增 `HttpJsonHelper`，集中处理非 JSON 响应、JSON 解析失败和响应摘要日志。
  - WPF 认证、监听看板、设备注册、直连测量上传、会员、支付状态等 HTTP 服务接入安全 JSON 解析和 15 秒超时。
  - WPF 直连测量上传增加队列上限 5000、每轮最多发送 200、失败最多重试 3 次，并记录服务端错误正文摘要。
  - WPF 本地直连设备配置 JSON 读取失败时写入日志。
  - WPF SSE 连接/事件解析失败写入日志，不再完全吞异常。
  - 手机端通信/采集底层部分关键 `debugPrint` 迁移到 `Log` 文件日志。
  - 手机端隐私版本检查、自动登录 token 校验、注销账号接口增加非 JSON 响应保护；遇到 HTML/网关错误页时写入日志并给出可控失败提示，避免裸 `FormatException`。
- 测试命令：
  - `dart format lib/presentation/monitor_board/widgets/server_native_tab.dart lib/services/api/monitor_board_api.dart`
  - `dart analyze lib/presentation/monitor_board/widgets/server_native_tab.dart lib/services/api/monitor_board_api.dart`
  - `dart analyze lib/services/communication/generic_comm_manager.dart lib/services/communication/multi_comm_manager.dart lib/services/data/data_processor.dart lib/services/data/data_database_storage.dart lib/services/data/data_pipeline.dart lib/services/api/paged_response.dart lib/services/sync/sync_service.dart`
  - `dart analyze lib/app_initializer.dart lib/config/user_provider.dart lib/presentation/profile/widgets/account_security_page.dart lib/presentation/monitor_board/widgets/server_native_tab.dart lib/services/api/monitor_board_api.dart lib/services/communication/generic_comm_manager.dart lib/services/communication/multi_comm_manager.dart lib/services/data/data_processor.dart lib/services/data/data_database_storage.dart lib/services/data/data_pipeline.dart lib/services/api/paged_response.dart lib/services/sync/sync_service.dart`
  - `python3 -m json.tool assets/languages/zh_CN.json >/dev/null && python3 -m json.tool assets/languages/en_US.json >/dev/null`
  - `./venv/bin/python -m py_compile api/monitor_board.py`
  - `./venv/bin/python -m pytest tests/test_monitor_board_api.py -q`
  - `./venv/bin/python -m pytest -q`
  - `dotnet build LTControl.sln`
  - `git diff --check`
- 测试结果：
  - 监听看板 API 测试通过：4 passed。
  - 全量后端测试通过：148 passed。
  - Flutter 局部分析通过，无 issue。
  - 语言 JSON 校验通过。
  - Python 编译检查通过。
  - `git diff --check` 通过。
  - WPF 构建未能执行：当前环境仅有 .NET SDK 6/7，项目目标为 `net8.0-windows`，`dotnet build` 报 `NETSDK1045`。需要在安装 .NET 8 SDK 的 Windows/.NET 环境中再跑一次完整构建。

## 当前剩余风险

- WPF 代码已做静态层面的网络解析收敛，但本机无法执行 .NET 8 构建验证。
- 手机端页面层仍有较多 `debugPrint`，但采集/同步/通信底层关键链路已开始进入文件日志；后续可继续迁移页面级日志。
- 监听看板历史表格当前仍在单页面累积已加载行；如果单设备历史极大且用户一直下滑，后续可加“只保留最近 N 页”的虚拟列表策略。
