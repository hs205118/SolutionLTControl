# ============================================================
# AGC (AppGallery Connect) 签名密钥准备脚本
# 修改时间：2026-03-31  修改原因：辅助生成上传至华为AGC所需的签名密钥包和上传密钥证书
# ============================================================
#
# 使用方式：
#   1. 将本脚本与 sign-keystore.jks（或其他签名文件）放在同一工作目录运行，
#      或通过参数 -KeystoreFile 指定完整路径。
#   2. 如已有独立上传密钥（upload-keystore.jks），通过参数 -UploadKeystoreFile 指定。
#      若不提供，步骤二将跳过，AGC 将使用签名密钥作为上传密钥。
#   3. pepk.jar 须事先放置在 -PepkJar 指定路径（默认同目录）。
#
# 示例（使用默认值，在脚本目录运行）：
#   .\agc_prepare_signing.ps1 -KeystoreAlias "sign" -KeystorePassword "yourpass" -StorePassword "yourpass"
#
# 参数说明：
#   -KeystoreFile       签名 JKS 文件路径（默认：.\sign-keystore.jks）
#   -KeystoreAlias      JKS 中密钥的别名（默认：sign）
#   -KeystorePassword   密钥密码（keyPassword）
#   -StorePassword      密钥库密码（storePassword）
#   -OutputZip          步骤一输出的 ZIP 包路径（默认：.\sign.zip）
#   -UploadKeystoreFile （可选）上传密钥 JKS 路径，不提供则跳过步骤二
#   -UploadAlias        上传密钥别名（默认：upload）
#   -UploadCertOutput   步骤二输出的 PEM 证书路径（默认：.\upload_certificate.pem）
#   -PepkJar            pepk.jar 路径（默认：.\pepk.jar）
# ============================================================

param(
    [string]$KeystoreFile       = ".\sign-keystore.jks",
    [string]$KeystoreAlias      = "sign",
    [string]$KeystorePassword   = "",
    [string]$StorePassword      = "",
    [string]$OutputZip          = ".\sign.zip",
    [string]$UploadKeystoreFile = "",
    [string]$UploadAlias        = "upload",
    [string]$UploadCertOutput   = ".\upload_certificate.pem",
    [string]$PepkJar            = ".\pepk.jar"
)

# AGC 固定公钥（请勿修改）
$AGC_ENCRYPTION_KEY = "034200041E224EE22B45D19B23DB91BA9F52DE0A06513E03A5821409B34976FDEED6E0A47DBA48CC249DD93734A6C5D9A0F43461F9E140F278A5D2860846C2CF5D2C3C02"

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Step([string]$msg) {
    Write-Host "`n>>> $msg" -ForegroundColor Cyan
}

function Assert-FileExists([string]$path, [string]$name) {
    if (-not (Test-Path $path)) {
        Write-Host "[错误] 找不到文件：$path ($name)" -ForegroundColor Red
        exit 1
    }
}

# ---- 检查 Java 环境 ----
Write-Step "检查 Java 运行环境"
try {
    $javaVersion = & java -version 2>&1 | Select-Object -First 1
    Write-Host "Java 版本：$javaVersion" -ForegroundColor Green
} catch {
    Write-Host "[错误] 未找到 java 命令，请先安装 JDK 并将 bin 目录加入 PATH。" -ForegroundColor Red
    exit 1
}

# ---- 步骤一：生成 sign.zip ----
Write-Step "步骤一：使用 pepk.jar 打包并加密签名密钥"

Assert-FileExists $PepkJar "pepk.jar"
Assert-FileExists $KeystoreFile "签名 JKS 文件"

if ([string]::IsNullOrWhiteSpace($KeystorePassword)) {
    $kpSecure = Read-Host "请输入 keyPassword（密钥密码）" -AsSecureString
    $KeystorePassword = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
        [Runtime.InteropServices.Marshal]::SecureStringToBSTR($kpSecure))
}
if ([string]::IsNullOrWhiteSpace($StorePassword)) {
    $spSecure = Read-Host "请输入 storePassword（密钥库密码）" -AsSecureString
    $StorePassword = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
        [Runtime.InteropServices.Marshal]::SecureStringToBSTR($spSecure))
}

$pepkArgs = @(
    "-jar", $PepkJar,
    "--keystore", $KeystoreFile,
    "--alias", $KeystoreAlias,
    "--keypass", $KeystorePassword,
    "--storepass", $StorePassword,
    "--output", $OutputZip,
    "--encryptionkey", $AGC_ENCRYPTION_KEY,
    "--include-cert"
)

Write-Host "运行：java $($pepkArgs -join ' ')" -ForegroundColor DarkGray
& java @pepkArgs
if ($LASTEXITCODE -ne 0) {
    Write-Host "[错误] pepk.jar 执行失败，请检查密钥文件和密码是否正确。" -ForegroundColor Red
    exit 1
}

Write-Host "[成功] 已生成：$OutputZip" -ForegroundColor Green

# ---- 步骤二（可选）：生成 upload_certificate.pem ----
if ([string]::IsNullOrWhiteSpace($UploadKeystoreFile)) {
    Write-Host "`n[跳过] 未提供 -UploadKeystoreFile，跳过步骤二。" -ForegroundColor Yellow
    Write-Host "       AGC 将使用步骤一的签名密钥作为上传密钥。" -ForegroundColor Yellow
} else {
    Write-Step "步骤二（可选）：生成上传密钥证书 (upload_certificate.pem)"

    Assert-FileExists $UploadKeystoreFile "上传密钥 JKS 文件"

    $keytoolArgs = @(
        "-export",
        "-rfc",
        "-keystore", $UploadKeystoreFile,
        "-alias", $UploadAlias,
        "-file", $UploadCertOutput
    )

    Write-Host "运行：keytool $($keytoolArgs -join ' ')" -ForegroundColor DarkGray
    & keytool @keytoolArgs
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[错误] keytool 执行失败，请检查上传密钥文件和别名是否正确。" -ForegroundColor Red
        exit 1
    }

    Write-Host "[成功] 已生成：$UploadCertOutput" -ForegroundColor Green
}

# ---- 汇总 ----
Write-Step "完成！请将以下文件上传至 AppGallery Connect"
Write-Host "  签名密钥包（必选）：$OutputZip" -ForegroundColor White
if (-not [string]::IsNullOrWhiteSpace($UploadKeystoreFile)) {
    Write-Host "  上传密钥证书（可选）：$UploadCertOutput" -ForegroundColor White
}
Write-Host ""
Write-Host "登录地址：https://developer.huawei.com/consumer/cn/service/josp/agc/index.html" -ForegroundColor Cyan
