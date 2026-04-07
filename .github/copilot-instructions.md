# SolutionLTControl — Copilot 项目指南

## 项目概述

**SolutionLTControl** 是一套完整的物联网/仪表控制解决方案，包含：

| 模块 | 技术 | 说明 |
|------|------|------|
| `solutionltcontrol/` | Flutter 3.27.5-ohos-1.0.3 | 多平台客户端（Android / iOS / HarmonyOS / Windows） |
| `LTControlServer/` | .NET Framework 4.8 / ASP.NET MVC + WebAPI | 后端服务，REST API + WebSocket |
| `SolutionLTControlHelp/` | 文档站点 | 使用帮助文档 |

**包名**: `cn.meterhelper.solutionltcontrol`  
**版本**: `1.0.9+9`  
**Gitee仓库**: https://gitee.com/hs205118/solution-ltcontrol

---

## 代码仓库操作

### 从 Gitee 同步（拉取最新代码）
```bash
cd /Volumes/E/Project/SolutionLTControl
git pull origin master
```

### 提交并推送到 Gitee
每次修改后执行：
```bash
cd /Volumes/E/Project/SolutionLTControl
git add .
git commit -m "描述修改内容"
git push origin master
```

### 首次克隆
```bash
git clone https://gitee.com/hs205118/solution-ltcontrol.git /Volumes/E/Project/SolutionLTControl
```

---

## Flutter 客户端 (`solutionltcontrol/`)

### 环境要求
- Flutter: `3.27.5-ohos-1.0.3`（OpenHarmony专用Fork）
  - Flutter SDK路径: `/Volumes/D/FlutterSDK/flutter_src/flutter_flutter`
- Dart SDK: `>=3.6.2 <4.0.0`
- Android SDK: `/Users/hansen/Library/Android/sdk`
- HarmonyOS SDK: `/Volumes/D/HarmonyOS/command-line-tools/sdk`
- Xcode 26.2+（iOS编译）

### 主要依赖
- 状态管理：`flutter_bloc` + `provider` + `injectable`
- 网络：`dio` + `web_socket_channel`
- 蓝牙：`flutter_blue_plus`（Android/iOS）、`flutter_blue_plus_ohos`（鸿蒙，本地路径）、`flutter_blue_plus_windows`
- 数据库：`sqflite` + `sqflite_common_ffi`
- 图表：`fl_chart` + `syncfusion_flutter_charts`

### ⚠️ 重要配置说明

#### `dependency_overrides` 中的 win32 版本
必须固定为 `win32: 5.9.0`（不能使用 `^5.9.0`），因为 win32 ≥ 5.13.0 要求 Dart ≥ 3.7，与当前 OpenHarmony Flutter SDK（最高支持 Dart 3.6）不兼容。

#### Android 签名（`android/key.properties`）
```
keyAlias=sign
keyPassword=meterhelper.cn.pwd
storeFile=/Volumes/E/Project/SolutionLTControl/solutionltcontrol/tools/sign-keystore.jks
storePassword=meterhelper.cn.pwd
```

#### Android local.properties（macOS路径）
```
sdk.dir=/Users/hansen/Library/Android/sdk
flutter.sdk=/Volumes/D/FlutterSDK/flutter_src/flutter_flutter
```

#### HarmonyOS 签名（`ohos/build-profile.json5`）
签名密钥位于：`ohos/keys/cn.meterhelper/`
- `cn.meterhelper.p12` — 签名证书
- `Meter HelperRelease.p7b` — Profile文件
- `cn.meterhelper.cer` — 数字证书

---

## 各平台编译命令

### 安装Flutter依赖（首次或pubspec变更后）
```bash
cd /Volumes/E/Project/SolutionLTControl/solutionltcontrol
flutter pub get
```

### Android（APK）
```bash
cd /Volumes/E/Project/SolutionLTControl/solutionltcontrol
flutter build apk --release
# 输出: build/app/outputs/flutter-apk/app-release.apk
```

### Android（App Bundle）
```bash
flutter build appbundle --release
```

### iOS
```bash
# 安装CocoaPods依赖（首次或Podfile变更后）
cd /Volumes/E/Project/SolutionLTControl/solutionltcontrol/ios
pod install

# 编译（无代码签名，用于验证）
cd /Volumes/E/Project/SolutionLTControl/solutionltcontrol
flutter build ios --release --no-codesign
# 输出: build/ios/iphoneos/Runner.app

# 编译带签名（需配置Xcode证书）
flutter build ipa --release
```

### HarmonyOS（HAP）
```bash
# 安装ohpm依赖（首次或oh-package.json5变更后）
cd /Volumes/E/Project/SolutionLTControl/solutionltcontrol/ohos
ohpm install

# 编译HAP
cd /Volumes/E/Project/SolutionLTControl/solutionltcontrol
flutter build hap
# 输出: build/ohos/hap/entry-default-signed.hap
```

### HarmonyOS（App）
```bash
flutter build app
```

---

## 服务端 (`LTControlServer/`)

**技术栈**: .NET Framework 4.8 + ASP.NET MVC 5 + WebAPI  
**解决方案文件**: `LTControlServer/LTControlServer.sln`

| 项目 | 说明 |
|------|------|
| `LTControlServer.Web` | MVC Web前端 |
| `LTControlServer.WebApi` | REST API + WebSocket接口 |
| `LTControlServer.Core` | 核心业务逻辑 |
| `LTControlServer.Data` | 数据访问层 |
| `LTControlServer.Entity` | 实体模型 |
| `LTControlServer.Service` | 服务层 |

---

## 文件结构说明

```
SolutionLTControl/
├── .github/
│   └── copilot-instructions.md    # 本文件
├── LTControlServer/               # .NET服务端
├── SolutionLTControlHelp/         # 帮助文档
├── doc/                           # 开发文档
└── solutionltcontrol/             # Flutter客户端
    ├── android/                   # Android平台代码
    │   ├── key.properties         # Android签名配置（不提交密码到git）
    │   └── local.properties       # 本地SDK路径配置（不提交到git）
    ├── ios/                       # iOS平台代码
    ├── ohos/                      # HarmonyOS平台代码
    │   ├── build-profile.json5    # 鸿蒙编译配置（含签名）
    │   ├── keys/cn.meterhelper/   # 鸿蒙签名密钥
    │   └── local.properties       # 本地SDK路径配置（不提交到git）
    ├── flutter_blue_plus_ohos_local/  # 鸿蒙BLE本地补丁（修复scanCallback异常）
    ├── lib/                       # Flutter主代码
    ├── tools/                     # 工具文件（含Android签名jks）
    └── pubspec.yaml               # Flutter依赖配置
```

---

## .gitignore 注意事项

以下文件被 git 忽略，需本地手动配置：
- `android/local.properties` — Android SDK本地路径
- `ohos/local.properties` — HarmonyOS SDK本地路径
- `ohos/node_modules/` — Node依赖
- `ohos/oh_modules/` — ohpm依赖（运行 `ohpm install` 生成）
- `ohos/**/build/` — 编译产物
- `ohos/.hvigor/` — Hvigor工具缓存

## 参考目录

SVN历史版本（含可用的鸿蒙编译环境）：  
`/Volumes/E/Project/SolutionLTControl_SVN/`
