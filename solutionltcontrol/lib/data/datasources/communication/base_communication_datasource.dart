import 'dart:async';

/// 定义通信数据源的基础接口
/// 所有通信方式都必须实现这个接口
abstract class BaseCommunicationDataSource {
  /// 数据流，所有收到的数据以字节数组形式输出
  Stream<List<int>> get dataStream;

  /// 建立连接
  /// [config] 存放不同通信方式的配置信息
  /// 返回 true 表示连接成功
  Future<bool> connect(Map<String, dynamic> config);

  /// 断开连接
  Future<void> disconnect();

  /// 当前是否已连接
  bool get isConnected;

  ///发送数据
  Future<void> send(List<int> data);
}
