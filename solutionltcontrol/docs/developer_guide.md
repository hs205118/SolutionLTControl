# Meter Helper - 开发文档 / Developer Guide

> 版本：1.0.8 | 最后更新：2026-04-01

---

## 目录

1. [概览 / Overview](#1-概览--overview)
2. [项目结构 / Project Structure](#2-项目结构--project-structure)
3. [架构设计 / Architecture](#3-架构设计--architecture)
4. [模块说明 / Modules](#4-模块说明--modules)
5. [数据模型与持久化 / Data Model & Persistence](#5-数据模型与持久化--data-model--persistence)
6. [核心业务流程 / Core Flows](#6-核心业务流程--core-flows)
7. [配置与环境 / Configuration & Environments](#7-配置与环境--configuration--environments)
8. [日志与错误处理 / Logging & Error Handling](#8-日志与错误处理--logging--error-handling)
9. [扩展与定制 / Extension & Customization](#9-扩展与定制--extension--customization)
10. [构建与部署 / Build & Deployment](#10-构建与部署--build--deployment)

---

## 1. 概览 / Overview

### 系统简介

Meter Helper 是一款基于 Flutter 的多平台便携式仪表数据采集与巡检管理应用。通过蓝牙低功耗（BLE）连接各类工业检测仪器，实时采集转速、温度、湿度等数据，提供数据巡检、报告导出、云端同步等功能。

### 技术栈

| 层级 | 技术 |
|------|------|
| 框架 | Flutter 3.x / Dart ≥3.6.2 |
| 状态管理 | Provider (ChangeNotifier) + flutter_bloc |
| 依赖注入 | GetIt + Injectable |
| 网络 | Dio + http |
| 蓝牙 | flutter_blue_plus / universal_ble |
| 本地数据库 | SQLite (sqflite / sqflite_common_ffi) |
| 键值存储 | SharedPreferences |
| 图表 | fl_chart + syncfusion_flutter_charts |
| 导出 | 自研 OOXML Word 生成器 (archive) |
| 目标平台 | Android, iOS, Windows, macOS, Linux, HarmonyOS (OHOS) |

### 关键第三方库

- **flutter_blue_plus** — BLE 通讯（Android/iOS）
- **flutter_blue_plus_ohos** — BLE 通讯（HarmonyOS，本地 patched 版本）
- **flutter_blue_plus_windows** — BLE 通讯（Windows）
- **universal_ble** — 跨平台 BLE 统一接口
- **dio** — HTTP 客户端，支持拦截器
- **sqflite** — SQLite 数据库
- **provider** — UI 级状态管理
- **get_it / injectable** — 依赖注入容器
- **fl_chart** — 数据趋势图表
- **geolocator / geocoding** — 地理定位及地址转换
- **permission_handler** — 运行时权限管理
- **archive** — ZIP 压缩（用于 .docx 生成）

---

## 2. 项目结构 / Project Structure

```
solutionltcontrol/
├── lib/                          # 应用主代码
│   ├── main.dart                 # 入口：错误捕获 + 启动
│   ├── app_initializer.dart      # 初始化流程（DI、数据库等）
│   ├── app.dart                  # 根 Widget（MultiProvider + MaterialApp）
│   ├── error_app.dart            # 初始化失败时的错误展示页
│   ├── config/                   # 全局配置与Provider
│   │   ├── app_config.dart       # 服务器地址等全局配置（单例）
│   │   ├── app_theme.dart        # 多主题定义
│   │   ├── user_provider.dart    # 用户登录状态
│   │   ├── user_config_provider.dart  # 用户偏好设置
│   │   ├── theme_provider.dart   # 主题切换
│   │   ├── download_language_provider.dart  # 多语言 i18n
│   │   ├── download_config_provider.dart   # 设备配置
│   │   ├── config_storage_provider.dart    # 配置持久化
│   │   └── running_section_provider.dart   # 运行中的巡检会话
│   ├── core/                     # 基础设施层
│   │   ├── di/injection.dart     # GetIt 依赖注入配置
│   │   ├── utils/                # 工具类（日志、错误处理、格式化等）
│   │   └── constants/            # 常量定义（应用常量、数据常量）
│   ├── data/                     # 数据层
│   │   ├── entity/               # 数据库实体（BaseEntity 派生）
│   │   ├── models/               # 业务模型（ParsedData 等）
│   │   ├── datasources/          # 数据源接口与实现
│   │   └── repositories/         # 仓库层抽象
│   ├── services/                 # 服务/业务逻辑层
│   │   ├── api/                  # HTTP API 客户端
│   │   ├── bluetooth/            # BLE 通讯抽象与实现
│   │   ├── communication/        # 多通道通讯管理器
│   │   ├── data/                 # 数据处理管线与存储
│   │   ├── database/             # SQLite 数据库 + DAO
│   │   ├── sync/                 # 数据同步服务
│   │   └── export/               # Word 文档导出
│   ├── presentation/             # UI 展示层
│   │   ├── home_page.dart        # 主页（5 Tab 底部导航）
│   │   ├── common/               # 通用页面（登录、注册）
│   │   ├── scan/                 # 蓝牙扫描连接
│   │   ├── collection/           # 数据采集监控
│   │   ├── inspection/           # 数据巡检
│   │   ├── report/               # 数据报告
│   │   ├── profile/              # 个人中心与设置
│   │   ├── sync/                 # 数据同步页面
│   │   └── debug/                # 调试工具（隐藏入口）
│   └── help/                     # 辅助/帮助模块
├── assets/
│   ├── config/                   # 设备配置 JSON（中/英）
│   ├── languages/                # 多语言翻译 JSON（中/英）
│   └── images/                   # 图片资源
├── android/                      # Android 平台代码
├── ios/                          # iOS 平台代码
├── ohos/                         # HarmonyOS 平台代码
├── windows/                      # Windows 平台代码
├── macos/                        # macOS 平台代码
├── linux/                        # Linux 平台代码
├── flutter_blue_plus_ohos_local/ # 本地 patched BLE 插件（OHOS）
├── docs/                         # 文档目录（用户说明、隐私政策等）
├── tools/                        # 构建工具与签名脚本
├── test/                         # 测试代码
└── pubspec.yaml                  # 依赖声明
```

> **`docs/` 目录**：存放用户使用说明文档（user_guide.html）、隐私政策（privacy_policy.html）、开发文档（developer_guide.md）及其他发布所需文档。

---

## 3. 架构设计 / Architecture

### 分层架构

应用采用 **Clean Architecture** 思想的 4 层分层：

```
┌─────────────────────────────────────┐
│         Presentation Layer          │  Flutter Widgets + ChangeNotifier VM
│   (lib/presentation/, lib/config/)  │
├─────────────────────────────────────┤
│          Service Layer              │  业务逻辑、通讯、同步
│        (lib/services/)              │
├─────────────────────────────────────┤
│           Data Layer                │  实体、模型、仓库、数据源
│         (lib/data/)                 │
├─────────────────────────────────────┤
│       Core / Infrastructure         │  DI、工具类、常量
│        (lib/core/)                  │
└─────────────────────────────────────┘
```

### 各层职责

| 层 | 目录 | 职责 |
|----|------|------|
| **Presentation** | `lib/presentation/`, `lib/config/` | UI 页面、Widget、ViewModel（ChangeNotifier）、全局 Provider |
| **Service** | `lib/services/` | BLE 连接管理、数据解析、API 调用、数据同步、文档导出 |
| **Data** | `lib/data/` | 数据库实体定义、业务模型、仓库接口与实现、数据源 |
| **Core** | `lib/core/` | GetIt DI 配置、日志工具、错误处理、格式化、常量 |

### 依赖注入

使用 `GetIt` 作为 Service Locator，通过 `sl<T>()` 全局访问：

```dart
// lib/core/di/injection.dart
final sl = GetIt.instance;

Future<void> configureDependencies() async {
  // 注册数据库、服务、仓库等
  sl.registerSingleton<AppDatabase>(AppDatabase());
  sl.registerLazySingleton<SyncService>(() => SyncService(...));
  // ...
}
```

### 状态管理策略

- **全局状态**：通过 `MultiProvider` 在 `app.dart` 中注入，包括 `UserProvider`、`ThemeProvider`、`DownloadLanguageProvider` 等。
- **页面级状态**：各页面使用 `ChangeNotifier`（ViewModel 模式）管理局部状态。
- **数据流**：BLE 数据通过 Stream → `DataPipeline` → `DataStorageService` → UI。

---

## 4. 模块说明 / Modules

### 4.1 蓝牙通讯模块

| 项目 | 内容 |
|------|------|
| **位置** | `lib/services/bluetooth/`, `lib/services/communication/` |
| **核心类** | `BluetoothHelper`（抽象）、`BluetoothCellHelper`（实现）、`MultiCommManager`、`CommunicationFactory` |
| **职责** | BLE 设备扫描、连接管理、特征值读写、多通道聚合 |
| **数据流** | BLE Characteristic → Stream\<ConnectionData\> → DataPipeline |
| **多平台** | flutter_blue_plus（Android/iOS）、flutter_blue_plus_windows（Windows）、flutter_blue_plus_ohos（OHOS）、universal_ble（统一 fallback） |

### 4.2 数据处理模块

| 项目 | 内容 |
|------|------|
| **位置** | `lib/services/data/` |
| **核心类** | `SimpleDataProcessor`、`DataPipeline`、`DataStorageService` |
| **职责** | 原始蓝牙字节流解析为 `ParsedData`、数据管线流水线处理、统计计算（min/max/avg）、按 `deviceGroupId` 分组存储 |
| **输入** | `ConnectionData`（原始字节） |
| **输出** | `ParsedData`（设备ID、数值、小数位数、时间戳） |

### 4.3 API 模块

| 项目 | 内容 |
|------|------|
| **位置** | `lib/services/api/` |
| **核心类** | `ApiClientHttp` |
| **职责** | HTTP 请求封装、Bearer Token 鉴权、JSON 序列化/反序列化、设备 ID 上报 |
| **服务端** | 默认 `http://meterhelper.cn`，可在 `AppConfig` 中修改 |

### 4.4 数据库模块

| 项目 | 内容 |
|------|------|
| **位置** | `lib/services/database/` |
| **核心类** | `AppDatabase`、各 DAO 类 |
| **职责** | SQLite CRUD、批量操作、事务管理 |
| **平台差异** | Android/iOS 使用 sqflite，Windows/Linux 使用 sqflite_common_ffi |
| **实体** | `DataCollectionRecordEntity`、`DataCollectionPacketEntity`、`DataInspectionRecordEntity`、`DataInspectionPointEntity`、`DataDeletedRecordEntity`、`RawDataCollectionRecordEntity`、`SyncLogEntity` |

### 4.5 数据同步模块

| 项目 | 内容 |
|------|------|
| **位置** | `lib/services/sync/sync_service.dart` |
| **职责** | 分批上传（50条/批，最多2次重试）、分页下载、删除记录同步、冲突解决、进度报告 |
| **依赖** | ApiClientHttp、AppDatabase |

### 4.6 文档导出模块

| 项目 | 内容 |
|------|------|
| **位置** | `lib/services/export/word_export_service.dart` |
| **职责** | 生成符合 OOXML 标准的 .docx 文件（ZIP + XML），包含巡检数据、照片（Base64）、签名栏 |
| **依赖** | archive 库用于 ZIP 打包 |

### 4.7 UI 展示模块

| 子模块 | 位置 | 职责 |
|--------|------|------|
| 扫描 | `lib/presentation/scan/` | BLE 扫描列表、Mock 设备切换 |
| 采集 | `lib/presentation/collection/` | 设备卡片（动画脉冲、图表）、精简模式 |
| 巡检 | `lib/presentation/inspection/` | 巡检创建、检测点配置、拍照、水印 |
| 报告 | `lib/presentation/report/` | 历史报告查询、详情、筛选 |
| 个人中心 | `lib/presentation/profile/` | 登录、设置、同步控制、彩蛋入口 |
| 通用 | `lib/presentation/common/` | 登录页、注册页 |
| 调试 | `lib/presentation/debug/` | 开发调试工具（隐藏入口，连续点击10次触发） |

### 4.8 全局配置 Provider 模块

| Provider | 位置 | 职责 |
|----------|------|------|
| `UserProvider` | `lib/config/user_provider.dart` | 用户认证状态（用户名、Token、登录状态） |
| `UserConfigProvider` | `lib/config/user_config_provider.dart` | 用户偏好（精简模式、设备数、巡检开关、语言、主题） |
| `ThemeProvider` | `lib/config/theme_provider.dart` | 主题切换 |
| `DownloadLanguageProvider` | `lib/config/download_language_provider.dart` | 多语言（加载 JSON 语言包） |
| `DownloadConfigProvider` | `lib/config/download_config_provider.dart` | 设备类型配置（设备列表、单位、物料） |
| `ConfigStorageProvider` | `lib/config/config_storage_provider.dart` | 配置持久化（SharedPreferences） |
| `RunningSectionProvider` | `lib/config/running_section_provider.dart` | 活跃巡检/会话状态 |

---

## 5. 数据模型与持久化 / Data Model & Persistence

### 数据库

- **类型**：SQLite
- **库**：sqflite（移动端）/ sqflite_common_ffi（桌面端）
- **入口**：`lib/services/database/app_database.dart`

### 核心实体

所有实体继承自 `BaseEntity`，包含 `uid`（UUID）、`createdAt`、`updatedAt`、`userCode`、`syncStatus` 等公共字段。

| 实体 | 表 | 说明 |
|------|----|------|
| `DataCollectionRecordEntity` | collection_records | 采集会话（设备、开始/结束时间） |
| `DataCollectionPacketEntity` | collection_packets | 单次采集数据包（数值、时间戳） |
| `DataInspectionRecordEntity` | inspection_records | 巡检任务（名称、人员、时间、位置、照片Base64） |
| `DataInspectionPointEntity` | inspection_points | 巡检检测点（测量点名称、数值） |
| `DataDeletedRecordEntity` | deleted_records | 已删除记录（用于同步时通知服务端） |
| `RawDataCollectionRecordEntity` | raw_collection_records | 精简模式原始数据 |
| `SyncLogEntity` | sync_logs | 同步历史与错误日志 |

### 业务模型

| 模型 | 位置 | 说明 |
|------|------|------|
| `ParsedData` | `lib/data/models/` | 解析后的传感器读数（设备ID、数值、小数位数、时间戳） |
| `ConnectionData` | `lib/services/communication/` | BLE 原始连接数据 |
| `DeviceType` | `lib/data/models/` | 设备类型枚举 |

### 键值存储

使用 `SharedPreferences` 存储：
- 服务器地址（`url_server`）
- 用户偏好设置（精简模式、主题、语言等）
- 配置版本号

---

## 6. 核心业务流程 / Core Flows

### 流程一：BLE 设备连接与数据采集

```
用户触发扫描
    ↓
BluetoothCellHelper.startScan()
    ↓
扫描结果列表呈现在 ScanPage
    ↓
用户点击设备 → BluetoothCellHelper.connect(deviceId)
    ↓
连接成功 → 订阅 BLE Characteristic Notify
    ↓
原始字节流 → MultiCommManager → Stream<ConnectionData>
    ↓
SimpleDataProcessor.parse(raw) → ParsedData
    ↓
DataStorageService.store(parsedData)
    ↓
CollectionPage UI 通过 ChangeNotifier 刷新显示
```

### 流程二：数据同步（上传）

```
用户点击"上传" → SyncService.uploadAll()
    ↓
AppDatabase.getUnsyncedRecords(limit: 50)
    ↓
ApiClientHttp.post("/api/upload", records)
  ├─ 成功 → 标记 syncStatus = synced
  └─ 失败 → retry (最多2次) → 记录 SyncLog
    ↓
循环直到无未同步数据
    ↓
SyncService.progress → UI 进度更新
```

### 流程三：巡检任务创建与导出

```
用户在 InspectionPage 点击"新建巡检"
    ↓
填写基本信息（名称/人员/时间/位置）
    ↓
选择检测点位 → 创建 DataInspectionPointEntity[]
    ↓
开始巡检 → BLE 数据实时关联到检测点
    ↓
用户拍照 → Base64 编码保存到 InspectionRecord
    ↓
结束巡检 → 保存 DataInspectionRecordEntity 至 SQLite
    ↓
报告页面 → WordExportService.exportInspection(record)
    ↓
生成 OOXML .docx (ZIP + XML + 图片)
    ↓
share_plus / open_filex 分享或打开文件
```

---

## 7. 配置与环境 / Configuration & Environments

### 配置文件清单

| 文件 | 位置 | 说明 |
|------|------|------|
| `app_config.dart` | `lib/config/` | 服务器地址（默认 `http://meterhelper.cn`），可通过 SharedPreferences 动态修改 |
| `config_zh_CN.json` | `assets/config/` | 中文设备配置（设备类型、单位、物料编码） |
| `config_en_US.json` | `assets/config/` | 英文设备配置 |
| `zh_CN.json` | `assets/languages/` | 中文 UI 翻译 |
| `en_US.json` | `assets/languages/` | 英文 UI 翻译 |
| `pubspec.yaml` | 项目根目录 | 依赖声明、版本号（1.0.8+8） |
| `key.properties` | `android/` | 签名密钥配置（gitignore 排除） |
| `analysis_options.yaml` | 项目根目录 | Dart 静态分析规则 |

### 设备配置 JSON 结构

```json
{
  "VerifyTag": "LTConfig",
  "Name": "English",
  "Code": "en_US",
  "Version": "1.0.0",
  "ListDevices": [
    {
      "DevName": "Engine Tachometer",
      "Code": 1,
      "UnitLst": [
        { "Code": 113, "Name": "RPM", "Material": "21:42, Max hold" }
      ]
    }
  ]
}
```

### 环境差异

| 环境 | 服务器 | 说明 |
|------|--------|------|
| 生产 | `http://meterhelper.cn` | 默认服务器地址 |
| 开发 | `http://localhost:37297` 或自定义 | 可在 AppConfig 代码中切换或运行时修改 |

---

## 8. 日志与错误处理 / Logging & Error Handling

### 日志方案

- **库**：`lib/core/utils/log.dart`（自研结构化日志）+ `logger` 包
- **级别**：debug / info / warn / error
- **输出**：控制台（debugPrint），生产环境可对接远程日志

### 全局错误捕获

在 `lib/main.dart` 中配置三层错误捕获：

```dart
void main() {
  runZonedGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();

    // 1. Flutter framework 错误
    FlutterError.onError = (details) { /* 记录日志 */ };

    // 2. Platform 级别错误
    PlatformDispatcher.instance.onError = (error, stack) { /* 记录日志 */ return true; };

    runApp(AppInitializer());
  }, (error, stack) {
    // 3. Zone 内未捕获异常
    /* 记录日志 */
  });
}
```

### 错误处理工具

`lib/core/utils/error_handler.dart` 提供：
- `safeExecute()` — 安全执行包装器，捕获异常并返回默认值
- 用户友好的错误消息转换
- UI Snackbar/Dialog 错误提示

### 初始化失败

如 DI 或数据库初始化失败，`AppInitializer` 会捕获异常并显示 `ErrorApp`（`lib/error_app.dart`）提供重试入口。

---

## 9. 扩展与定制 / Extension & Customization

### 新增功能模块的步骤

1. **定义数据实体**：在 `lib/data/entity/` 新增继承 `BaseEntity` 的实体类。
2. **创建 DAO**：在 `lib/services/database/` 新增数据访问对象。
3. **实现 Service**：在 `lib/services/` 下新建目录，实现业务逻辑。
4. **注册 DI**：在 `lib/core/di/injection.dart` 中注册新的服务。
5. **创建 UI**：在 `lib/presentation/` 下新建目录，创建页面和 ViewModel。
6. **注册导航**：在 `lib/presentation/home_page.dart` 中添加 Tab 或页面路由。

### 新增设备类型

1. 在 `assets/config/config_zh_CN.json` 和 `config_en_US.json` 中添加新设备定义（DevName, Code, UnitLst）。
2. 如新设备有特殊数据协议，在 `lib/services/data/simple_data_processor.dart` 中扩展解析逻辑。

### 新增语言

1. 在 `assets/languages/` 下创建新的语言 JSON 文件（如 `ja_JP.json`）。
2. 在 `assets/config/` 下创建对应设备配置文件。
3. 在 `DownloadLanguageProvider` 中注册新语言选项。

### 编码约定

- 每次代码修改需添加注释：`// 修改时间：YYYY-MM-DD  修改原因：简短说明`
- 静态分析使用：`flutter analyze --no-pub`
- 代码风格遵循 `analysis_options.yaml` 中的 lint 规则

---

## 10. 构建与部署 / Build & Deployment

### 本地开发

```bash
# 安装依赖
flutter pub get

# 运行调试版本
flutter run                    # 连接的设备
flutter run -d windows         # Windows 桌面
flutter run -d chrome          # Web（如启用）

# 代码生成（DI、JSON序列化等）
dart run build_runner build --delete-conflicting-outputs
```

### 构建 Release

```bash
# Android APK
flutter build apk --release
# 输出: build/app/outputs/flutter-apk/app-release.apk

# Android App Bundle
flutter build appbundle --release

# iOS
flutter build ipa --release

# Windows
flutter build windows --release

# macOS
flutter build macos --release
```

### Android 签名

项目使用 `android/key.properties`（gitignore 排除）配置签名信息，`android/app/build.gradle.kts` 自动加载：

```properties
keyAlias=sign
keyPassword=<密码>
storeFile=<JKS文件路径>
storePassword=<密码>
```

工具脚本 `tools/agc_prepare_signing.ps1` 可辅助生成签名文件并打包上传至华为 AGC。

### 发布渠道

| 平台 | 渠道 |
|------|------|
| Android | 华为 AppGallery Connect (AGC) |
| HarmonyOS | 华为 AppGallery Connect |
| iOS | Apple App Store (TestFlight → App Store) |

### 静态分析

```bash
flutter analyze --no-pub
```

> 注意：由于 `pubspec.lock` 可能存在平台兼容性问题，使用 `--no-pub` 跳过依赖检查。
