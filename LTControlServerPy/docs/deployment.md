# LTControlServerPy 部署文档

## 1. 项目概述

LTControlServerPy 是一个基于 Flask + MySQL 的数据管理服务端，支持：
- 用户注册/登录（账号或邮箱）
- 数据采集/巡检数据同步
- SMTP 邮箱配置与忘记密码验证码
- 多语言管理后台（中/英）
- 隐私政策管理、配置包管理
- 详细运行日志

## 2. 技术栈

| 组件 | 版本 |
|------|------|
| Python | 3.12+ |
| Flask | 3.1.1 |
| MySQL | 8.0+ |
| Gunicorn | 23.0.0 |
| Nginx | 反向代理 |
| OS | Ubuntu 24.04 LTS |

## 3. 服务器信息

- **IP**: 8.136.101.9
- **访问地址**: http://8.136.101.9 (nginx 反向代理 → gunicorn:6688)
- **管理后台**: http://8.136.101.9/login
- **管理员账号**: `adminlt` / `admin123`
- **部署路径**: `/opt/ltcontrol/`
- **日志路径**: `/opt/ltcontrol/logs/server.log`

## 4. 部署步骤

### 4.1 安装依赖
```bash
apt-get update
apt-get install -y mysql-server python3-venv python3-dev nginx
```

### 4.2 配置 MySQL
```bash
systemctl start mysql && systemctl enable mysql
mysql -u root -e "
CREATE DATABASE IF NOT EXISTS ltcontrol CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'ltcontrol'@'localhost' IDENTIFIED BY 'LTctl@2026!';
GRANT ALL PRIVILEGES ON ltcontrol.* TO 'ltcontrol'@'localhost';
FLUSH PRIVILEGES;
"
```

### 4.3 部署代码
```bash
mkdir -p /opt/ltcontrol
# 从本地打包上传（排除 venv）
tar czf /tmp/ltcontrol_deploy.tar.gz --exclude='venv' --exclude='__pycache__' --exclude='.env' --exclude='logs' .
scp /tmp/ltcontrol_deploy.tar.gz root@8.136.101.9:/opt/ltcontrol/
ssh root@8.136.101.9 'cd /opt/ltcontrol && tar xzf ltcontrol_deploy.tar.gz && rm ltcontrol_deploy.tar.gz'
```

### 4.4 创建虚拟环境和安装依赖
```bash
cd /opt/ltcontrol
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
```

### 4.5 配置环境变量
```bash
cat > /opt/ltcontrol/.env << 'EOF'
SECRET_KEY=ltcontrol-prod-secret-2026
JWT_SECRET_KEY=ltcontrol-jwt-prod-secret-2026
DB_HOST=127.0.0.1
DB_PORT=3306
DB_USER=ltcontrol
DB_PASSWORD=LTctl@2026!
DB_NAME=ltcontrol
ADMIN_LOGIN=adminlt
ADMIN_PASSWORD=admin123
ADMIN_EMAIL=admin@ltcontrol.com
API_DOCS_ENABLED=true
EOF
```

### 4.6 配置 systemd 服务
```bash
cat > /etc/systemd/system/ltcontrol.service << 'EOF'
[Unit]
Description=LTControl Server
After=network.target mysql.service
Requires=mysql.service

[Service]
Type=simple
User=root
WorkingDirectory=/opt/ltcontrol
Environment=PATH=/opt/ltcontrol/venv/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin
# Web API 使用多进程 gthread；SQLite 变更由独立 ltcontrol-writer 服务处理。
Environment=PROCESS_ROLE=web
Environment=START_EMBEDDED_TCP_SERVICES=false
# 时间：2026-07-16 详细注释：手工创建 systemd 服务时也显式声明 Web worker 数；
# 影响生产启动自检，关键原因是让非脚本部署同样能拒绝 sync 多进程写入等不安全组合。
Environment=WEB_CONCURRENCY=4
LimitNOFILE=65535
ExecStart=/opt/ltcontrol/venv/bin/gunicorn --bind 0.0.0.0:6688 --workers 4 --worker-class gthread --threads 50 --backlog 2048 --keep-alive 5 --timeout 120 --access-logfile /opt/ltcontrol/logs/access.log --error-logfile /opt/ltcontrol/logs/gunicorn_error.log run:app
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable ltcontrol
systemctl start ltcontrol
```

生产环境还必须同时部署 `ltcontrol-sse`、`ltcontrol-writer` 与 `ltcontrol-tcp` 服务。建议直接使用
`tools/deploy_from_mac.sh` 或 `tools/deploy_from_windows.ps1` 自动生成四个服务；完整架构、
Nginx 配置和调优方法见 `docs/高并发架构与容量调优指南.md`。

### 4.7 配置 Nginx 反向代理
```bash
cat > /etc/nginx/sites-available/ltcontrol << 'EOF'
server {
    listen 80;
    server_name _;
    client_max_body_size 100M;

    location / {
        proxy_pass http://127.0.0.1:6688;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
EOF

ln -sf /etc/nginx/sites-available/ltcontrol /etc/nginx/sites-enabled/ltcontrol
rm -f /etc/nginx/sites-enabled/default
nginx -t && systemctl restart nginx
```

## 5. 运维命令

```bash
# 查看服务状态
systemctl status ltcontrol

# 重启服务
systemctl restart ltcontrol

# 查看应用日志
tail -f /opt/ltcontrol/logs/server.log

# 查看访问日志
tail -f /opt/ltcontrol/logs/access.log

# 查看 gunicorn 错误日志
tail -f /opt/ltcontrol/logs/gunicorn_error.log
```

## 6. API 文档

部署后可以在浏览器访问：

```text
http://8.136.101.9/swagger
```

OpenAPI JSON 地址：

```text
http://8.136.101.9/openapi.json
```

正式发布后如需关闭接口文档，在服务器修改 `/opt/ltcontrol/.env`：

```bash
API_DOCS_ENABLED=false
systemctl restart ltcontrol
```

关闭后 `/swagger`、`/api/docs`、`/openapi.json` 不再注册访问。

## 7. API 接口列表

| 功能 | 方法 | 路径 | 认证 |
|------|------|------|------|
| 服务验证 | GET | /api/verifyServer/verify | 无 |
| 登录 | POST | /api/auth/login | 无 |
| 注册 | POST | /api/auth/register | 无 |
| Token验证 | GET | /api/auth/authToken | Bearer Token |
| 发送验证码 | POST | /api/auth/forgot_password/send_code | 无 |
| 重置密码 | POST | /api/auth/forgot_password/reset | 无 |
| 隐私检查 | POST | /api/privacy/check | 无 |
| 语言包列表 | GET | /api/languages/list | 无 |
| 语言包下载 | GET | /api/languages/download/{uid} | 无 |
| 配置包列表 | GET | /api/settingConfig/list | 无 |
| 配置包下载 | GET | /api/settingConfig/download/{uid} | 无 |
| 采集数据上传 | POST | /api/dataSync/collection/upload | Bearer Token |
| 巡检数据上传 | POST | /api/dataSync/inspection/upload | Bearer Token |
| 采集记录下载 | POST | /api/dataSync/collectionRecords/download | Bearer Token |
| 巡检记录下载 | POST | /api/dataSync/inspectionRecords/download | Bearer Token |
| 上传错误日志 | POST | /api/errorLog/upload | Bearer Token |

## 8. 日志说明

日志文件位于 `/opt/ltcontrol/logs/server.log`，使用 RotatingFileHandler（10MB x 10 备份）。

日志包含：
- 所有 HTTP 请求/响应（方法、路径、状态码、来源 IP）
- 登录/注册/密码重置操作详情
- 数据同步操作（上传/下载记录数、耗时）
- 邮件发送记录
- 未处理异常完整堆栈
