class AppConstants {
  static const String appName = 'Data Connection System';
  static const String appVersion = '1.0.0';

  // 数据库配置
  static const String databaseName = 'sensor_data.db';
  static const int databaseVersion = 1;

  // 默认配置
  static const int defaultSocketPort = 8080;
  static const String defaultSocketHost = 'localhost';
  static const int maxRecentDataCount = 20;
  static const int defaultTimeoutSeconds = 30;

  // 图表配置
  static const int maxChartDataPoints = 1000;
  static const List<int> chartTimeRanges = [10, 30, 60, 360, 1440]; // 分钟

  // 文件路径
  static const String settingsKey = 'app_settings';
  static const String connectionConfigKey = 'connection_config';
}
