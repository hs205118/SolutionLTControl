# LTControlServerPy - 开发与测试指南

修改时间：2026-05-27  修改原因：Windows环境完整开发测试文档

---

## 快速开始（Windows）

### 1. 安装 Python（必须 3.9+）

如果尚未安装 Python：
```
https://www.python.org/downloads/python-3.11.0/
```
下载 `Windows installer (64-bit)`，安装时勾选 **"Add Python to PATH"**。

### 2. 创建虚拟环境并安装依赖

```powershell
cd e:\Project\SolutionLTControl\LTControlServerPy

# 方法A：运行自动脚本（推荐）
powershell -ExecutionPolicy Bypass -File setup_windows.ps1

# 方法B：手动操作
python -m venv venv_win
venv_win\Scripts\pip install -r requirements.txt -r requirements-dev.txt
```

### 3. 运行自动化测试

```powershell
# 使用脚本（推荐）
.\run_tests.bat

# 或手动
venv_win\Scripts\python -m pytest tests/ -v --tb=short

# 运行特定测试文件
venv_win\Scripts\python -m pytest tests/test_auth.py -v
venv_win\Scripts\python -m pytest tests/test_e2e_flow.py -v
```

### 4. 启动 Flask 服务器

首先确保 MySQL 已运行（见下方 MySQL 配置）：

```powershell
# 使用脚本
.\run_server.bat

# 或手动
venv_win\Scripts\activate
python run_dev.py
```

服务器启动后访问：http://127.0.0.1:6688

---

## MySQL 数据库配置

### 创建数据库
```sql
CREATE DATABASE ltcontrol CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'root'@'127.0.0.1' IDENTIFIED BY 'admin123';
GRANT ALL PRIVILEGES ON ltcontrol.* TO 'root'@'127.0.0.1';
FLUSH PRIVILEGES;
```

### `.env` 关键配置
```
DB_HOST=127.0.0.1
DB_PORT=3306
DB_USER=root
DB_PASSWORD=admin123
DB_NAME=ltcontrol
RELAY_SHARED_SECRET=replace-this-relay-secret
API_DOCS_ENABLED=true
```

---

## 测试架构

所有测试使用 **SQLite 内存数据库**，无需 MySQL：

```
tests/
├── conftest.py              # 公共 fixtures、辅助函数
├── test_auth.py             # 注册/登录/JWT 认证测试
├── test_device_registry.py  # 设备注册与绑定测试
├── test_relay_ingest.py     # 继电器数据上传 + 安全测试
├── test_measurement.py      # 测量数据查询与导出
├── test_dashboard.py        # 仪表盘接口测试
├── test_entitlement.py      # 激活码与设备授权测试
└── test_e2e_flow.py         # 端到端完整流程测试
```

### 测试覆盖

| 场景 | 测试文件 |
|------|----------|
| 用户注册（成功/重复/缺字段） | test_auth.py |
| 用户登录（密码/邮箱） | test_auth.py |
| JWT 令牌验证 | test_auth.py |
| 管理员默认账号 | test_auth.py |
| 手动创建设备 | test_device_registry.py |
| 继电器绑定 | test_device_registry.py |
| 设备隔离（用户间） | test_device_registry.py |
| 继电器数据上传（有效帧） | test_relay_ingest.py |
| HMAC 签名验证 | test_relay_ingest.py |
| 重放攻击防护 | test_relay_ingest.py |
| 时间戳容忍窗口 | test_relay_ingest.py |
| 测量数据分页查询 | test_measurement.py |
| 时间范围过滤 | test_measurement.py |
| CSV 导出 | test_measurement.py |
| 仪表盘设备最新值 | test_dashboard.py |
| 激活码使用 | test_entitlement.py |
| 设备共享授权 | test_entitlement.py |
| **端到端：继电器→数据查询** | test_e2e_flow.py |
| **端到端：设备共享流程** | test_e2e_flow.py |

---

## 继电器模拟器

### GUI 版本（推荐）

```powershell
cd e:\Project\SolutionLTControl\RelaySimulator
python relay_simulator_gui.py
```

功能：
- 服务器 URL、硬件ID、共享密钥配置
- 11字节协议帧构建与预览
- 单次发送 / 自动定时发送
- 实时日志（彩色）

### 命令行版本

```powershell
cd e:\Project\SolutionLTControl\RelaySimulator
python relay_simulator.py
```

---

## 协议帧格式

```
11字节帧：
  [0] = 0x10  帧头
  [1] = 0x08  类型
  [2] = 设备类型码
  [3] = 单位码
  [4-8] = 5位十进制数字（高位在前）
  [9] = flag = decimal_places % 5 + (5 if negative else 0)
  [10] = checksum = sum(bytes[1:10]) & 0xFF

示例：1.23 (device=1, unit=1)
  0x10 0x08 0x01 0x01 0x00 0x01 0x02 0x03 0x00 0x02 0x17
```

---

## API 接口概览

| 接口 | 方法 | 描述 |
|------|------|------|
| `/api/auth/register` | POST | 用户注册 |
| `/api/auth/login` | POST | 登录获取 JWT |
| `/api/device/create` | POST | 创建手动设备 |
| `/api/device/bind-relay` | POST | 绑定继电器 |
| `/api/device/my-devices` | GET | 获取我的设备列表 |
| `/api/relayIngest/upload` | POST | 继电器上传数据 |
| `/api/measurement/list` | GET | 查询测量数据 |
| `/api/measurement/export` | GET | 导出 CSV |
| `/api/dashboard/latest` | GET | 仪表盘最新值 |
| `/api/entitlement/activate` | POST | 激活授权码 |
| `/api/entitlement/grant-device` | POST | 设备共享授权 |
