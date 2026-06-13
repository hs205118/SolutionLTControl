#!/usr/bin/env bash
# 修改时间：2026-06-12  修改原因：macOS 本机启动 LTControlServerPy 服务

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

DB_HOST="${DB_HOST:-127.0.0.1}"
DB_PORT="${DB_PORT:-3306}"

if ! nc -z "$DB_HOST" "$DB_PORT" >/dev/null 2>&1; then
    echo "[WARN] MySQL is not reachable at ${DB_HOST}:${DB_PORT}."
    echo "[WARN] Start MySQL first, for example: brew services start mysql"
fi

if [ -x "$SCRIPT_DIR/venv/bin/python" ]; then
    echo "Using macOS venv..."
    exec "$SCRIPT_DIR/venv/bin/python" run.py
fi

if command -v python3 >/dev/null 2>&1; then
    exec python3 run.py
fi

if command -v python >/dev/null 2>&1; then
    exec python run.py
fi

echo "[ERROR] Python not found. Please install Python 3 or create venv first."
exit 1
