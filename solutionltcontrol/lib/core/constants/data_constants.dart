class DataConstants {
  // 数据类型
  static const String sensorDataType = 'sensor_data';
  static const String temperatureDataType = 'temperature';
  static const String humidityDataType = 'humidity';
  static const String pressureDataType = 'pressure';

  // 单位
  static const String voltageUnit = 'V';
  static const String currentUnit = 'A';
  static const String temperatureUnit = '°C';
  static const String humidityUnit = '%';
  static const String pressureUnit = 'Pa';

  // 解析配置
  static const int defaultDataPacketSize = 4; // 字节
  static const int maxDataPacketSize = 1024; // 字节
}

enum CommunicationType {
  socketServer,
  socketClient,
  bluetoothServer,
  bluetoothClient,
  serial,
}

enum ConnectionStatus { disconnected, connecting, connected, error }
