import '../../data/datasources/communication/datasource_communication_base.dart';
import '../../data/datasources/communication/datasource_communication_socket_client.dart';
import '../../data/datasources/communication/datasource_communication_mock.dart';
import '../../data/datasources/communication/datasource_communication_bluetooth_client.dart';
import '../../data/datasources/communication/datasource_communication_windows_serial.dart';
import '../../data/models/device_type.dart';

/// 工厂类：根据类型创建对应通信数据源
class CommunicationFactory {
  static DataSourceCommunicationBase create(DeviceType type) {
    switch (type) {
      case DeviceType.socketClient:
        return DataSourceCommunicationSocketClient();
      case DeviceType.mock:
        return DataSourceCommunicationMock();
      case DeviceType.bluetoothClient:
        return DataSourceCommunicationBluetoothClient();
      case DeviceType.serial:
        return DataSourceCommunicationWindowsSerial();
      // 以后增加的类型在这里扩展
      // case CommunicationType.bluetoothClient:
      //   return BluetoothClientDataSource();
    }
  }
}
