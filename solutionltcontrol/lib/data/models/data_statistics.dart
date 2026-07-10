class DataStatistics {
  final double maxValue;
  final double minValue;
  final double avgValue;
  final int totalCount;
  final DateTime lastUpdate;
  final String dataType;

  const DataStatistics({
    required this.maxValue,
    required this.minValue,
    required this.avgValue,
    required this.totalCount,
    required this.lastUpdate,
    required this.dataType,
  });

  factory DataStatistics.empty(String dataType) => DataStatistics(
        maxValue: 0,
        minValue: 0,
        avgValue: 0,
        totalCount: 0,
        lastUpdate: DateTime.now(),
        dataType: dataType,
      );
}
