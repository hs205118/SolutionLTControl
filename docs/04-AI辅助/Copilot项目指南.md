# SolutionLTControl — Copilot 项目指南

## 当前范围

- 核心服务端：`LTControlServerPy/`
- 核心手机/电脑客户端：`solutionltcontrol/`
- 旧 `LTControlWPF.zip` 只备份，不分析、不修改、不测试
- `relay_simulator/` 仅联调和压测
- `SolutionLTControlHelp/`、`ComTest/` 默认忽略

## 开发规则

1. 开始前阅读 `docs/04-AI辅助/项目上下文.md` 和对应需求。
2. 保持服务端与 Flutter 的接口、字段、错误码和同步语义一致。
3. 数据链路优先保证不重复、不丢失、顺序和成功响应语义。
4. 支持注释的代码改动附近添加 `修改时间` 和 `修改原因`。
5. 不提交密码、Token、共享密钥、生产 IP、日志、数据库、报告和真实数据。
6. 服务端优先运行目标 `pytest`；Flutter 优先运行 `flutter analyze` 和 `flutter test`。
7. 不使用 WPF 类名或旧三端文档作为当前电脑端实现依据。
