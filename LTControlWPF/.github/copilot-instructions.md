# LTControl WPF 迁移项目 — Copilot 工作流指令

## 项目目标

将 **LTControl.Desktop**（Avalonia 跨平台版本）完整迁移到 **LTControl.WPF**（Windows WPF .NET 8 版本），做到功能对等、视觉一致、行为一致。

- **原程序（Avalonia）**：`LTControl.Desktop` + `LTControl` 项目，运行文件位于 `E:\LTControlSetup\Setup\win-x64\LTControl-x64.exe`
- **目标程序（WPF）**：`LTControl.WPF` 项目，框架 `net8.0-windows`，使用 `UseWPF=true`

---

## 技术栈对照

| 方面 | Avalonia（原） | WPF（目标） |
|------|--------------|------------|
| 框架 | Avalonia UI | WPF (.NET 8) |
| 入口项目 | LTControl.Desktop (Program.cs) | LTControl.WPF (App.xaml) |
| 视图文件 | `*.axaml` / `*.axaml.cs` | `*.xaml` / `*.xaml.cs` |
| 图表库 | LiveChartsCore.SkiaSharpView.Avalonia | LiveChartsCore.SkiaSharpView.WPF |
| 主题/样式 | Semi.Avalonia | 自定义 Theme/Styles.xaml |
| 通知 | WindowNotificationManager | MessageBox / 自定义 Toast |
| 颜色选择器 | 内置 ColorPicker | Border 点击 + WPF ColorDialog |
| 路由事件 | RoutedEventArgs / PointerPressedEventArgs | RoutedEventArgs / MouseButtonEventArgs |
| 可见性 | `IsVisible=True/False` | `Visibility=Visible/Collapsed` |
| 数字输入 | NumericUpDown (Avalonia) | TextBox (WPF) |
| 文件夹对话框 | StorageProvider (Avalonia) | FolderBrowserDialog (WinForms) |
| 调度器 | `Dispatcher.UIThread.InvokeAsync` | `Dispatcher.BeginInvoke` |
| 开关控件 | ToggleSwitch (Avalonia) | CheckBox (WPF) |
| 无边框窗口 | ExtendClientAreaToDecorationsHint | WindowStyle=None + WindowChrome |
| 定位绑定 | `{Binding Loc[key]}` (x:DataType) | `{Binding Loc[key], Source={StaticResource vmb}}` |

---

## 迁移范围 — 视图清单

### Views/（已迁移，持续完善）

| 视图 | Avalonia 文件 | WPF 文件 | 状态 |
|-----|-------------|---------|------|
| 主窗口 | MainWindow.axaml(.cs) | MainWindow.xaml(.cs) | ✅ 基本完成 |
| 主视图导航 | MainView.axaml(.cs) | MainView.xaml(.cs) | ✅ 基本完成 |
| 主面板（实时数据+图表+日志） | MainPanel.axaml(.cs) | MainPanel.xaml(.cs) | ✅ 基本完成 |
| 历史数据查询 | DataViewPanel.axaml(.cs) | DataViewPanel.xaml(.cs) | ✅ 基本完成 |
| 单位/设备配置 | WinDevConfig.axaml(.cs) | WinDevConfig.xaml(.cs) | ✅ 基本完成 |
| 系统设置 | WinSetting.axaml(.cs) | WinSetting.xaml(.cs) | ✅ 基本完成 |
| 日志查看器 | WinLogViewer.axaml(.cs) | WinLogViewer.xaml(.cs) | ✅ 基本完成 |
| 扩展主面板 | MainPanel2.axaml(.cs) | ❌ 未迁移 | 待完成 |

### Msg/（消息对话框，已迁移）

| 对话框 | 状态 |
|--------|------|
| Message.xaml(.cs) | ✅ |
| ComInputMessage.xaml(.cs) | ✅ |
| InputMessage.xaml(.cs) | ✅ |
| InputPassword.xaml(.cs) | ✅ |

---

## 已知问题清单

### 🔴 高优先级（功能缺失）

1. **窗口最大化覆盖任务栏**（全屏问题）
   - 原因：`WindowStyle="None"` + `AllowsTransparency="True"` 在 WPF 最大化时不会自动限制到工作区
   - 修复：在 `btnMaximize_Click` 中读取 `SystemParameters.WorkArea` 限制 `MaxWidth`/`MaxHeight`；或处理 `WM_GETMINMAXINFO`
   - 文件：`LTControl.WPF/Views/MainWindow.xaml.cs`

2. **窗口缩放/调整大小功能缺失**
   - 原因：`AllowsTransparency="True"` 与 `WindowChrome` 存在兼容性问题（老版本 WPF 不支持）
   - 修复：确认 .NET 8 中已修复；`WindowChrome.ResizeBorderThickness="4"` 应生效
   - 文件：`LTControl.WPF/Views/MainWindow.xaml`

3. **面板内放大按钮（btnMax_1/2/3）行为验证**
   - 需要在连接 COM1 后确认面板展开/收起逻辑正确
   - 文件：`LTControl.WPF/Views/MainPanel.xaml.cs`

4. **MainPanel2 未迁移**
   - Avalonia 版本有 `MainPanel2.axaml`（备用主面板），WPF 版本缺失
   - 需评估是否必要

### 🟡 中优先级（UI 细节）

5. **颜色选择器替代方案**
   - Avalonia 使用内置 `ColorPicker`，WPF 版本改为点击 Border 弹出对话框，需验证保存逻辑
   - 文件：`LTControl.WPF/Views/WinSetting.xaml.cs` → `ColorCell_Click`

6. **ToggleSwitch → CheckBox 替换**
   - Avalonia 的 `ToggleSwitch` 已替换为 WPF `DataGridCheckBoxColumn`，视觉略有差异

7. **通知提示（扫描完成等）**
   - Avalonia 使用 `WindowNotificationManager` 弹出通知
   - WPF 当前对应的通知逻辑需要验证（扫描完成是否有提示）

8. **DataViewPanel 数据绑定完整性**
   - `panel_mask` Loading 遮罩逻辑需验证
   - 导出功能（btnExport_Click）需要验证

### 🟢 低优先级（功能增强）

9. **WinSetting 颜色预警列**
   - WPF 版本用 Border+Click 替代 ColorPicker，需完整测试
   
10. **语言切换按钮**
    - Avalonia 使用 DropDownButton（Flyout），WPF 使用普通 Button+ContextMenu
    - 需验证语言切换后 UI 刷新正常

---

## 功能对比验证流程

每次修改后按以下步骤验证（使用模拟 COM1 串口）：

1. **启动验证**
   - 程序正常启动，主窗口 1200×700 居中显示
   - 语言按钮显示当前语言
   - 背景图/透明度正常

2. **连接 COM1**
   - 点击扫描按钮（或图标5次）弹出连接对话框
   - 选择 COM1，设置波特率（默认2400），点击连接
   - 连接成功后状态栏显示"I"绿色标志
   - 左上面板显示实时数据卡片（每卡含当前值、平均值、最大值、最小值、计数）

3. **实时数据面板（MainPanel 左上）**
   - TabControl 分组（Group1/Group2）切换正常
   - 每个设备卡用 Viewbox 自适应缩放
   - 设备名称标签可点击（Tag 为 DevId）

4. **图表面板（MainPanel 左下）**
   - 按设备 Tab 切换图表
   - 图表支持 X 轴缩放（ZoomMode=X）
   - 面板放大按钮 btnMax_2 正常工作

5. **数据日志面板（MainPanel 右侧）**
   - 显示时间、材料、值、单位列
   - 按设备分组，每组可滚动查看
   - 面板放大按钮 btnMax_3 正常工作

6. **历史查询（DataViewPanel）**
   - 点击左侧"历史"图标切换到查询面板
   - 日期选择器、关键词过滤正常
   - 查询结果展示在 DataGrid 中
   - 导出功能正常

7. **设置页面（WinSetting）**
   - 点击左侧"设置"图标弹出设置窗口
   - 路径配置、预警设置、忽略设置三个 Tab 均可操作
   - 数据配置 Tab 需要密码验证
   - 关闭时自动保存配置

8. **窗口行为**
   - 主窗口可拖动（鼠标按住顶部拖动）
   - 主窗口可调整大小（拖动边缘）
   - 最大化不覆盖任务栏
   - 最小化正常
   - 关闭时保存配置并停止监控

---

## 代码规范（迁移时遵守）

- **命名空间**：保持 `LTControl`（与 Avalonia 版本一致）
- **不引入新依赖**：只使用项目已有的 NuGet 包
- **MVVM 规范**：视图逻辑留在 code-behind，业务逻辑在 LTBLL 共享层
- **本地化**：所有文本通过 `LocalizationManager.Instance.Translate()` 或 `{Binding Loc[key]}` 绑定
- **线程安全**：后台线程更新 UI 须用 `Dispatcher.BeginInvoke`
- **资源路径**：图片资源用 `/Assets/xxx.png`（相对 URI），不用绝对路径

---

## 编译与测试

```bash
# 编译 WPF 项目
dotnet build LTControl.WPF/LTControl.WPF.csproj -c Debug

# 运行
dotnet run --project LTControl.WPF/LTControl.WPF.csproj

# 对比运行（原程序）
E:\LTControlSetup\Setup\win-x64\LTControl-x64.exe
```

---

## 相关项目依赖

- **LTBLL**：业务逻辑层（模型、配置、本地化管理器、数据存储），Avalonia 与 WPF 共享
- **LTCore**：串口通信核心，两端共享
- **LTModel**：数据模型，两端共享
