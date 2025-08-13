/// 已解析的数据
class ParsedData {
  final String sourceId;
  final double value;
  final DateTime timestamp;

  ParsedData({
    required this.sourceId,
    required this.value,
    required this.timestamp,
  });

  @override
  String toString() =>
      'ParsedData(source:$sourceId, value:$value, time:$timestamp)';
}
