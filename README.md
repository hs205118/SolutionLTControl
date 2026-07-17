# SolutionLTControl

面向测量仪器的数据采集与管理平台，当前核心由两部分组成：

- `LTControlServerPy/`：Python/Flask 服务端；
- `solutionltcontrol/`：Flutter 手机端和电脑端统一客户端。

## 项目边界

| 路径 | 状态 |
|---|---|
| `LTControlServerPy/` | 核心，重点维护 |
| `solutionltcontrol/` | 核心，重点维护 |
| `LTControlWPF.zip` | 以前的 WPF 代码，仅备份，不再考虑 |
| `relay_simulator/` | 中转协议联调和性能测试辅助工具 |
| `SolutionLTControlHelp/`、`ComTest/` | 辅助/历史工具，默认忽略 |

## 文档

全部项目文档已统一到 [`docs/`](docs/README.md)：

- [项目范围与架构](docs/00-项目总览/项目范围与代码边界.md)
- [系统功能总览](docs/02-功能说明/系统功能总览.md)
- [服务端部署](docs/03-部署运维/服务端部署.md)
- [AI 辅助开发入口](docs/04-AI辅助/README.md)
- [测试策略](docs/05-测试验证/测试策略与入口.md)
- [需求文档中心](docs/需求/README.md)
- [需求文档评审](docs/需求/99-评审/需求文档评审与整改建议.md)

## 快速开始

### 服务端

```bash
cd LTControlServerPy
python -m venv .venv
# Windows: .venv\\Scripts\\activate
# Linux/macOS: source .venv/bin/activate
pip install -r requirements.txt -r requirements-dev.txt
python run_dev.py
```

### Flutter 客户端

```bash
cd solutionltcontrol
flutter pub get
flutter run
```

生产部署、Redis Streams writer、独立 TCP 进程、Nginx 和容量配置必须以 `docs/03-部署运维/` 为准。

## 安全

仓库和文档不得保存真实密码、Token、共享密钥、生产服务器 IP、数据库文件、日志、测量报告或用户数据。生产环境必须覆盖所有默认口令并启用 HTTPS。
