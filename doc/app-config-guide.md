# SolutionLTControl — 各平台 App 基本信息配置指南

> 修改时间：2026-04-07  修改原因：新增各平台 App 图标、名称、版本号、包名等基本信息的配置路径文档

---

## 一、当前基本信息汇总

| 属性 | 值 |
|------|-----|
| 应用名称 | `Meter Helper` |
| Android 包名 | `cn.meterhelper.solutionltcontrol` |
| iOS Bundle ID | `cn.meterhelper.solutionltcontrol` |
| HarmonyOS Bundle Name | `cn.meterhelper.solutionltcontrolohos` |
| 版本名 | `1.0.9` |
| 版本号（Build） | `9` |

---

## 二、版本号配置

版本号统一在 Flutter 项目根配置，各平台自动读取：

**文件**：`solutionltcontrol/pubspec.yaml`
```yaml
version: 1.0.9+9   # 格式：版本名+版本号（Build Number）
```

各平台通过 `local.properties` / `build-profile.json5` 中的 `flutter.versionName` 和 `flutter.versionCode` 覆盖。

---

## 三、Android 平台

### 3.1 应用名称

**文件**：`solutionltcontrol/android/app/src/main/AndroidManifest.xml`
```xml
<application
    android:label="Meter Helper"    <!-- 修改这里 -->
    android:icon="@mipmap/ic_launcher2">
```

### 3.2 应用图标

图标文件为 `ic_launcher2.png`（注意是 `ic_launcher2`，不是 `ic_launcher`）：

| 目录 | 尺寸 | 用途 |
|------|------|------|
| `android/app/src/main/res/mipmap-mdpi/ic_launcher2.png` | 48×48 | 低密度屏幕 |
| `android/app/src/main/res/mipmap-hdpi/ic_launcher2.png` | 72×72 | 中高密度屏幕 |
| `android/app/src/main/res/mipmap-xhdpi/ic_launcher2.png` | 96×96 | 高密度屏幕 |
| `android/app/src/main/res/mipmap-xxhdpi/ic_launcher2.png` | 144×144 | 超高密度屏幕 |
| `android/app/src/main/res/mipmap-xxxhdpi/ic_launcher2.png` | 192×192 | 超超高密度屏幕 |

> 推荐从 1024×1024 原图用工具自动生成所有尺寸。可用工具：
> - VS Code 插件：**Flutter Launcher Icons**
> - 在线工具：https://icon.kitchen

**使用 flutter_launcher_icons 自动生成（推荐）**：
```yaml
# 在 pubspec.yaml 中添加：
dev_dependencies:
  flutter_launcher_icons: ^0.13.0

flutter_launcher_icons:
  android: "ic_launcher2"
  image_path: "assets/icon/icon.png"   # 原始 1024x1024 图标
```
```bash
dart run flutter_launcher_icons
```

### 3.3 启动页

**文件**：`android/app/src/main/res/drawable/launch_background.xml`

可在此 XML 中配置启动画面背景色或图片。

### 3.4 包名（Application ID）

**文件**：`android/app/build.gradle.kts`
```kotlin
defaultConfig {
    applicationId = "cn.meterhelper.solutionltcontrol"   // 修改这里
}
```

---

## 四、iOS 平台

### 4.1 应用名称

**文件**：`solutionltcontrol/ios/Runner/Info.plist`
```xml
<key>CFBundleDisplayName</key>
<string>Meter Helper</string>    <!-- 修改这里（桌面显示名） -->

<key>CFBundleName</key>
<string>Meter Helper</string>    <!-- 修改这里（App 内部名称） -->
```

### 4.2 应用图标

目录：`solutionltcontrol/ios/Runner/Assets.xcassets/AppIcon.appiconset/`

| 文件名 | 实际尺寸 | 用途 |
|--------|---------|------|
| `Icon-App-1024x1024@1x.png` | 1024×1024 | App Store 展示图 |
| `Icon-App-20x20@1x.png` | 20×20 | 通知图标 |
| `Icon-App-20x20@2x.png` | 40×40 | 通知图标 @2x |
| `Icon-App-20x20@3x.png` | 60×60 | 通知图标 @3x |
| `Icon-App-29x29@1x/2x/3x.png` | 29/58/87 | 设置图标 |
| `Icon-App-40x40@1x/2x/3x.png` | 40/80/120 | Spotlight/聚焦搜索 |
| `Icon-App-60x60@2x.png` | 120×120 | iPhone 主屏 |
| `Icon-App-60x60@3x.png` | 180×180 | iPhone 主屏（Retina） |
| `Icon-App-76x76@1x/2x.png` | 76/152 | iPad 主屏 |
| `Icon-App-83.5x83.5@2x.png` | 167×167 | iPad Pro 主屏 |

> 推荐使用 **flutter_launcher_icons** 或 Xcode 的 App Icons 功能自动生成所有尺寸。

**使用 flutter_launcher_icons 生成 iOS 图标**：
```yaml
flutter_launcher_icons:
  ios: true
  image_path: "assets/icon/icon.png"   # 原始 1024x1024 图标
```

### 4.3 Bundle Identifier（包名）

**文件**：`ios/Runner.xcodeproj/project.pbxproj`  
或通过 Xcode → Target → Signing & Capabilities → Bundle Identifier 修改：

```
cn.meterhelper.solutionltcontrol
```

### 4.4 启动页

**文件**：`ios/Runner/Assets.xcassets/LaunchImage.imageset/`

或通过 Xcode 打开 `ios/Runner.xcworkspace` → LaunchScreen.storyboard 修改。

---

## 五、HarmonyOS 平台

### 5.1 应用名称

**主文件（全局）**：`solutionltcontrol/ohos/AppScope/resources/base/element/string.json`
```json
{
  "string": [
    {
      "name": "app_name",
      "value": "Meter Helper"    // 修改这里（全局应用名称）
    }
  ]
}
```

**中文资源（桌面显示）**：`ohos/entry/src/main/resources/zh_CN/element/string.json`
```json
{
  "name": "EntryAbility_label",
  "value": "Meter Helper"    // 修改这里（桌面图标下方文字）
}
```

**英文资源**：`ohos/entry/src/main/resources/en_US/element/string.json`（同上，修改对应值）

### 5.2 应用图标

HarmonyOS 有两个图标入口：

| 文件 | 尺寸 | 用途 |
|------|------|------|
| `ohos/AppScope/resources/base/media/app_icon.png` | 48×48（最小）建议 1024×1024 | 应用列表/桌面图标 |
| `ohos/entry/src/main/resources/base/media/icon.png` | 建议 1024×1024 | Ability 图标 |

> **推荐**：将两个文件都替换为同一张高清图，HarmonyOS 会自动缩放。

**注意**：`icon.png` 同时需要替换 `ohosTest` 目录下的图标（仅影响测试版）：
```
ohos/entry/src/ohosTest/resources/base/media/icon.png
```

### 5.3 Bundle Name（包名）

**文件**：`ohos/AppScope/app.json5`
```json5
{
  "app": {
    "bundleName": "cn.meterhelper.solutionltcontrolohos",   // 修改这里
    "versionCode": 1000004,
    "versionName": "1.0.7(7)"
  }
}
```

> ⚠️ `versionCode` 和 `versionName` 会被 `local.properties` 中的 Flutter 配置覆盖，无需手动修改。

### 5.4 启动图

HarmonyOS 暂无独立的启动图配置，Flutter 默认使用白屏过渡。如需自定义，参考 DevEco Studio 的 AbilityStage 配置。

---

## 六、快速替换图标建议（三平台统一操作）

1. 准备一张 **1024×1024 PNG 格式**的图标（无透明背景，iOS 不支持 alpha 通道）
2. 添加到项目：`solutionltcontrol/assets/icon/icon.png`
3. 使用 `flutter_launcher_icons` 包一键生成所有平台图标：

```yaml
# pubspec.yaml 中添加
dev_dependencies:
  flutter_launcher_icons: ^0.13.0

flutter_launcher_icons:
  android: "ic_launcher2"
  ios: true
  image_path: "assets/icon/icon.png"
  min_sdk_android: 21
```

```bash
dart run flutter_launcher_icons
```

4. HarmonyOS 图标需要**手动替换**以下两个文件：
   - `ohos/AppScope/resources/base/media/app_icon.png`
   - `ohos/entry/src/main/resources/base/media/icon.png`

---

## 七、快速替换应用名称（三平台统一）

| 平台 | 文件路径 | 字段 |
|------|---------|------|
| Android | `android/app/src/main/AndroidManifest.xml` | `android:label` |
| iOS | `ios/Runner/Info.plist` | `CFBundleDisplayName` |
| HarmonyOS（全局） | `ohos/AppScope/resources/base/element/string.json` | `app_name` |
| HarmonyOS（桌面） | `ohos/entry/src/main/resources/zh_CN/element/string.json` | `EntryAbility_label` |
