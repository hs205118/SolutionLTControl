# LTControlServerPy 部署教程

## 一、项目简介

LTControlServerPy 是 LTControlServer 的 Python 重写版本，使用 Flask + MySQL 实现，完整兼容原有手机端所有 API 接口。

技术栈：
- Python 3.9+
- Flask 3.x
- SQLAlchemy + PyMySQL
- JWT 认证
- Bootstrap 5 管理后台

---

## 二、Windows 部署

### 1. 安装 Python

下载并安装 Python 3.9+：https://www.python.org/downloads/

安装时勾选 "Add Python to PATH"。

### 2. 安装 MySQL

下载并安装 MySQL 8.0+：https://dev.mysql.com/downloads/mysql/

安装后创建数据库：

```sql
CREATE DATABASE ltcontrol CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
```

### 3. 部署项目

```powershell
# 进入项目目录
cd LTControlServerPy

# 创建虚拟环境
python -m venv venv
venv\Scripts\activate

# 安装依赖
pip install -r requirements.txt
```

### 4. 配置

编辑 `.env` 文件，修改数据库连接信息：

```env
DB_HOST=127.0.0.1
DB_PORT=3306
DB_USER=root
DB_PASSWORD=your_password
DB_NAME=ltcontrol
```

### 5. 启动

开发模式：
```powershell
python run.py
```

生产模式（使用 waitress）：
```powershell
pip install waitress
python -c "from waitress import serve; from app import create_app; serve(create_app(), host='0.0.0.0', port=6688)"
```

### 6. Windows 服务化（可选）

使用 NSSM (Non-Sucking Service Manager) 创建 Windows 服务：

```powershell
# 下载 nssm：https://nssm.cc/download
nssm install LTControlServerPy "C:\path\to\LTControlServerPy\venv\Scripts\python.exe" "C:\path\to\LTControlServerPy\run.py"
nssm start LTControlServerPy
```

---

## 三、Linux 部署

### 1. 安装依赖

```bash
# Ubuntu/Debian
sudo apt update
sudo apt install python3 python3-venv python3-pip mysql-server

# CentOS/RHEL
sudo yum install python3 python3-pip mysql-server
```

### 2. 创建数据库

```bash
sudo mysql -u root -p
```

```sql
CREATE DATABASE ltcontrol CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'ltcontrol'@'localhost' IDENTIFIED BY 'your_password';
GRANT ALL PRIVILEGES ON ltcontrol.* TO 'ltcontrol'@'localhost';
FLUSH PRIVILEGES;
```

### 3. 部署项目

```bash
cd /opt
# 将 LTControlServerPy 目录复制到服务器
cp -r LTControlServerPy /opt/

cd /opt/LTControlServerPy
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
```

### 4. 配置

编辑 `.env`：

```env
DB_HOST=127.0.0.1
DB_PORT=3306
DB_USER=ltcontrol
DB_PASSWORD=your_password
DB_NAME=ltcontrol
```

### 5. 使用 Gunicorn 启动

```bash
source venv/bin/activate
gunicorn -w 4 -b 0.0.0.0:6688 --timeout 120 "app:create_app()"
```

### 6. Systemd 服务

创建服务文件 `/etc/systemd/system/ltcontrol.service`：

```ini
[Unit]
Description=LTControlServerPy
After=network.target mysql.service

[Service]
Type=simple
User=www-data
WorkingDirectory=/opt/LTControlServerPy
Environment="PATH=/opt/LTControlServerPy/venv/bin"
ExecStart=/opt/LTControlServerPy/venv/bin/gunicorn -w 4 -b 0.0.0.0:6688 --timeout 120 "app:create_app()"
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
```

启用并启动：

```bash
sudo systemctl daemon-reload
sudo systemctl enable ltcontrol
sudo systemctl start ltcontrol
sudo systemctl status ltcontrol
```

### 7. Nginx 反向代理（推荐）

```nginx
server {
    listen 80;
    server_name your-domain.com;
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

## 四、首次启动

系统首次启动时会自动：
1. 创建所有数据库表
2. 初始化角色数据（管理员、普通用户）
3. 创建默认管理员账号：
   - 用户名：`admin`
   - 密码：`admin123`

**请在首次登录后立即修改管理员密码。**

---

## 五、手机端配置

在手机端应用 solutionltcontrol 中：
1. 进入设置 > 服务器地址
2. 输入服务器地址，例如：`http://your-server-ip:6688`
3. 点击验证确认连接成功

---

## 六、目录结构

```
LTControlServerPy/
├── run.py              # 启动入口
├── app.py              # Flask 应用工厂
├── config.py           # 配置文件
├── extensions.py       # 扩展初始化
├── utils.py            # JWT/MD5 工具
├── requirements.txt    # Python 依赖
├── .env                # 环境变量配置
├── models/             # 数据库模型
│   ├── base.py         # 基础模型
│   ├── user.py         # 用户/角色/菜单
│   ├── data.py         # 数据采集/巡检
│   ├── config.py       # 语言/配置
│   └── log.py          # 日志
├── api/                # 手机端 API 接口
│   ├── auth.py         # 认证 API
│   ├── data_sync.py    # 数据同步 API
│   ├── languages.py    # 语言包 API
│   ├── setting_config.py # 配置 API
│   ├── privacy.py      # 隐私版本 API
│   ├── verify_server.py # 服务器验证 API
│   ├── error_log.py    # 错误日志上传 API
│   └── user_api.py     # 用户 Profile API
├── admin/              # 管理后台
│   └── views.py        # 管理后台视图
├── templates/          # HTML 模板
├── uploads/            # 上传文件存储
└── error_logs/         # 错误日志文件存储
```
