import 'package:equatable/equatable.dart';

class DataStatisticsEntity extends Equatable {
  final String dataType;
  final double maxValue;
  final double minValue;
  final double averageValue;
  final double standardDeviation;
  final int totalCount;
  final DateTime firstTimestamp;
  final DateTime lastTimestamp;
  final String unit;

  const DataStatisticsEntity({
    required this.dataType,
    required this.maxValue,
    required this.minValue,
    required this.averageValue,
    required this.standardDeviation,
    required this.totalCount,
    required this.firstTimestamp,
    required this.lastTimestamp,
    required this.unit,
  });

  factory DataStatisticsEntity.empty(String dataType, String unit) {
    final now = DateTime.now();
    return DataStatisticsEntity(
      dataType: dataType,
      maxValue: 0.0,
      minValue: 0.0,
      averageValue: 0.0,
      standardDeviation: 0.0,
      totalCount: 0,
      firstTimestamp: now,
      lastTimestamp: now,
      unit: unit,
    );
  }

  DataStatisticsEntity copyWith({
    String? dataType,
    double? maxValue,
    double? minValue,
    double? averageValue,
    double? standardDeviation,
    int? totalCount,
    DateTime? firstTimestamp,
    DateTime? lastTimestamp,
    String? unit,
  }) {
    return DataStatisticsEntity(
      dataType: dataType ?? this.dataType,
      maxValue: maxValue ?? this.maxValue,
      minValue: minValue ?? this.minValue,
      averageValue: averageValue ?? this.averageValue,
      standardDeviation: standardDeviation ?? this.standardDeviation,
      totalCount: totalCount ?? this.totalCount,
      firstTimestamp: firstTimestamp ?? this.firstTimestamp,
      lastTimestamp: lastTimestamp ?? this.lastTimestamp,
      unit: unit ?? this.unit,
    );
  }

  @override
  List<Object?> get props => [
    dataType,
    maxValue,
    minValue,
    averageValue,
    standardDeviation,
    totalCount,
    firstTimestamp,
    lastTimestamp,
    unit,
  ];

  @override
  String toString() {
    return 'DataStatisticsEntity(type: $dataType, avg: $averageValue$unit, count: $totalCount)';
  }
}
