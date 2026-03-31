# AGC (AppGallery Connect) sign key prepare script
# 修改时间：2026-03-31  修改原因：修复here-string解析错误，重写脚本适配本机环境
#
# Usage:
#   cd E:\Project\SolutionLTControl\solutionltcontrol
#   .\tools\agc_prepare_signing.ps1

param(
    [string]$KeystoreFile  = "",
    [string]$KeystoreAlias = "sign",
    [string]$OutputZip     = "",
    [string]$PepkJar       = ""
)

$AGC_ENCRYPTION_KEY = "034200041E224EE22B45D19B23DB91BA9F52DE0A06513E03A5821409B34976FDEED6E0A47DBA48CC249DD93734A6C5D9A0F43461F9E140F278A5D2860846C2CF5D2C3C02"

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$ScriptDir   = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = (Resolve-Path (Join-Path $ScriptDir "..")).Path

if ([string]::IsNullOrWhiteSpace($KeystoreFile)) {
    $KeystoreFile = Join-Path $ScriptDir "sign-keystore.jks"
}
if ([string]::IsNullOrWhiteSpace($OutputZip)) {
    $OutputZip = Join-Path $ScriptDir "sign.zip"
}
if ([string]::IsNullOrWhiteSpace($PepkJar)) {
    foreach ($c in @(
        (Join-Path $ScriptDir "pepk.jar"),
        (Join-Path $ProjectRoot "pepk.jar"),
        (Join-Path $ProjectRoot "tools\pepk.jar")
    )) {
        if (Test-Path $c) { $PepkJar = $c; break }
    }
}

$KeyPropertiesFile = Join-Path $ProjectRoot "android\key.properties"

function Write-Step([int]$n, [string]$msg) {
    Write-Host ""
    Write-Host "========================================" -ForegroundColor DarkCyan
    Write-Host "  Step $n : $msg" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor DarkCyan
}

function Read-Pwd([string]$prompt) {
    $s = Read-Host $prompt -AsSecureString
    return [Runtime.InteropServices.Marshal]::PtrToStringAuto(
        [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s))
}

# --------------------------------------------------
# Step 0 : Detect JDK
# --------------------------------------------------
Write-Step 0 "Detect JDK"

$jdkBin = ""
$knownJdk = "D:\Program Files\Eclipse Adoptium\jdk-17.0.16.8-hotspot\bin"
if (Test-Path (Join-Path $knownJdk "java.exe")) {
    $jdkBin = $knownJdk
    Write-Host "[OK] JDK bin : $jdkBin" -ForegroundColor Green
} else {
    $javaCmd = Get-Command java -ErrorAction SilentlyContinue
    if ($javaCmd) {
        $jdkBin = Split-Path $javaCmd.Source
        Write-Host "[OK] java in PATH : $jdkBin" -ForegroundColor Green
    } else {
        Write-Host "[ERROR] JDK not found. Please install JDK and add bin to PATH." -ForegroundColor Red
        exit 1
    }
}
$java    = Join-Path $jdkBin "java.exe"
$keytool = Join-Path $jdkBin "keytool.exe"

$ver = (& $java -version 2>&1 | Select-Object -First 1).ToString()
Write-Host "Java : $ver" -ForegroundColor DarkGray

# --------------------------------------------------
# Step 1 : Create or load JKS
# --------------------------------------------------
Write-Step 1 "Prepare sign keystore (JKS)"

$KeystorePassword = ""
$StorePassword    = ""

if (Test-Path $KeystoreFile) {
    Write-Host "[EXISTS] $KeystoreFile - skipping creation." -ForegroundColor Yellow
    $StorePassword    = Read-Pwd "  storePassword (keystore password)"
    $KeystorePassword = Read-Pwd "  keyPassword   (key password)"
} else {
    Write-Host "Not found: $KeystoreFile - will create new keystore." -ForegroundColor White
    Write-Host ""
    Write-Host "Please input keystore info:" -ForegroundColor Yellow

    $StorePassword  = Read-Pwd "  storePassword (>= 6 chars, KEEP IT SAFE)"
    $StorePassword2 = Read-Pwd "  storePassword (confirm)"
    if ($StorePassword -ne $StorePassword2) {
        Write-Host "[ERROR] Passwords do not match. Re-run the script." -ForegroundColor Red; exit 1
    }

    $KeystorePassword  = Read-Pwd "  keyPassword (can be same as storePassword)"
    $KeystorePassword2 = Read-Pwd "  keyPassword (confirm)"
    if ($KeystorePassword -ne $KeystorePassword2) {
        Write-Host "[ERROR] Passwords do not match. Re-run the script." -ForegroundColor Red; exit 1
    }

    Write-Host ""
    Write-Host "Certificate subject info (press Enter to skip):" -ForegroundColor Yellow
    $cn = Read-Host "  Your name or org (CN, e.g. SolutionLT)"
    $ou = Read-Host "  Org unit (OU, e.g. Dev)"
    $o  = Read-Host "  Organization (O, e.g. SolutionLT)"
    $l  = Read-Host "  City (L, e.g. Beijing)"
    $st = Read-Host "  State (ST, e.g. Beijing)"
    $c  = Read-Host "  Country code (C, e.g. CN)"

    if ([string]::IsNullOrWhiteSpace($cn)) { $cn = "Unknown" }
    if ([string]::IsNullOrWhiteSpace($c))  { $c  = "CN" }

    $dname = "CN=$cn, OU=$ou, O=$o, L=$l, ST=$st, C=$c"

    $genArgs = @(
        "-genkey", "-v",
        "-keystore", $KeystoreFile,
        "-alias",    $KeystoreAlias,
        "-keyalg",   "RSA",
        "-keysize",  "2048",
        "-validity", "36500",
        "-storepass", $StorePassword,
        "-keypass",   $KeystorePassword,
        "-dname",     $dname
    )

    Write-Host ""
    Write-Host "Generating keystore..." -ForegroundColor White
    & $keytool @genArgs
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[ERROR] keytool failed." -ForegroundColor Red; exit 1
    }
    Write-Host "[OK] Created: $KeystoreFile" -ForegroundColor Green
}

# --------------------------------------------------
# Step 2 : Generate sign.zip via pepk
# --------------------------------------------------
Write-Step 2 "Generate sign.zip via pepk.jar"

if ([string]::IsNullOrWhiteSpace($PepkJar) -or (-not (Test-Path $PepkJar))) {
    Write-Host "[ERROR] pepk.jar not found. Put it in one of these locations:" -ForegroundColor Red
    Write-Host "  $ScriptDir\pepk.jar" -ForegroundColor Yellow
    Write-Host "  $ProjectRoot\pepk.jar" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "Download: Google Play Console -> App -> Releases -> App Integrity -> pepk.jar" -ForegroundColor Cyan
    Write-Host "(JKS already created; next run will skip Step 1)" -ForegroundColor DarkGray
    exit 1
}

Write-Host "pepk.jar : $PepkJar" -ForegroundColor DarkGray

$pepkArgs = @(
    "-jar", $PepkJar,
    "--keystore",     $KeystoreFile,
    "--alias",        $KeystoreAlias,
    "--keypass",      $KeystorePassword,
    "--storepass",    $StorePassword,
    "--output",       $OutputZip,
    "--encryptionkey",$AGC_ENCRYPTION_KEY,
    "--include-cert"
)

& $java @pepkArgs
if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] pepk.jar failed. Check keystore file and passwords." -ForegroundColor Red; exit 1
}
Write-Host "[OK] Created: $OutputZip" -ForegroundColor Green

# --------------------------------------------------
# Step 3 : Write android/key.properties
# --------------------------------------------------
Write-Step 3 "Write android/key.properties"

$storeFileFwd = $KeystoreFile -replace '\\','/'

$lines = @(
    "# 修改时间：2026-03-31  修改原因：由 agc_prepare_signing.ps1 自动生成",
    "keyAlias=$KeystoreAlias",
    "keyPassword=$KeystorePassword",
    "storeFile=$storeFileFwd",
    "storePassword=$StorePassword"
)
Set-Content -Path $KeyPropertiesFile -Value $lines -Encoding UTF8
Write-Host "[OK] Written: $KeyPropertiesFile" -ForegroundColor Green

# --------------------------------------------------
# Summary
# --------------------------------------------------
Write-Host ""
Write-Host "========================================" -ForegroundColor Green
Write-Host "  Done!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Green
Write-Host ""
Write-Host "Upload to AppGallery Connect:" -ForegroundColor White
Write-Host "  [required] sign.zip : $OutputZip" -ForegroundColor Cyan
Write-Host ""
Write-Host "AGC console: https://developer.huawei.com/consumer/cn/service/josp/agc/index.html" -ForegroundColor Cyan
Write-Host ""
Write-Host "WARNING: Back up $KeystoreFile and passwords. Loss = cannot update the published app!" -ForegroundColor Yellow
