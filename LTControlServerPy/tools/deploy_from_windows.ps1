# LTControlServerPy Windows deployment script
# Usage:
#   powershell -ExecutionPolicy Bypass -File .\tools\deploy_from_windows.ps1
#
# Optional overrides can be passed as parameters or environment variables:
#   $env:REMOTE_HOST = "8.136.101.9"
#   $env:DEPLOY_ENV_FILE = "F:\path\to\.env"
#   powershell -ExecutionPolicy Bypass -File .\tools\deploy_from_windows.ps1 -SshOption "-i", "$env:USERPROFILE\.ssh\id_rsa"

[CmdletBinding()]
param(
    [string]$AppName = $env:APP_NAME,
    [string]$RemoteHost = $env:REMOTE_HOST,
    [string]$RemoteUser = $env:REMOTE_USER,
    [string]$RemoteDir = $env:REMOTE_DIR,
    [string]$ServiceName = $env:SERVICE_NAME,
    [string]$AppPort = $env:APP_PORT,
    [string]$PublicUrl = $env:PUBLIC_URL,
    [string]$ApiDocsEnabled = $env:API_DOCS_ENABLED,
    [int]$GunicornWorkers = $(if ($env:GUNICORN_WORKERS) { [int]$env:GUNICORN_WORKERS } else { 1 }),
    [int]$SshPort = $(if ($env:SSH_PORT) { [int]$env:SSH_PORT } else { 22 }),
    [string[]]$SshOption = @(),
    [string]$DeployEnvFile = $env:DEPLOY_ENV_FILE,
    [int]$SshPreflight = $(if ($env:SSH_PREFLIGHT) { [int]$env:SSH_PREFLIGHT } else { 1 }),
    [int]$CurlInsecure = $(if ($env:CURL_INSECURE) { [int]$env:CURL_INSECURE } else { 1 })
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Use-Default {
    param(
        [AllowEmptyString()][string]$Value,
        [string]$DefaultValue
    )

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $DefaultValue
    }
    return $Value
}

function Write-Log {
    param([string]$Message)
    Write-Host ("[{0}] {1}" -f (Get-Date -Format "HH:mm:ss"), $Message)
}

function Require-Command {
    param([string]$Name)
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "Missing command: $Name. Please make sure Windows OpenSSH Client and tar are available in PATH."
    }
}

function Quote-RemoteValue {
    param([string]$Value)
    $singleQuote = [string][char]39
    $escapedSingleQuote = $singleQuote + [string][char]34 + $singleQuote + [string][char]34 + $singleQuote
    return $singleQuote + $Value.Replace($singleQuote, $escapedSingleQuote) + $singleQuote
}

$AppName = Use-Default $AppName "ltcontrol"
$RemoteHost = Use-Default $RemoteHost "8.136.101.9"
$RemoteUser = Use-Default $RemoteUser "root"
$RemoteDir = Use-Default $RemoteDir "/opt/ltcontrol"
$ServiceName = Use-Default $ServiceName "ltcontrol"
$AppPort = Use-Default $AppPort "6688"
$PublicUrl = Use-Default $PublicUrl "http://$RemoteHost"
$ApiDocsEnabled = Use-Default $ApiDocsEnabled "false"

if (($SshOption.Count -eq 0) -and -not [string]::IsNullOrWhiteSpace($env:SSH_OPTS)) {
    $SshOption = $env:SSH_OPTS -split "\s+" | Where-Object { $_ }
}

if (-not [string]::IsNullOrWhiteSpace($env:SSH_PASSWORD)) {
    Write-Warning "SSH_PASSWORD is not injected automatically on Windows. If SSH key auth is not configured, ssh/scp will prompt for the password interactively."
}

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectDir = Split-Path -Parent $ScriptDir
$Stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$PackageName = "${AppName}_${Stamp}.tar.gz"
$LocalPackage = Join-Path ([System.IO.Path]::GetTempPath()) $PackageName
$RemotePackage = "/tmp/$PackageName"

Require-Command "tar"
Require-Command "ssh"
Require-Command "scp"

if (-not [string]::IsNullOrWhiteSpace($DeployEnvFile)) {
    $DeployEnvFile = (Resolve-Path -LiteralPath $DeployEnvFile).Path
    if (-not (Test-Path -LiteralPath $DeployEnvFile -PathType Leaf)) {
        throw "DEPLOY_ENV_FILE does not exist: $DeployEnvFile"
    }
}

if ($SshPreflight -eq 1) {
    Write-Log "Checking SSH connection: ${RemoteUser}@${RemoteHost}"
    $preflightArgs = @("-p", $SshPort, "-o", "BatchMode=yes", "-o", "ConnectTimeout=10") + $SshOption + @("${RemoteUser}@${RemoteHost}", "true")
    & ssh @preflightArgs *> $null
    if ($LASTEXITCODE -ne 0) {
        @"
Cannot connect to ${RemoteUser}@${RemoteHost} with non-interactive SSH.

Options:
1. Configure an SSH key and retry:
   ssh-copy-id -p $SshPort ${RemoteUser}@${RemoteHost}

2. Specify a private key:
   .\tools\deploy_from_windows.ps1 -SshOption "-i", "C:\Users\your-name\.ssh\id_rsa"

3. Use interactive password login:
   `$env:SSH_PREFLIGHT=0
   .\tools\deploy_from_windows.ps1
"@ | Write-Error
        exit 1
    }
}

Write-Log "Local project directory: $ProjectDir"
Write-Log "Creating package: $LocalPackage"
if (Test-Path -LiteralPath $LocalPackage) {
    Remove-Item -LiteralPath $LocalPackage -Force
}

$tarArgs = @(
    "--format", "ustar",
    "-czf", $LocalPackage,
    "-C", $ProjectDir,
    "--exclude=./venv",
    "--exclude=./venv_win",
    "--exclude=./.env",
    "--exclude=./logs",
    "--exclude=./uploads",
    "--exclude=./error_logs",
    "--exclude=./.pytest_cache",
    "--exclude=./__pycache__",
    "--exclude=*/__pycache__",
    "--exclude=./.DS_Store",
    "--exclude=._*",
    "--exclude=*.pyc",
    "."
)
& tar @tarArgs
if ($LASTEXITCODE -ne 0) {
    throw "Package creation failed"
}

Write-Log "Uploading package to ${RemoteUser}@${RemoteHost}:${RemotePackage}"
$scpArgs = @("-P", $SshPort) + $SshOption + @($LocalPackage, "${RemoteUser}@${RemoteHost}:${RemotePackage}")
& scp @scpArgs
if ($LASTEXITCODE -ne 0) {
    throw "Package upload failed"
}

$hasEnvFile = "0"
if (-not [string]::IsNullOrWhiteSpace($DeployEnvFile)) {
    $hasEnvFile = "1"
    Write-Log "Uploading env file to remote temporary directory"
    $remoteEnvFile = "/tmp/${AppName}_${Stamp}.env"
    $envScpArgs = @("-P", $SshPort) + $SshOption + @($DeployEnvFile, "${RemoteUser}@${RemoteHost}:${remoteEnvFile}")
    & scp @envScpArgs
    if ($LASTEXITCODE -ne 0) {
        throw "Env file upload failed"
    }
}

$remoteScript = @'
set -euo pipefail

log() {
  printf '[remote %s] %s\n' "$(date '+%H:%M:%S')" "$*"
}

command -v python3 >/dev/null 2>&1 || { echo "Remote server is missing python3"; exit 1; }
command -v systemctl >/dev/null 2>&1 || { echo "Remote server is missing systemctl"; exit 1; }

TMP_DIR="/tmp/${APP_NAME}_extract_${STAMP}"
ENV_TMP="/tmp/${APP_NAME}_${STAMP}.env"

log "Preparing directory ${REMOTE_DIR}"
mkdir -p "${REMOTE_DIR}" "${REMOTE_DIR}/logs" "${REMOTE_DIR}/uploads" "${REMOTE_DIR}/error_logs" "${REMOTE_DIR}/deploy_backups"
rm -rf "${TMP_DIR}"
mkdir -p "${TMP_DIR}"

log "Extracting package"
tar -xzf "${REMOTE_PACKAGE}" -C "${TMP_DIR}"

if [[ "${HAS_ENV_FILE}" == "1" ]]; then
  log "Replacing remote .env with uploaded env file"
  cp "${ENV_TMP}" "${REMOTE_DIR}/.env"
elif [[ ! -f "${REMOTE_DIR}/.env" ]]; then
  echo "Remote ${REMOTE_DIR}/.env does not exist. Create it first, or set DEPLOY_ENV_FILE when running this script." >&2
  exit 1
else
  log "Keeping existing remote .env"
fi

if grep -q '^API_DOCS_ENABLED=' "${REMOTE_DIR}/.env"; then
  API_DOCS_EFFECTIVE="$(grep -m1 '^API_DOCS_ENABLED=' "${REMOTE_DIR}/.env" | cut -d= -f2-)"
  log "Keeping existing API_DOCS_ENABLED"
else
  printf '\nAPI_DOCS_ENABLED=%s\n' "${API_DOCS_ENABLED}" >> "${REMOTE_DIR}/.env"
  API_DOCS_EFFECTIVE="${API_DOCS_ENABLED}"
  log "Remote .env did not configure API_DOCS_ENABLED; appended default: ${API_DOCS_ENABLED}"
fi

if [[ -d "${REMOTE_DIR}" && -n "$(find "${REMOTE_DIR}" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  BACKUP_DIR="${REMOTE_DIR}/deploy_backups/${STAMP}"
  mkdir -p "${BACKUP_DIR}"
  find "${REMOTE_DIR}" -mindepth 1 -maxdepth 1 \
    ! -name '.env' \
    ! -name 'venv' \
    ! -name 'logs' \
    ! -name 'uploads' \
    ! -name 'error_logs' \
    ! -name 'deploy_backups' \
    -exec mv {} "${BACKUP_DIR}/" \;
fi

log "Publishing new code"
cp -a "${TMP_DIR}/." "${REMOTE_DIR}/"

log "Creating/updating Python virtual environment"
if [[ ! -x "${REMOTE_DIR}/venv/bin/python" ]]; then
  python3 -m venv "${REMOTE_DIR}/venv"
fi
"${REMOTE_DIR}/venv/bin/python" -m pip install --upgrade pip
"${REMOTE_DIR}/venv/bin/pip" install -r "${REMOTE_DIR}/requirements.txt"

log "Writing systemd service file"
cat > "/etc/systemd/system/${SERVICE_NAME}.service" <<EOF
[Unit]
Description=LTControl Server
After=network.target mysql.service

[Service]
Type=simple
User=root
WorkingDirectory=${REMOTE_DIR}
Environment=PATH=${REMOTE_DIR}/venv/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin
# 当前限流计数和调试 SSE 客户端仍是进程内状态；迁移到共享存储前保持单 worker。
ExecStart=${REMOTE_DIR}/venv/bin/gunicorn --bind 0.0.0.0:${APP_PORT} --workers ${GUNICORN_WORKERS} --timeout 120 --access-logfile ${REMOTE_DIR}/logs/access.log --error-logfile ${REMOTE_DIR}/logs/gunicorn_error.log run:app
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

log "Restarting service ${SERVICE_NAME}"
systemctl daemon-reload
systemctl enable "${SERVICE_NAME}"
systemctl restart "${SERVICE_NAME}"
sleep 3
systemctl --no-pager --full status "${SERVICE_NAME}" | sed -n '1,18p'
systemctl is-active --quiet "${SERVICE_NAME}"

log "Verifying endpoint from remote localhost"
curl -fsS "http://127.0.0.1:${APP_PORT}/api/verifyServer/verify"
printf '\n'
if [[ "${API_DOCS_EFFECTIVE}" == "true" ]]; then
  log "Verifying Swagger/OpenAPI docs from remote localhost"
  curl -fsS "http://127.0.0.1:${APP_PORT}/openapi.json" >/dev/null
fi

rm -rf "${TMP_DIR}" "${REMOTE_PACKAGE}"
if [[ "${HAS_ENV_FILE}" == "1" ]]; then
  rm -f "${ENV_TMP}"
fi
log "Remote deployment completed"
'@

Write-Log "Connecting to remote server and deploying"
$remoteEnv = @(
    "REMOTE_PACKAGE=$(Quote-RemoteValue $RemotePackage)",
    "REMOTE_DIR=$(Quote-RemoteValue $RemoteDir)",
    "SERVICE_NAME=$(Quote-RemoteValue $ServiceName)",
    "APP_PORT=$(Quote-RemoteValue $AppPort)",
    "GUNICORN_WORKERS=$(Quote-RemoteValue ([string]$GunicornWorkers))",
    "APP_NAME=$(Quote-RemoteValue $AppName)",
    "STAMP=$(Quote-RemoteValue $Stamp)",
    "API_DOCS_ENABLED=$(Quote-RemoteValue $ApiDocsEnabled)",
    "HAS_ENV_FILE=$(Quote-RemoteValue $hasEnvFile)"
) -join " "
$remoteCommand = "$remoteEnv bash -s"
$sshArgs = @("-p", $SshPort) + $SshOption + @("${RemoteUser}@${RemoteHost}", $remoteCommand)
$remoteScript | & ssh @sshArgs
if ($LASTEXITCODE -ne 0) {
    throw "Remote deployment failed"
}

Write-Log "Verifying public URL from Windows: $($PublicUrl.TrimEnd('/'))/api/verifyServer/verify"
$verifyUrl = "$($PublicUrl.TrimEnd('/'))/api/verifyServer/verify"
try {
    if ($CurlInsecure -eq 1) {
        $verifyResponse = curl.exe -k -fsSL $verifyUrl
    } else {
        $verifyResponse = curl.exe -fsSL $verifyUrl
    }
    if ($LASTEXITCODE -ne 0) {
        throw "curl verification failed"
    }
} catch {
    $verifyResponse = (Invoke-WebRequest -Uri $verifyUrl -UseBasicParsing).Content
}

Write-Host $verifyResponse
if ($verifyResponse -notlike "*VerifyPass*") {
    throw "Public verification endpoint did not return VerifyPass. Check PUBLIC_URL, Nginx, or service status."
}

Write-Log "Swagger URL when API_DOCS_ENABLED=true: $($PublicUrl.TrimEnd('/'))/swagger"

Write-Log "Done"
