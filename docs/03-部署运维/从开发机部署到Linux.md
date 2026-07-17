# 从开发机部署 LTControlServerPy 到 Linux

> **文档状态**：当前有效  
> **更新日期**：2026-07-17  
> **适用范围**：从 Windows、macOS 或 Linux 开发机发布 `LTControlServerPy`

## 1. 推荐方式

优先使用仓库内脚本：

```text
LTControlServerPy/tools/deploy_from_mac.sh
LTControlServerPy/tools/deploy_from_windows.ps1
```

两套脚本围绕同一生产拓扑工作：Web、SSE、测量 writer 和 TCP 中转四个 systemd 服务。旧版只重启 `ltcontrol.service` 的手工教程已经归档，不能再作为完整生产部署流程。

## 2. 发布前检查

在开发机确认：

```bash
cd <REPO>/LTControlServerPy
python -m pytest -q
```

至少还应完成：

- 确认当前 Git 分支和提交；
- 检查数据库结构变化及回滚方案；
- 确认服务器 `.env`、MySQL、Redis 和磁盘空间；
- 不把本地 `.env`、虚拟环境、日志、上传文件、测试数据库打进代码包；
- 记录发布版本、时间和执行人。

## 3. 脚本发布

### macOS/Linux

```bash
cd <REPO>/LTControlServerPy
chmod +x tools/deploy_from_mac.sh

SERVER_HOST=<SERVER_HOST> \
SERVER_USER=<SSH_USER> \
SSH_PORT=<SSH_PORT> \
REMOTE_DIR=/opt/ltcontrol \
./tools/deploy_from_mac.sh
```

需要在首次部署时提供安全环境变量文件，可设置：

```bash
DEPLOY_ENV_FILE=<LOCAL_SECURE_ENV_FILE>
```

### Windows PowerShell

```powershell
cd <REPO>\LTControlServerPy

$env:SERVER_HOST = "<SERVER_HOST>"
$env:SERVER_USER = "<SSH_USER>"
$env:SSH_PORT = "<SSH_PORT>"
$env:REMOTE_DIR = "/opt/ltcontrol"

powershell -ExecutionPolicy Bypass -File .\tools\deploy_from_windows.ps1
```

首次部署同样可以设置：

```powershell
$env:DEPLOY_ENV_FILE = "<LOCAL_SECURE_ENV_FILE>"
```

实际变量名和默认值以两个脚本顶部声明为准。执行前先阅读脚本，尤其不要误用数据库重置参数。

## 4. 脚本执行的关键动作

当前脚本会：

1. 打包源码并排除 `.env`、虚拟环境、缓存、日志和运行数据；
2. 上传到服务器临时目录；
3. 保留或按明确参数更新服务器 `.env`；
4. 强制设置生产一致性参数：Redis Stream 写入、分布式协调、关闭 Web 内嵌 TCP；
5. 停止 Web、SSE、writer、TCP 四个服务；
6. 备份旧代码，保留数据、日志、上传目录和部署备份；
7. 更新虚拟环境依赖；
8. 写入四个 systemd 服务；
9. 按依赖顺序启动并调用验证接口；
10. 检查 Redis 和服务状态。

## 5. 必须手工确认的内容

自动脚本不能替代以下确认：

- Nginx 域名、TLS 证书及 SSE 路由；
- 防火墙只开放必要端口；
- MySQL/Redis 不暴露公网；
- 服务运行用户及目录权限符合最小权限原则；
- 数据库备份已经可恢复；
- Flutter 客户端当前服务器地址和协议版本正确；
- 测量报告文件目录有足够容量并纳入备份。

## 6. 发布后验证

```bash
ssh -p <SSH_PORT> <SSH_USER>@<SERVER_HOST>

systemctl is-active ltcontrol
systemctl is-active ltcontrol-sse
systemctl is-active ltcontrol-writer
systemctl is-active ltcontrol-tcp

curl -fsS http://127.0.0.1:6688/api/verifyServer/verify
curl -fsS http://127.0.0.1:6688/api/verifyServer/concurrency
```

然后从外网和真实客户端验证：

1. HTTPS 页面与登录；
2. 普通 API；
3. SSE/实时数据；
4. TCP 中转设备接入；
5. 数据上传、查询和报告下载；
6. 服务重启后的会话和缓存一致性。

## 7. 手工打包仅用于排障

脚本无法使用时，可以临时手工生成源码包：

```bash
cd <REPO>/LTControlServerPy

tar -czf /tmp/ltcontrol_deploy.tar.gz \
  --exclude='./venv' \
  --exclude='./venv_win' \
  --exclude='./.env' \
  --exclude='./logs' \
  --exclude='./uploads' \
  --exclude='./error_logs' \
  --exclude='./data' \
  --exclude='./instance' \
  --exclude='./.pytest_cache' \
  --exclude='*/__pycache__' \
  --exclude='*.pyc' \
  .
```

手工上传后不要只创建单个 Gunicorn 服务；systemd 拓扑应以部署脚本生成内容和 [服务端部署](服务端部署.md) 为准。

## 8. 回滚

发现严重问题时：

```bash
sudo systemctl stop ltcontrol ltcontrol-sse ltcontrol-writer ltcontrol-tcp
```

恢复上一版代码和匹配的数据结构后，按顺序启动：

```bash
sudo systemctl start ltcontrol-writer
sudo systemctl start ltcontrol-tcp
sudo systemctl start ltcontrol-sse
sudo systemctl start ltcontrol
```

回滚完成后重复全部本机接口和真实客户端验证。
