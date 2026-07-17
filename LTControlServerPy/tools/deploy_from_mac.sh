#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
APP_NAME="${APP_NAME:-ltcontrol}"
REMOTE_HOST="${REMOTE_HOST:-8.136.101.9}"
REMOTE_USER="${REMOTE_USER:-root}"
REMOTE_DIR="${REMOTE_DIR:-/opt/ltcontrol}"
SERVICE_NAME="${SERVICE_NAME:-ltcontrol}"
APP_PORT="${APP_PORT:-6688}"
GUNICORN_WORKERS="${GUNICORN_WORKERS:-4}"
GUNICORN_THREADS="${GUNICORN_THREADS:-50}"
SSE_PORT="${SSE_PORT:-6689}"
SSE_WORKERS="${SSE_WORKERS:-2}"
SSE_THREADS="${SSE_THREADS:-100}"
MEASUREMENT_WRITE_PARTITIONS="${MEASUREMENT_WRITE_PARTITIONS:-16}"
PUBLIC_URL="${PUBLIC_URL:-http://${REMOTE_HOST}}"
SSH_PORT="${SSH_PORT:-22}"
SSH_OPTS="${SSH_OPTS:-}"
SSH_PASSWORD="${SSH_PASSWORD:-}"
DEPLOY_ENV_FILE="${DEPLOY_ENV_FILE:-}"
SSH_PREFLIGHT="${SSH_PREFLIGHT:-1}"
CURL_INSECURE="${CURL_INSECURE:-1}"
REDIS_URL="${REDIS_URL:-redis://127.0.0.1:6379/0}"
API_DOCS_ENABLED="${API_DOCS_ENABLED:-false}"
RESET_DATABASE="${RESET_DATABASE:-0}"

STAMP="$(date +%Y%m%d_%H%M%S)"
PACKAGE_NAME="${APP_NAME}_${STAMP}.tar.gz"
LOCAL_PACKAGE="/tmp/${PACKAGE_NAME}"
REMOTE_PACKAGE="/tmp/${PACKAGE_NAME}"

log() {
  printf '[%s] %s\n' "$(date '+%H:%M:%S')" "$*"
}

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "缺少命令：$1" >&2
    exit 1
  fi
}

require_cmd tar
require_cmd ssh
require_cmd scp
require_cmd curl
if [[ -n "${SSH_PASSWORD}" ]]; then
  require_cmd sshpass
  export SSHPASS="${SSH_PASSWORD}"
fi

if [[ -n "${DEPLOY_ENV_FILE}" && ! -f "${DEPLOY_ENV_FILE}" ]]; then
  echo "DEPLOY_ENV_FILE 指向的文件不存在：${DEPLOY_ENV_FILE}" >&2
  exit 1
fi

if [[ "${SSH_PREFLIGHT}" == "1" ]]; then
  log "检查 SSH 连接：${REMOTE_USER}@${REMOTE_HOST}"
  if [[ -n "${SSH_PASSWORD}" ]]; then
    PREFLIGHT_CMD=(sshpass -e ssh -p "${SSH_PORT}" -o ConnectTimeout=10)
  else
    PREFLIGHT_CMD=(ssh -p "${SSH_PORT}" -o BatchMode=yes -o ConnectTimeout=10)
  fi
  if ! "${PREFLIGHT_CMD[@]}" ${SSH_OPTS} "${REMOTE_USER}@${REMOTE_HOST}" "true" >/dev/null 2>&1; then
    cat >&2 <<EOF
无法通过 SSH 免密连接到 ${REMOTE_USER}@${REMOTE_HOST}。

处理方式：
1. 推荐配置 SSH key 后重试：
   ssh-copy-id -p ${SSH_PORT} ${REMOTE_USER}@${REMOTE_HOST}

2. 如果需要指定私钥：
   SSH_OPTS="-i ~/.ssh/你的私钥文件" $0

3. 如果你想用密码交互登录：
   SSH_PREFLIGHT=0 $0

4. 如果你想运行时传入密码：
   SSH_PASSWORD="A3ds1238%1" $0

EOF
    exit 1
  fi
fi

log "本地项目目录：${PROJECT_DIR}"
log "开始打包：${LOCAL_PACKAGE}"
COPYFILE_DISABLE=1 tar --format ustar -czf "${LOCAL_PACKAGE}" \
  -C "${PROJECT_DIR}" \
  --exclude='./venv' \
  --exclude='./.git' \
  --exclude='./.env' \
  --exclude='./logs' \
  --exclude='./uploads' \
  --exclude='./error_logs' \
  --exclude='./data/measurement_reports' \
  --exclude='./.pytest_cache' \
  --exclude='./__pycache__' \
  --exclude='*/__pycache__' \
  --exclude='./.DS_Store' \
  --exclude='._*' \
  --exclude='*.pyc' \
  .

log "上传代码包到 ${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_PACKAGE}"
if [[ -n "${SSH_PASSWORD}" ]]; then
  sshpass -e scp -P "${SSH_PORT}" ${SSH_OPTS} "${LOCAL_PACKAGE}" "${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_PACKAGE}"
else
  scp -P "${SSH_PORT}" ${SSH_OPTS} "${LOCAL_PACKAGE}" "${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_PACKAGE}"
fi

if [[ -n "${DEPLOY_ENV_FILE}" ]]; then
  log "上传环境变量文件到服务器临时目录"
  if [[ -n "${SSH_PASSWORD}" ]]; then
    sshpass -e scp -P "${SSH_PORT}" ${SSH_OPTS} "${DEPLOY_ENV_FILE}" "${REMOTE_USER}@${REMOTE_HOST}:/tmp/${APP_NAME}_${STAMP}.env"
  else
    scp -P "${SSH_PORT}" ${SSH_OPTS} "${DEPLOY_ENV_FILE}" "${REMOTE_USER}@${REMOTE_HOST}:/tmp/${APP_NAME}_${STAMP}.env"
  fi
fi

log "连接服务器并部署"
if [[ -n "${SSH_PASSWORD}" ]]; then
  SSH_RUN=(sshpass -e ssh -p "${SSH_PORT}")
else
  SSH_RUN=(ssh -p "${SSH_PORT}")
fi
"${SSH_RUN[@]}" ${SSH_OPTS} "${REMOTE_USER}@${REMOTE_HOST}" \
  "REMOTE_PACKAGE='${REMOTE_PACKAGE}' REMOTE_DIR='${REMOTE_DIR}' SERVICE_NAME='${SERVICE_NAME}' APP_PORT='${APP_PORT}' GUNICORN_WORKERS='${GUNICORN_WORKERS}' GUNICORN_THREADS='${GUNICORN_THREADS}' SSE_PORT='${SSE_PORT}' SSE_WORKERS='${SSE_WORKERS}' SSE_THREADS='${SSE_THREADS}' MEASUREMENT_WRITE_PARTITIONS='${MEASUREMENT_WRITE_PARTITIONS}' APP_NAME='${APP_NAME}' STAMP='${STAMP}' REDIS_URL='${REDIS_URL}' API_DOCS_ENABLED='${API_DOCS_ENABLED}' RESET_DATABASE='${RESET_DATABASE}' HAS_ENV_FILE='$(if [[ -n "${DEPLOY_ENV_FILE}" ]]; then echo 1; else echo 0; fi)' bash -s" <<'REMOTE_SCRIPT'
set -euo pipefail

log() {
  printf '[remote %s] %s\n' "$(date '+%H:%M:%S')" "$*"
}

command -v python3 >/dev/null 2>&1 || { echo "服务器缺少 python3"; exit 1; }
command -v systemctl >/dev/null 2>&1 || { echo "服务器缺少 systemctl"; exit 1; }

ensure_redis() {
  log "检查 Redis 服务"
  if ! command -v redis-server >/dev/null 2>&1; then
    if command -v apt-get >/dev/null 2>&1; then
      log "安装 redis-server"
      apt-get update
      DEBIAN_FRONTEND=noninteractive apt-get install -y redis-server
    else
      echo "服务器缺少 redis-server，且未找到 apt-get，无法自动安装 Redis。" >&2
      exit 1
    fi
  fi

  systemctl enable redis-server >/dev/null 2>&1 || true
  systemctl restart redis-server
  sleep 1
  systemctl is-active --quiet redis-server
  redis-cli -u "${REDIS_URL}" ping | grep -q '^PONG$'
  REDIS_VERSION="$(redis-cli -u "${REDIS_URL}" INFO server | tr -d '\r' | awk -F: '/^redis_version:/{print $2}')"
  if [[ "$(printf '%s\n' '6.2.0' "${REDIS_VERSION}" | sort -V | head -n1)" != "6.2.0" ]]; then
    echo "Redis ${REDIS_VERSION} is too old; Redis >= 6.2 is required for pending-job recovery." >&2
    exit 1
  fi
  log "Redis PING 正常：${REDIS_URL}"
}

TMP_DIR="/tmp/${APP_NAME}_extract_${STAMP}"
ENV_TMP="/tmp/${APP_NAME}_${STAMP}.env"

ensure_redis

log "准备目录 ${REMOTE_DIR}"
if [[ -z "${REMOTE_DIR}" || "${REMOTE_DIR}" == "/" ]]; then
  echo "非法 REMOTE_DIR，拒绝部署：${REMOTE_DIR}" >&2
  exit 1
fi
mkdir -p "${REMOTE_DIR}" "${REMOTE_DIR}/logs" "${REMOTE_DIR}/uploads" "${REMOTE_DIR}/error_logs" "${REMOTE_DIR}/deploy_backups"
rm -rf "${TMP_DIR}"
mkdir -p "${TMP_DIR}"

log "解压代码包"
tar -xzf "${REMOTE_PACKAGE}" -C "${TMP_DIR}"

if [[ "${HAS_ENV_FILE}" == "1" ]]; then
  log "使用本次上传的 .env 覆盖服务器配置"
  cp "${ENV_TMP}" "${REMOTE_DIR}/.env"
elif [[ ! -f "${REMOTE_DIR}/.env" ]]; then
  echo "服务器 ${REMOTE_DIR}/.env 不存在。请先创建 .env，或执行脚本时设置 DEPLOY_ENV_FILE=/path/to/.env。" >&2
  exit 1
else
  log "保留服务器现有 .env"
fi

if grep -q '^REDIS_URL=' "${REMOTE_DIR}/.env"; then
  EXISTING_REDIS_URL="$(grep -m1 '^REDIS_URL=' "${REMOTE_DIR}/.env" | cut -d= -f2-)"
  if [[ -z "${EXISTING_REDIS_URL// }" ]]; then
    sed -i "s|^REDIS_URL=.*|REDIS_URL=${REDIS_URL}|" "${REMOTE_DIR}/.env"
    log "服务器 .env 中 REDIS_URL 为空，已写入默认值"
  else
    log "保留服务器现有 REDIS_URL"
  fi
else
  printf '\nREDIS_URL=%s\n' "${REDIS_URL}" >> "${REMOTE_DIR}/.env"
  log "服务器 .env 未配置 REDIS_URL，已追加默认值"
fi

if grep -q '^API_DOCS_ENABLED=' "${REMOTE_DIR}/.env"; then
  API_DOCS_EFFECTIVE="$(grep -m1 '^API_DOCS_ENABLED=' "${REMOTE_DIR}/.env" | cut -d= -f2-)"
  log "保留服务器现有 API_DOCS_ENABLED"
else
  printf '\nAPI_DOCS_ENABLED=%s\n' "${API_DOCS_ENABLED}" >> "${REMOTE_DIR}/.env"
  API_DOCS_EFFECTIVE="${API_DOCS_ENABLED}"
  log "服务器 .env 未配置 API_DOCS_ENABLED，已追加默认值：${API_DOCS_ENABLED}"
fi

upsert_env() {
  local key="$1"
  local value="$2"
  if grep -q "^${key}=" "${REMOTE_DIR}/.env"; then
    sed -i "s|^${key}=.*|${key}=${value}|" "${REMOTE_DIR}/.env"
  else
    printf '\n%s=%s\n' "${key}" "${value}" >> "${REMOTE_DIR}/.env"
  fi
}

# These settings are a single consistency contract. Enabling multi-worker web
# without the Redis writer topology is unsafe for per-session SQLite files.
upsert_env MEASUREMENT_WRITE_MODE redis_stream
upsert_env MEASUREMENT_WRITE_PARTITIONS "${MEASUREMENT_WRITE_PARTITIONS}"
upsert_env DISTRIBUTED_COORDINATION_REQUIRED true
upsert_env START_EMBEDDED_TCP_SERVICES false

if [[ "${RESET_DATABASE}" == "1" ]]; then
  log "执行全新环境重置：停止服务并清空 MySQL、Redis 和运行数据"
  systemctl stop "${SERVICE_NAME}" "${SERVICE_NAME}-sse" "${SERVICE_NAME}-writer" "${SERVICE_NAME}-tcp" >/dev/null 2>&1 || true

  DB_NAME="$(grep -m1 '^DB_NAME=' "${REMOTE_DIR}/.env" | cut -d= -f2- | tr -d '[:space:]')"
  DB_NAME="${DB_NAME:-ltcontrol}"
  if [[ ! "${DB_NAME}" =~ ^[A-Za-z0-9_]+$ ]]; then
    echo "非法 DB_NAME，拒绝执行删除：${DB_NAME}" >&2
    exit 1
  fi
  command -v mysql >/dev/null 2>&1 || { echo "服务器缺少 mysql 客户端" >&2; exit 1; }
  mysql -u root -e "DROP DATABASE IF EXISTS \`${DB_NAME}\`; CREATE DATABASE \`${DB_NAME}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
  redis-cli -u "${REDIS_URL}" FLUSHDB >/dev/null
  find "${REMOTE_DIR}" -mindepth 1 -maxdepth 1 ! -name '.env' -exec rm -rf {} +
  log "全新环境重置完成：${DB_NAME}"
fi

if [[ "${RESET_DATABASE}" != "1" ]]; then
  log "停止 Web、SSE、writer、TCP 服务，避免发布期间混用新旧代码"
  systemctl stop "${SERVICE_NAME}" "${SERVICE_NAME}-sse" "${SERVICE_NAME}-writer" "${SERVICE_NAME}-tcp" >/dev/null 2>&1 || true
fi

if [[ "${RESET_DATABASE}" != "1" && -d "${REMOTE_DIR}" && -n "$(find "${REMOTE_DIR}" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  BACKUP_DIR="${REMOTE_DIR}/deploy_backups/${STAMP}"
  mkdir -p "${BACKUP_DIR}"
  find "${REMOTE_DIR}" -mindepth 1 -maxdepth 1 \
    ! -name '.env' \
    ! -name 'venv' \
    ! -name 'logs' \
    ! -name 'uploads' \
    ! -name 'error_logs' \
    ! -name 'data' \
    ! -name 'deploy_backups' \
    -exec mv {} "${BACKUP_DIR}/" \;
fi

log "发布新代码"
cp -a "${TMP_DIR}/." "${REMOTE_DIR}/"
mkdir -p \
  "${REMOTE_DIR}/data/measurement_reports" \
  "${REMOTE_DIR}/uploads" \
  "${REMOTE_DIR}/error_logs" \
  "${REMOTE_DIR}/logs" \
  "${REMOTE_DIR}/deploy_backups"

log "创建/更新 Python 虚拟环境"
if [[ ! -x "${REMOTE_DIR}/venv/bin/python" ]]; then
  python3 -m venv "${REMOTE_DIR}/venv"
fi
"${REMOTE_DIR}/venv/bin/python" -m pip install --upgrade pip
"${REMOTE_DIR}/venv/bin/pip" install -r "${REMOTE_DIR}/requirements.txt"

log "写入 systemd 服务文件"
cat > "/etc/systemd/system/${SERVICE_NAME}.service" <<EOF
[Unit]
Description=LTControl Web API
After=network.target mysql.service redis-server.service ${SERVICE_NAME}-writer.service
Requires=mysql.service redis-server.service ${SERVICE_NAME}-writer.service

[Service]
Type=simple
User=root
WorkingDirectory=${REMOTE_DIR}
Environment=PATH=${REMOTE_DIR}/venv/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin
Environment=PROCESS_ROLE=web
Environment=START_EMBEDDED_TCP_SERVICES=false
# 时间：2026-07-16 详细注释：将实际 Gunicorn worker 数显式传给应用启动自检；
# 影响 Web systemd 服务的启动环境，使手工改回 sync 或开启内置 TCP 时能立即拒绝不安全拓扑。
Environment=WEB_CONCURRENCY=${GUNICORN_WORKERS}
LimitNOFILE=65535
ExecStart=${REMOTE_DIR}/venv/bin/gunicorn --bind 0.0.0.0:${APP_PORT} --workers ${GUNICORN_WORKERS} --worker-class gthread --threads ${GUNICORN_THREADS} --backlog 2048 --keep-alive 5 --timeout 120 --access-logfile ${REMOTE_DIR}/logs/access.log --error-logfile ${REMOTE_DIR}/logs/gunicorn_error.log run:app
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

cat > "/etc/systemd/system/${SERVICE_NAME}-sse.service" <<EOF
[Unit]
Description=LTControl SSE Streaming API
After=network.target mysql.service redis-server.service
Requires=mysql.service redis-server.service

[Service]
Type=simple
User=root
WorkingDirectory=${REMOTE_DIR}
Environment=PATH=${REMOTE_DIR}/venv/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin
Environment=PROCESS_ROLE=sse
Environment=START_EMBEDDED_TCP_SERVICES=false
Environment=DB_POOL_SIZE=5
Environment=DB_MAX_OVERFLOW=5
LimitNOFILE=65535
ExecStart=${REMOTE_DIR}/venv/bin/gunicorn --bind 127.0.0.1:${SSE_PORT} --workers ${SSE_WORKERS} --worker-class gthread --threads ${SSE_THREADS} --backlog 1024 --keep-alive 5 --timeout 120 --access-logfile ${REMOTE_DIR}/logs/sse_access.log --error-logfile ${REMOTE_DIR}/logs/sse_error.log run:app
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

cat > "/etc/systemd/system/${SERVICE_NAME}-writer.service" <<EOF
[Unit]
Description=LTControl Partitioned Measurement Writer
After=network.target mysql.service redis-server.service
Requires=mysql.service redis-server.service

[Service]
Type=simple
User=root
WorkingDirectory=${REMOTE_DIR}
Environment=PATH=${REMOTE_DIR}/venv/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin
Environment=PROCESS_ROLE=writer
Environment=START_EMBEDDED_TCP_SERVICES=false
LimitNOFILE=65535
ExecStart=${REMOTE_DIR}/venv/bin/python ${REMOTE_DIR}/run_measurement_writer.py
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
EOF

cat > "/etc/systemd/system/${SERVICE_NAME}-tcp.service" <<EOF
[Unit]
Description=LTControl TCP Relay Listener
After=network.target mysql.service redis-server.service ${SERVICE_NAME}-writer.service
Requires=mysql.service redis-server.service ${SERVICE_NAME}-writer.service

[Service]
Type=simple
User=root
WorkingDirectory=${REMOTE_DIR}
Environment=PATH=${REMOTE_DIR}/venv/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin
Environment=PROCESS_ROLE=tcp
Environment=START_EMBEDDED_TCP_SERVICES=true
LimitNOFILE=65535
ExecStart=${REMOTE_DIR}/venv/bin/python ${REMOTE_DIR}/run_tcp_worker.py
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
EOF

log "重启服务 ${SERVICE_NAME}"
systemctl daemon-reload
systemctl enable "${SERVICE_NAME}" "${SERVICE_NAME}-sse" "${SERVICE_NAME}-writer" "${SERVICE_NAME}-tcp"
systemctl restart "${SERVICE_NAME}-writer"
systemctl restart "${SERVICE_NAME}-tcp"
systemctl restart "${SERVICE_NAME}-sse"
systemctl restart "${SERVICE_NAME}"
for _attempt in $(seq 1 30); do
  if systemctl is-active --quiet "${SERVICE_NAME}" \
    && systemctl is-active --quiet "${SERVICE_NAME}-sse" \
    && curl -fsS "http://127.0.0.1:${APP_PORT}/api/verifyServer/verify" >/dev/null 2>&1 \
    && curl -fsS "http://127.0.0.1:${SSE_PORT}/api/verifyServer/verify" >/dev/null 2>&1 \
    && curl -fsS "http://127.0.0.1:${APP_PORT}/api/verifyServer/concurrency" >/dev/null 2>&1; then
    break
  fi
  sleep 1
done
systemctl --no-pager --full status "${SERVICE_NAME}" "${SERVICE_NAME}-sse" "${SERVICE_NAME}-writer" "${SERVICE_NAME}-tcp" | sed -n '1,72p'
systemctl is-active --quiet "${SERVICE_NAME}"
systemctl is-active --quiet "${SERVICE_NAME}-sse"
systemctl is-active --quiet "${SERVICE_NAME}-writer"
systemctl is-active --quiet "${SERVICE_NAME}-tcp"
curl -fsS "http://127.0.0.1:${APP_PORT}/api/verifyServer/verify" >/dev/null
curl -fsS "http://127.0.0.1:${SSE_PORT}/api/verifyServer/verify" >/dev/null
curl -fsS "http://127.0.0.1:${APP_PORT}/api/verifyServer/concurrency" >/dev/null

if [[ "${RESET_DATABASE}" == "1" ]]; then
  log "验证全新数据库结构"
  OLD_TABLE_COUNT="$(mysql -N -u root -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='${DB_NAME}' AND table_name IN ('measurement_data','relay_ingress_records');")"
  OLD_COLUMN_COUNT="$(mysql -N -u root -e "SELECT COUNT(*) FROM information_schema.columns WHERE table_schema='${DB_NAME}' AND table_name='monitor_measurement_sessions' AND column_name IN ('packet_count','min_value','max_value','avg_value');")"
  NEW_TABLE_COUNT="$(mysql -N -u root -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='${DB_NAME}' AND table_name IN ('monitor_measurement_sessions','measurement_reports');")"
  [[ "${OLD_TABLE_COUNT}" == "0" ]] || { echo "检测到旧测量数据表残留" >&2; exit 1; }
  [[ "${OLD_COLUMN_COUNT}" == "0" ]] || { echo "检测到旧会话统计字段残留" >&2; exit 1; }
  [[ "${NEW_TABLE_COUNT}" == "2" ]] || { echo "新会话/报告元数据表创建不完整" >&2; exit 1; }
fi

log "验证 Redis 仍可用"
redis-cli -u "${REDIS_URL}" ping | grep -q '^PONG$'

log "服务器本机验证接口"
curl -fsS "http://127.0.0.1:${APP_PORT}/api/verifyServer/verify"
printf '\n'
if [[ "${API_DOCS_EFFECTIVE}" == "true" ]]; then
  log "服务器本机验证 Swagger/OpenAPI 文档"
  curl -fsS "http://127.0.0.1:${APP_PORT}/openapi.json" >/dev/null
fi

rm -rf "${TMP_DIR}" "${REMOTE_PACKAGE}"
if [[ "${HAS_ENV_FILE}" == "1" ]]; then
  rm -f "${ENV_TMP}"
fi
log "部署完成"
REMOTE_SCRIPT

log "Mac 本机访问公网地址验证：${PUBLIC_URL}/api/verifyServer/verify"
CURL_TLS_ARGS=()
if [[ "${CURL_INSECURE}" == "1" ]]; then
  CURL_TLS_ARGS=(-k)
fi
VERIFY_RESPONSE="$(curl "${CURL_TLS_ARGS[@]}" -fsSL "${PUBLIC_URL%/}/api/verifyServer/verify")"
printf '%s\n' "${VERIFY_RESPONSE}"
if [[ "${VERIFY_RESPONSE}" != *"VerifyPass"* ]]; then
  echo "公网验证接口未返回 VerifyPass，请检查 PUBLIC_URL、Nginx 或服务状态。" >&2
  exit 1
fi

log "Swagger 页面地址（API_DOCS_ENABLED=true 时）：${PUBLIC_URL%/}/swagger"

log "完成"
