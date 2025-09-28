import 'dart:async';

/// 定义通信数据源的基础接口
/// 所有通信方式都必须实现这个接口

/// 基础通信数据源（单连接或 server 管理层）
abstract class BaseCommunicationDataSource {
  /// 输出原始字节数据流（来自各个客户端/设备的原始 bytes）
  Stream<List<int>> get dataStream;

  /// 建立连接（或启动监听）
  Future<bool> connect(Map<String, dynamic> config);

  /// 断开/停止
  Future<void> disconnect();

  /// 是否已启动
  bool get isConnected;

  /// 发送数据（对支持发送的实现）
  Future<void> send(List<int> data);

  String getDeviceName();

  int getDeviceCode();
}
