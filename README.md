# SolutionLTControl

面向测量仪器（数据采集设备）的三端一体数据管理平台：**手机/桌面端（Flutter）+  服务端（Python/Flask）**，支持设备通过串口/蓝牙直连采集，也支持通过中转设备（Air780EP 等 4G DTU 模块）远程上报数据，并在服务端统一存储、同步、可视化与会员/激活管理。

> 本 README 为 2026-07-16 整理版，替换此前误提交为运维排障记录的旧版本。内容如有过时，以 `docs/` 与 `LTControlServerPy/docs/` 下对应文档为准。

---

## 项目结构

| 目录 | 说明 | 技术栈 |
|---|---|---|
| `LTControlServerPy/` | 服务端，提供用户认证、数据同步、数据看板、会员/激活/计费、后台管理等全部服务端能力 | Python 3.12 / Flask / MySQL / Redis / Gunicorn |
| `solutionltcontrol/` | 手机与桌面客户端，支持 Android / iOS / HarmonyOS / Windows / macOS / Linux / Web | Flutter |
| `LTControlWPF.zip` | 以前的项目，该项目已放弃，不再使用，只是保留压缩文件备份 |
| `relay_simulator/` | 中转设备（Air780EP 等）行为模拟器，用于压测和联调，无需真实硬件 | Flutter |
| `ComTest/`、`SolutionLTControlHelp/` | 历史遗留/辅助工具，非当前主线开发对象 | C# |

## 文档索引

文档分散在几个目录里，按用途查找：

| 我想找… | 去哪里看 |
|---|---|
| 服务端整体介绍、技术栈、API 一览 | `LTControlServerPy/DEVELOPMENT_GUIDE.md`、`LTControlServerPy/docs/deployment.md` |
| 服务端如何部署上线 | `LTControlServerPy/docs/deployment.md` |
| 高并发架构设计与容量调优 | `LTControlServerPy/docs/高并发架构与容量调优指南.md` |
| 数据库表结构 | `LTControlServerPy/docs/database_schema.md` |
| 数据同步 API 细节 | `LTControlServerPy/docs/api_data_sync.md` |
| TCP 中转协议（Air780EP 等设备对接） | `LTControlServerPy/TCP_RELAY_PROTOCOL.md` |
| 反向代理/限流安全基线 | `LTControlServerPy/docs/security-reverse-proxy.md` |
| 面向最终用户/管理员的操作手册 | `LTControlServerPy/meterhelper-manual/`（服务端 `/help` 路由在线提供，含中英文） |
| 当前系统功能测试矩阵（含已知缺陷） | `docs/当前系统功能测试矩阵_2026-07-10.md` |
| 三端代码审计与优化清单 | `docs/优化清单_三端代码审计.md` |
| 单项功能需求的历史记录 | `需求/` 目录（按功能命名，逐条记录） |

> 文档结构本身也在整理中，见根目录 `文档整理与更新建议.md`（如已生成），列出了哪些文档已过时、哪些已合并。

## 快速开始

### 服务端

```bash
cd LTControlServerPy
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
cp .env.example .env   # 如无此文件，参考 docs/deployment.md 的环境变量清单自行创建
python run_dev.py
```

生产部署（多进程 + Redis Streams 分区写入 + 独立 SSE/writer/TCP 服务）请务必参考 `LTControlServerPy/docs/deployment.md` 与 `LTControlServerPy/docs/高并发架构与容量调优指南.md`，不要只用开发模式的单进程方式上线。

### 手机/桌面客户端（Flutter）

```bash
cd solutionltcontrol
flutter pub get
flutter run
```


### 中转设备模拟器

```bash
cd relay_simulator
flutter pub get
flutter run
```

## 已知问题与技术债

在做进一步开发前建议先看：

- `docs/优化清单_三端代码审计.md` —— 三端代码审计清单，含安全、稳定性、架构问题及优先级
- `docs/当前系统功能测试矩阵_2026-07-10.md` —— 当前功能覆盖与已知缺陷

## 备注

- 仓库内 `.env` 不应提交到版本库，务必确认 `.gitignore` 已覆盖。
- 涉及数据库密码、密钥等敏感信息，不要写入本 README 或任何提交到仓库的文档，统一放在服务器本地 `.env` 中管理。
