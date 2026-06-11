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
