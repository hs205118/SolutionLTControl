/// 已解析的数据
class ParsedData {
  final double value; // 传感器值
  final DateTime timestamp;

  ParsedData({required this.value, required this.timestamp});

  @override
  String toString() => 'ParsedData(value: $value, time: $timestamp)';
}
