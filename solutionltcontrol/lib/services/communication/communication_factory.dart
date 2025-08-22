import '../../data/datasources/communication/base_communication_datasource.dart';
import '../../data/datasources/communication/socket_client_datasource.dart';
import '../../data/datasources/communication/mock_communication_datasource.dart';
import '../../data/datasources/communication/bluetooth_client_datasource.dart';
import '../../data/models/device_type.dart';

/// 工厂类：根据类型创建对应通信数据源
class CommunicationFactory {
  static BaseCommunicationDataSource create(DeviceType type) {
    switch (type) {
      case DeviceType.socketClient:
        return SocketClientDataSource();
      case DeviceType.mock:
        return MockCommunicationDataSource();
      case DeviceType.bluetoothClient:
        return BluetoothClientDataSource();
      // 以后增加的类型在这里扩展
      // case CommunicationType.bluetoothClient:
      //   return BluetoothClientDataSource();
    }
  }
}
