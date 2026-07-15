# MeterHelper 中转设备模拟器

这是 Flutter 版中转设备模拟器，界面按旧 `RelaySimulator` 中转设备模拟器思路迁移，并支持手机端同时模拟多个硬件 ID。

## 功能

- 服务器地址：默认 `https://meterhelper.cn`，可修改并保存。
- 共享密钥：默认 `LTControlRelaySecret2026`，可修改并保存。
- 多硬件 ID：点击“添加硬件 ID”创建多个配置卡片，配置会持久保存。
- 每个硬件配置独立支持：
  - 硬件 ID
  - 设备类型码
  - 单位码
  - 数值整数
  - 小数位
  - 负值
  - 随机数值
  - 发送间隔
  - 发送一帧
  - 启动/停止自动发送
- 多个配置卡可以同时启动，模拟多个 AIR780EP 中转设备并行上传数据。
- 批量测试页签：
  - 使用账号密码登录服务器（密码不落盘）。
  - 从 `861234567890001` 起批量创建、绑定并激活设备，下一批自动续号。
  - 自动为全部设备启动远程测量，并发送合法的随机 LT 数据帧。
  - 支持发送间隔、客户端最大并发、暂停/继续和结束测试。
  - 全局和每台设备分别统计请求、成功、失败、跳过、进行中数量及平均/最大延迟，便于与服务端累计数逐台比对。
  - 使用固定数量的闭环 worker 持续提交数据；每个 worker 在请求完成后等待配置间隔再发送，避免旧版“整轮未完成便跳过全部设备”的虚高跳过计数。
  - 显示当前进行中和峰值并发，可直接验证客户端实际达到的并发量。
  - 保留带时间、设备、会话、HTTP 状态、错误码、耗时和异常信息的核心日志，可导出 JSON 诊断包交给 AI 分析（不含密码和共享密钥）。
  - 结束时可选择保存每台设备的报告；默认清理压测会话，便于重复测试。

## 运行

```bash
flutter pub get
flutter run
```

## 构建 Android Debug 包

```bash
flutter build apk --debug
```

产物：

```text
build/app/outputs/flutter-apk/app-debug.apk
```

## 生产测试硬件 ID

`AIR780EP_HANSEN_001` 已绑定账号，可直接用于测试 `meterhelper.cn` 数据链路。

## 辅助命令行工具

保留 `tools/relay_simulator.py` 作为自动化冒烟测试工具：

```bash
python3 tools/relay_simulator.py \
  --server https://meterhelper.cn \
  --hardware-id AIR780EP_HANSEN_001 \
  --value 26.39 \
  --send-once \
  --verify-latest \
  --verbose
```
