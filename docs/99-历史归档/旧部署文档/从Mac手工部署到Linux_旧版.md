# LTControlServerPy 从 Mac 手动部署到 Linux 服务器教程

> **文档状态**：当前参考，已脱敏  
> **评审日期**：2026-07-17  
> **适用范围**：项目文档  
> **整理说明**：从原 doc 目录迁入。  

本文基于当前仓库的 `LTControlServerPy` 项目整理，适用于在这台 Mac 上打包代码、上传到 Linux 服务器、重启网站，并提供一键部署脚本。

当前项目约定：
- 本地项目目录：`/Volumes/E/Project/SolutionLTControl/LTControlServerPy`
- Linux 部署目录：`/opt/ltcontrol`
- systemd 服务名：`ltcontrol`
- Gunicorn 端口：`6688`
- 线上访问地址示例：`http://<SERVER_HOST>`
- 验证接口：`/api/verifyServer/verify`

> 注意：服务器上的 `.env` 保存数据库密码、密钥等配置。部署脚本默认不会上传本地 `.env`，也不会覆盖服务器已有 `.env`。

---

## 一、准备工作

### 1. 确认 Mac 已有命令

打开 Mac 终端，执行：

```bash
which ssh
which scp
which tar
which curl
```

每条命令都应该输出一个路径，例如 `/usr/bin/ssh`。

### 2. 确认可以 SSH 登录服务器

```bash
ssh root@<SERVER_HOST>
```

如果服务器 SSH 端口不是 `22`，例如是 `2222`：

```bash
ssh -p 2222 root@<SERVER_HOST>
```

能登录后输入：

```bash
exit
```

退回 Mac 终端。

---

## 二、在本地将代码打包

### 1. 进入服务端项目目录

```bash
cd /Volumes/E/Project/SolutionLTControl/LTControlServerPy
```

### 2. 打包源码

```bash
tar -czf /tmp/ltcontrol_deploy.tar.gz \
  --exclude='./venv' \
  --exclude='./.env' \
  --exclude='./logs' \
  --exclude='./uploads' \
  --exclude='./error_logs' \
  --exclude='./.pytest_cache' \
  --exclude='*/__pycache__' \
  --exclude='*.pyc' \
  .
```

这条命令会生成：

```bash
/tmp/ltcontrol_deploy.tar.gz
```

它只包含项目源码和依赖清单，不包含本地虚拟环境、日志、上传文件和本地 `.env`。

### 3. 检查压缩包是否生成

```bash
ls -lh /tmp/ltcontrol_deploy.tar.gz
```

能看到文件大小，就说明打包成功。

---

## 三、用 Mac 上传文件到 Linux 服务器

### 1. 上传压缩包

```bash
scp /tmp/ltcontrol_deploy.tar.gz root@<SERVER_HOST>:/tmp/ltcontrol_deploy.tar.gz
```

如果 SSH 端口不是 `22`：

```bash
scp -P 2222 /tmp/ltcontrol_deploy.tar.gz root@<SERVER_HOST>:/tmp/ltcontrol_deploy.tar.gz
```

### 2. 登录服务器

```bash
ssh root@<SERVER_HOST>
```

如果 SSH 端口不是 `22`：

```bash
ssh -p 2222 root@<SERVER_HOST>
```

---

## 四、在 Linux 服务器上部署并重启网站

以下命令在 SSH 登录后的 Linux 服务器终端里执行。

### 1. 创建目录

```bash
mkdir -p /opt/ltcontrol
mkdir -p /opt/ltcontrol/logs /opt/ltcontrol/uploads /opt/ltcontrol/error_logs
```

### 2. 首次部署时创建 `.env`

如果服务器已经有 `/opt/ltcontrol/.env`，不要重复执行本步骤。

```bash
cat > /opt/ltcontrol/.env << 'EOF'
SECRET_KEY=请改成生产环境随机密钥
JWT_SECRET_KEY=请改成生产环境JWT随机密钥
DB_HOST=127.0.0.1
DB_PORT=3306
DB_USER=ltcontrol
DB_PASSWORD=请改成数据库密码
DB_NAME=ltcontrol
ADMIN_LOGIN=<ADMIN_LOGIN>
ADMIN_PASSWORD=<STRONG_RANDOM_PASSWORD>
ADMIN_EMAIL=admin@ltcontrol.com
EOF
```

### 3. 备份旧代码并解压新代码

```bash
mkdir -p /opt/ltcontrol/deploy_backups/$(date +%Y%m%d_%H%M%S)
BACKUP_DIR=$(ls -td /opt/ltcontrol/deploy_backups/* | head -1)

find /opt/ltcontrol -mindepth 1 -maxdepth 1 \
  ! -name '.env' \
  ! -name 'venv' \
  ! -name 'logs' \
  ! -name 'uploads' \
  ! -name 'error_logs' \
  ! -name 'deploy_backups' \
  -exec mv {} "$BACKUP_DIR"/ \;

tar -xzf /tmp/ltcontrol_deploy.tar.gz -C /opt/ltcontrol
```

### 4. 创建虚拟环境并安装依赖

```bash
cd /opt/ltcontrol

if [ ! -x /opt/ltcontrol/venv/bin/python ]; then
  python3 -m venv /opt/ltcontrol/venv
fi

/opt/ltcontrol/venv/bin/python -m pip install --upgrade pip
/opt/ltcontrol/venv/bin/pip install -r /opt/ltcontrol/requirements.txt
```

### 5. 创建或更新 systemd 服务

```bash
cat > /etc/systemd/system/ltcontrol.service << 'EOF'
[Unit]
Description=LTControl Server
After=network.target mysql.service

[Service]
Type=simple
User=root
WorkingDirectory=/opt/ltcontrol
Environment=PATH=/opt/ltcontrol/venv/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin
ExecStart=/opt/ltcontrol/venv/bin/gunicorn --bind 0.0.0.0:6688 --workers 4 --timeout 120 --access-logfile /opt/ltcontrol/logs/access.log --error-logfile /opt/ltcontrol/logs/gunicorn_error.log run:app
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
```

### 6. 重启网站

```bash
systemctl daemon-reload
systemctl enable ltcontrol
systemctl restart ltcontrol
systemctl status ltcontrol --no-pager
```

如果看到 `active (running)`，说明服务已经启动。

### 7. 在服务器本机验证

```bash
curl http://127.0.0.1:6688/api/verifyServer/verify
```

正常结果类似：

```json
{"message":"VerifyPass","success":true}
```

### 8. 退出服务器，并在 Mac 上验证公网访问

```bash
exit
```

回到 Mac 终端后执行：

```bash
curl -k -L http://<SERVER_HOST>/api/verifyServer/verify
```

正常也应该返回：

```json
{"message":"VerifyPass","success":true}
```

---

## 五、一键部署脚本

脚本位置：

```bash
/Volumes/E/Project/SolutionLTControl/LTControlServerPy/tools/deploy_from_mac.sh
```

### 1. 默认一键部署

在 Mac 终端执行：

```bash
cd /Volumes/E/Project/SolutionLTControl
LTControlServerPy/tools/deploy_from_mac.sh
```

脚本会自动执行：
1. 在 Mac 上打包 `LTControlServerPy`
2. 上传压缩包到 Linux 服务器 `/tmp`
3. 登录服务器
4. 保留服务器 `.env/venv/logs/uploads/error_logs`
5. 替换项目代码
6. 安装/更新 Python 依赖
7. 写入并重启 `ltcontrol.service`
8. 在服务器本机访问 `http://127.0.0.1:6688/api/verifyServer/verify`
9. 在 Mac 上访问公网验证接口，并自动跟随 HTTP 到 HTTPS 的跳转

### 2. 指定服务器参数

如果服务器 IP、用户、目录或端口不同，可以这样执行：

```bash
REMOTE_HOST=你的服务器IP \
REMOTE_USER=root \
REMOTE_DIR=/opt/ltcontrol \
SERVICE_NAME=ltcontrol \
APP_PORT=6688 \
PUBLIC_URL=http://你的服务器IP \
LTControlServerPy/tools/deploy_from_mac.sh
```

### 3. 指定 SSH 端口

```bash
SSH_PORT=2222 LTControlServerPy/tools/deploy_from_mac.sh
```

### 4. 使用 SSH 私钥

```bash
SSH_OPTS="-i ~/.ssh/你的私钥文件" LTControlServerPy/tools/deploy_from_mac.sh
```

如果私钥路径里有空格，建议不要使用有空格的路径。

### 5. 使用密码交互登录

脚本默认会先检查 SSH 免密登录，适合一键部署。如果你暂时还没有配置 SSH key，想手动输入密码，可以执行：

```bash
SSH_PREFLIGHT=0 LTControlServerPy/tools/deploy_from_mac.sh
```

更推荐配置 SSH key：

```bash
ssh-copy-id -p 22 root@<SERVER_HOST>
```

### 6. 运行时传入服务器密码

如果 Mac 已安装 `sshpass`，也可以运行时传入密码完成非交互部署：

```bash
SSH_PASSWORD='你的服务器密码' LTControlServerPy/tools/deploy_from_mac.sh
```

不要把服务器密码直接写进脚本文件，避免密码进入仓库、备份或提交历史。

### 7. 公网 HTTPS 证书校验

当前示例使用 IP 访问，服务器可能会从 HTTP 跳转到 HTTPS，但 HTTPS 证书通常不是签给 IP 的。脚本默认 `CURL_INSECURE=1`，会在最后公网验证时允许这种情况。

如果以后换成正式域名和有效证书，可以关闭：

```bash
CURL_INSECURE=0 PUBLIC_URL=https://你的域名 LTControlServerPy/tools/deploy_from_mac.sh
```

### 8. 首次部署时上传 `.env`

默认脚本不会上传本地 `.env`。如果是新服务器，服务器上还没有 `/opt/ltcontrol/.env`，可以准备一个生产环境 env 文件，例如：

```bash
/tmp/ltcontrol.prod.env
```

然后执行：

```bash
DEPLOY_ENV_FILE=/tmp/ltcontrol.prod.env LTControlServerPy/tools/deploy_from_mac.sh
```

这样会把该文件上传并写入服务器：

```bash
/opt/ltcontrol/.env
```

---

## 六、常用运维命令

以下命令在 Linux 服务器上执行。

### 查看服务状态

```bash
systemctl status ltcontrol --no-pager
```

### 重启服务

```bash
systemctl restart ltcontrol
```

### 停止服务

```bash
systemctl stop ltcontrol
```

### 查看应用日志

```bash
tail -f /opt/ltcontrol/logs/server.log
```

### 查看 Gunicorn 错误日志

```bash
tail -f /opt/ltcontrol/logs/gunicorn_error.log
```

### 查看访问日志

```bash
tail -f /opt/ltcontrol/logs/access.log
```

### 查看最近 100 行 systemd 日志

```bash
journalctl -u ltcontrol -n 100 --no-pager
```

---

## 七、常见问题

### 1. SSH 连接失败

先测试：

```bash
ssh root@<SERVER_HOST>
```

如果端口不是 `22`，加 `-p`：

```bash
ssh -p 2222 root@<SERVER_HOST>
```

确认安全组、防火墙、服务器 SSH 服务是否允许当前 Mac 连接。

### 2. 脚本提示服务器 `.env` 不存在

说明服务器还没有生产配置。先在服务器创建 `/opt/ltcontrol/.env`，或用：

```bash
DEPLOY_ENV_FILE=/tmp/ltcontrol.prod.env LTControlServerPy/tools/deploy_from_mac.sh
```

### 3. `systemctl status ltcontrol` 不是 running

查看错误：

```bash
journalctl -u ltcontrol -n 100 --no-pager
tail -n 100 /opt/ltcontrol/logs/gunicorn_error.log
tail -n 100 /opt/ltcontrol/logs/server.log
```

常见原因是数据库密码错误、MySQL 未启动、Python 依赖安装失败或 `.env` 配置缺失。

### 4. 服务器本机验证成功，但公网访问失败

先在服务器本机检查：

```bash
curl http://127.0.0.1:6688/api/verifyServer/verify
```

如果本机成功，公网失败，通常是 Nginx 或安全组问题。检查 Nginx：

```bash
nginx -t
systemctl status nginx --no-pager
```

Nginx 反向代理示例：

```nginx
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
        proxy_read_timeout 120s;
    }
}
```

---

## 八、首次部署服务器依赖参考

如果服务器是全新的 Ubuntu/Debian，先安装基础依赖：

```bash
apt update
apt install -y python3 python3-venv python3-pip python3-dev mysql-server nginx curl
```

创建数据库：

```bash
mysql -u root -p
```

进入 MySQL 后执行：

```sql
CREATE DATABASE IF NOT EXISTS ltcontrol CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'ltcontrol'@'localhost' IDENTIFIED BY '请改成数据库密码';
GRANT ALL PRIVILEGES ON ltcontrol.* TO 'ltcontrol'@'localhost';
FLUSH PRIVILEGES;
```

然后回到 Linux 命令行继续部署。
