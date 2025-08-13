import 'package:equatable/equatable.dart';

class SensorData extends Equatable {
  final String id;
  final double value;
  final String unit;
  final String dataType;
  final DateTime timestamp;
  final String source;
  final bool isValid;
  final Map<String, dynamic>? metadata;

  const SensorData({
    required this.id,
    required this.value,
    required this.unit,
    required this.dataType,
    required this.timestamp,
    required this.source,
    this.isValid = true,
    this.metadata,
  });

  SensorData copyWith({
    String? id,
    double? value,
    String? unit,
    String? dataType,
    DateTime? timestamp,
    String? source,
    bool? isValid,
    Map<String, dynamic>? metadata,
  }) {
    return SensorData(
      id: id ?? this.id,
      value: value ?? this.value,
      unit: unit ?? this.unit,
      dataType: dataType ?? this.dataType,
      timestamp: timestamp ?? this.timestamp,
      source: source ?? this.source,
      isValid: isValid ?? this.isValid,
      metadata: metadata ?? this.metadata,
    );
  }

  @override
  List<Object?> get props => [
    id,
    value,
    unit,
    dataType,
    timestamp,
    source,
    isValid,
    metadata,
  ];

  @override
  String toString() {
    return 'SensorData(id: $id, value: $value$unit, type: $dataType, source: $source, valid: $isValid)';
  }
}
