# 电脑端本地串口直连与数据看板

> **文档状态**：历史归档  
> **评审日期**：2026-07-17  
> **适用范围**：历史范围  
> **整理说明**：WPF 已停止。  

本文档说明 WPF 电脑端「数据看板 → 本地直连」模块的实现方式、数据采集链路，以及与现有主页采集逻辑的关系。

## 1. 功能入口

- 左侧导航新增 **「看」** 按钮（Tooltip：数据看板）
- 进入后分为两个 Tab：
  - **本地直连**：无需登录，管理串口设备并实时查看数据
  - **服务器数据**：打开服务器 Web 看板（需账号/激活，沿用原有 `DashboardWebViewWindow`）

## 2. 本地直连使用步骤

1. 打开 **数据看板 → 本地直连**
2. 点击 **添加**，填写：
   - 设备名称（用户自定义，用于标识）
   - 串口（如 `COM2`，可点「刷新」枚举当前端口）
   - 波特率（默认 `2400`，与串口模拟器一致）
3. 在左侧列表选中设备，点击 **连接**
4. 连接成功后，设备卡片出现在上方「已连接 / 连接中」区域，显示：
   - 当前实时值
   - 历史最大值
   - 历史最小值
5. 断开后设备移至下方「未连接（已添加）」区域，仍保留最后一次采集到的统计值

### 串口模拟器联调

- 串口：`COM2`
- 波特率：`2400`
- 协议：与现有采集设备一致（11 字节帧，`0x10 0x08` 开头，详见下文）

> **注意**：主页（MainPanel）启动后会自动扫描所有串口。若同一 COM 口被主页占用，看板连接可能失败。联调时建议只在一个入口使用同一串口，或暂停主页扫描后再连接看板设备。

## 3. 模块架构

```
┌─────────────────────────────────────────────────────────────┐
│  DashboardPanel (WPF UI)                                    │
│  - 设备 CRUD / 连接 / 断开                                    │
│  - 已连接 & 未连接设备分区展示                                 │
└───────────────────────────┬─────────────────────────────────┘
                            │
┌───────────────────────────▼─────────────────────────────────┐
│  DashboardPanelModel (LTBLL/Dashboard)                        │
│  - ActiveDevices / InactiveDevices                            │
│  - 协调 Store 与 ConnectService                               │
└───────┬───────────────────────────────┬─────────────────────┘
        │                               │
┌───────▼──────────────┐    ┌───────────▼─────────────────────┐
│ LocalDirectDeviceStore│    │ LocalDirectConnectService        │
│ JSON 持久化设备配置   │    │ 独立 Manage 实例（不自动扫描）   │
└──────────────────────┘    └───────────┬─────────────────────┘
                                        │
                            ┌───────────▼─────────────────────┐
                            │ LTCore.Manage                     │
                            │ ManualConnect / DisconnectPort    │
                            └───────────┬─────────────────────┘
                                        │
                            ┌───────────▼─────────────────────┐
                            │ SerialPortManager.DoParse         │
                            │ 协议解析 → ModelNewDataParam      │
                            └───────────────────────────────────┘
```

### 3.1 与现有主页的关系

| 项目 | 主页 MainPanel | 数据看板本地直连 |
|------|----------------|----------------|
| Manage 实例 | MainPanelModel 内独立实例 | LocalDirectConnectService 内独立实例 |
| 启动行为 | Start + 自动扫描全部串口 | 仅 ManualConnect，不自动扫描 |
| 登录要求 | 无 | 无 |
| 设备定义 | 物理设备自动识别 | 用户先添加「逻辑设备名 + 串口 + 波特率」 |
| 数据存储 | SQLite（DataSaveManagerSqlite） | 当前会话内存统计（Max/Min/Curr） |
| 是否改动旧逻辑 | — | **否**，全新模块 |

## 4. 数据采集与协议

### 4.1 物理层

- 串口参数：8N1（与 `SerialPortManager` 一致）
- 连接方式：`Manage.ManualConnect(port, baudRate, cancel, callback)`
- 断开方式：`Manage.DisconnectPort(port)`（本次新增公开 API）

### 4.2 协议帧（与手机端、主页一致）

| 字节 | 含义 |
|------|------|
| 0 | 呼叫码 `0x10` |
| 1 | 开始码 `0x08` |
| 2 | 设备类型码 |
| 3 | 单位/功能码 |
| 4-8 | 五位数值 BCD（`0x0A` 表示空位） |
| 9 | 小数位与符号 |
| 10 | 校验和（字节 1~9 累加 mod 256） |

解析入口：`LTCore/SerialPortManager.cs` → `DoParse`

### 4.3 数据流

1. 串口 `DataReceived` 写入缓存
2. 后台线程 `ProcessParseRecvData` 按帧解析
3. 解析成功 → `Manage.FuncDataRecv`（节流，沿用 `OnePacketTimeSecond` 配置）
4. `LocalDirectConnectService.OnDataRecv`：
   - 多语言/阈值过滤（复用 `Config.DevList` 规则）
   - 按串口映射到用户配置的 `ConfigId`
5. `LocalDirectDeviceItemModel.ApplyData` 更新通道统计

## 5. 设备配置持久化

- 路径：`%AppData%\LTControl\local_direct_devices.json`
- 模型：`LocalDirectDeviceConfig`
  - `Id`：本地唯一 ID（后续可映射为服务端 `business_device_id`）
  - `DisplayName`：用户定义名称
  - `PortName` / `BaudRate`：连接参数

卸载重装后，只要 AppData 未清除，设备列表仍可恢复（与服务端同步是后续阶段）。

## 6. 关键源码索引

| 文件 | 职责 |
|------|------|
| `LTControl.WPF/Views/DashboardPanel.xaml` | 看板 UI |
| `LTControl.WPF/Views/LocalDirectDeviceDialog.xaml` | 添加/编辑设备对话框 |
| `LTBLL/Dashboard/DashboardPanelModel.cs` | 看板 ViewModel |
| `LTBLL/Dashboard/LocalDirectDeviceItemModel.cs` | 单设备卡片与通道统计 |
| `LTBLL/Services/LocalDirectDeviceStore.cs` | JSON 存储 |
| `LTBLL/Services/LocalDirectConnectService.cs` | 串口连接与数据分发 |
| `LTBLL/Models/LocalDirectDeviceModels.cs` | 配置与数据 DTO |
| `LTCore/Manage.cs` | `DisconnectPort` 公开方法 |

## 7. 后续扩展建议（未在本阶段实现）

1. **数据入库**：为本地直连设备写入独立 SQLite 表，前缀 `local_{configId}_`
2. **服务端同步**：登录后将 `LocalDirectDeviceConfig.Id` 注册为 manual device，上传采集数据
3. **与主页合并 Manage**：全局单例连接池，避免同端口冲突
4. **多通道卡片**：同一串口多 unit 时，按通道展开多张卡片（当前展示 PrimaryChannel）

## 8. 测试清单

- [ ] 添加设备 COM2 / 2400
- [ ] 连接串口模拟器，确认状态变为「已连接」
- [ ] 实时值、最大、最小随数据更新
- [ ] 断开后设备移至下方，历史值仍可见
- [ ] 编辑/删除未连接设备
- [ ] 重启应用后设备列表从 JSON 恢复
