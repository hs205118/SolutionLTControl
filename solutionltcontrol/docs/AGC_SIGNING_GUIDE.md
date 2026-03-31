# AppGallery Connect 签名密钥上传指南

> 适用应用：SolutionLTControl  
> 发布平台：华为 AppGallery Connect（AGC）  
> 最后更新：2026-03-31

---

## 目录

1. [背景说明](#1-背景说明)
2. [前置条件](#2-前置条件)
3. [步骤一：生成签名密钥包（sign.zip）](#3-步骤一生成签名密钥包-signzip)
4. [步骤二（可选）：生成上传密钥证书（upload_certificate.pem）](#4-步骤二可选生成上传密钥证书-upload_certificatepem)
5. [使用自动化脚本一键生成](#5-使用自动化脚本一键生成)
6. [上传至 AppGallery Connect](#6-上传至-appgallery-connect)
7. [密钥管理注意事项](#7-密钥管理注意事项)
8. [常见问题](#8-常见问题)

---

## 1. 背景说明

华为 AppGallery Connect 支持两种密钥管理模式：

| 模式 | 说明 |
|------|------|
| **AGC 托管**（推荐） | 开发者上传签名密钥，AGC 负责对最终分发包签名，无需开发者本地每次签名 |
| **开发者自签名** | 开发者自行对 APK/App 包签名后上传 |

本文档描述 **AGC 托管模式**。在此模式下：

- **签名密钥（sign-keystore.jks）**：用于最终分发给用户的安装包签名，AGC 保管且代为签名。
- **上传密钥（upload-keystore.jks，可选）**：用于开发者上传安装包时的身份校验，如不单独设置则与签名密钥相同。

---

## 2. 前置条件

| 依赖 | 说明 |
|------|------|
| JDK 8+ | 需要 `java` 和 `keytool` 命令，并已加入系统 `PATH` |
| `pepk.jar` | Google 提供的密钥加密工具，用于安全打包 JKS 密钥 |
| 签名 JKS 文件 | 应用的签名密钥文件（本项目为 `sign-keystore.jks`） |
| AGC 开发者账号 | 已注册并创建应用 |

### 获取 pepk.jar

> `pepk.jar` 由 Google 提供，原用于 Google Play 密钥托管，华为 AGC 复用了相同的加密机制。

通过以下途径获取：
- 登录 [Google Play Console](https://play.google.com/console) → 应用 → 版本 → 应用完整性 → 页面底部可下载 `pepk.jar`
- 或通过内部渠道、合法授权的第三方途径获取

---

## 3. 步骤一：生成签名密钥包（sign.zip）

此步骤将 JKS 签名密钥文件加密打包为 `sign.zip`，用于上传给 AGC 保管。

### 3.1 手动操作

```bash
# 进入 JDK bin 目录（或确保 java 在 PATH 中）
cd C:\Program Files\Java\jdk-xx\bin

# 将 sign-keystore.jks 和 pepk.jar 复制到此目录，然后运行：
java -jar pepk.jar \
  --keystore sign-keystore.jks \
  --alias sign \
  --output=sign.zip \
  --encryptionkey=034200041E224EE22B45D19B23DB91BA9F52DE0A06513E03A5821409B34976FDEED6E0A47DBA48CC249DD93734A6C5D9A0F43461F9E140F278A5D2860846C2CF5D2C3C02 \
  --include-cert
```

**参数说明：**

| 参数 | 说明 |
|------|------|
| `--keystore` | 签名密钥的 JKS 文件路径 |
| `--alias` | JKS 中密钥的别名（与 `key.properties` 中的 `keyAlias` 一致） |
| `--output` | 输出的加密 ZIP 包路径 |
| `--encryptionkey` | AGC 固定公钥，**请勿修改** |
| `--include-cert` | 将证书一并打包，AGC 需要此信息 |

运行时会提示输入 **storePassword**（密钥库密码）和 **keyPassword**（密钥密码）。

成功后在当前目录生成 **`sign.zip`**。

---

## 4. 步骤二（可选）：生成上传密钥证书（upload_certificate.pem）

如果您希望使用与签名密钥**不同**的密钥来验证包上传身份，需要额外生成上传密钥证书。

> **如不执行本步骤**，AGC 将直接使用步骤一的签名密钥同时作为上传密钥，这对大多数应用完全够用。

### 4.1 准备上传密钥的 JKS 文件

使用 `keytool` 生成新的 JKS 文件（如已有，跳过此步）：

```bash
keytool -genkey -v \
  -keystore upload-keystore.jks \
  -alias upload \
  -keyalg RSA \
  -keysize 2048 \
  -validity 10000
```

### 4.2 导出上传密钥证书

```bash
keytool -export -rfc \
  -keystore upload-keystore.jks \
  -alias upload \
  -file upload_certificate.pem
```

**参数说明：**

| 参数 | 说明 |
|------|------|
| `-export` | 导出证书 |
| `-rfc` | 以 PEM（Base64）格式输出 |
| `-keystore` | 上传密钥 JKS 文件路径 |
| `-alias` | JKS 中密钥的别名 |
| `-file` | 输出的 PEM 证书路径 |

运行时会提示输入 **storePassword**。

成功后在当前目录生成 **`upload_certificate.pem`**。

---

## 5. 使用自动化脚本一键生成

本项目提供了 PowerShell 脚本 `tools/agc_prepare_signing.ps1`，可自动执行上述两个步骤。

### 5.1 仅生成签名密钥包（不单独设置上传密钥）

```powershell
cd <项目根目录>

.\tools\agc_prepare_signing.ps1 `
  -KeystoreFile    ".\sign-keystore.jks" `
  -KeystoreAlias   "sign" `
  -PepkJar         ".\pepk.jar"
# 运行后会提示输入 keyPassword 和 storePassword
```

### 5.2 同时生成签名密钥包和上传密钥证书

```powershell
.\tools\agc_prepare_signing.ps1 `
  -KeystoreFile       ".\sign-keystore.jks" `
  -KeystoreAlias      "sign" `
  -PepkJar            ".\pepk.jar" `
  -UploadKeystoreFile ".\upload-keystore.jks" `
  -UploadAlias        "upload"
```

### 5.3 脚本参数一览

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `-KeystoreFile` | `.\sign-keystore.jks` | 签名 JKS 路径 |
| `-KeystoreAlias` | `sign` | 签名密钥别名 |
| `-KeystorePassword` | *(运行时输入)* | 密钥密码 |
| `-StorePassword` | *(运行时输入)* | 密钥库密码 |
| `-OutputZip` | `.\sign.zip` | 输出 ZIP 路径 |
| `-UploadKeystoreFile` | *(为空则跳过步骤二)* | 上传密钥 JKS 路径 |
| `-UploadAlias` | `upload` | 上传密钥别名 |
| `-UploadCertOutput` | `.\upload_certificate.pem` | 输出 PEM 路径 |
| `-PepkJar` | `.\pepk.jar` | pepk.jar 路径 |

---

## 6. 上传至 AppGallery Connect

1. 登录 [AppGallery Connect 控制台](https://developer.huawei.com/consumer/cn/service/josp/agc/index.html)
2. 进入目标应用 → **分发** → **版本管理**（或 **应用包**）
3. 点击 **应用签名** → **上传签名密钥**
4. 上传 `sign.zip`（步骤一生成的文件）
5. （可选）若使用独立上传密钥，在 **上传密钥** 区域上传 `upload_certificate.pem`
6. 确认并保存

---

## 7. 密钥管理注意事项

> **签名密钥一旦上传并绑定，无法更换，请务必备份！**

- `sign-keystore.jks` 及其密码（`keyAlias`、`keyPassword`、`storePassword`）是应用的唯一身份标识，丢失后将**无法更新**已发布的应用。
- 密钥文件**不应提交到 Git**（项目中 `key.properties` 已通过 `.gitignore` 排除）。
- 建议将 JKS 文件和 `key.properties` 使用密码管理工具（如 KeePass、1Password）或加密的安全存储进行备份。
- `sign.zip` 和 `upload_certificate.pem` 上传后无需再次操作，除非迁移账号或更换上传密钥。

---

## 8. 常见问题

### Q：运行 pepk.jar 报 `Alias not found`？
**A：** 请确认 `--alias` 参数与 JKS 文件中的密钥别名完全一致（区分大小写）。可用以下命令列出所有别名：
```bash
keytool -list -keystore sign-keystore.jks
```

### Q：`java -jar pepk.jar` 报 `Error: Unable to access jarfile`？
**A：** `pepk.jar` 不在当前目录，请通过 `-PepkJar` 参数指定正确路径，或将文件复制到当前目录后重试。

### Q：AGC 提示 sign.zip 格式错误？
**A：** 请确认使用了命令中固定的 `--encryptionkey`，且 `--include-cert` 参数已添加。

### Q：本项目的 `keyAlias` 等信息在哪里？
**A：** 存放在 `android/key.properties`（该文件未提交到版本库），格式如下：
```properties
keyAlias=sign
keyPassword=<你的密钥密码>
storeFile=<JKS文件的绝对路径或相对路径>
storePassword=<你的密钥库密码>
```
