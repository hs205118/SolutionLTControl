// 数据模型
import 'dart:io';

class TestData {
  final DateTime receiveTime;
  final double value;
  final String id;

  TestData({required this.receiveTime, required this.value, required this.id});
}

class TestPoint {
  String name;
  List<TestData> data;
  bool isCollecting;
  bool isExpanded;
  String uId;

  TestPoint({
    required this.name,
    required this.uId,
    List<TestData> data = const [],
    this.isCollecting = false,
    this.isExpanded = true,
  }) : data = List.from(data);
}

class InspectionInfo {
  File? photo;
  String name;
  String inspector;
  String address;
  DateTime time;
  List<TestPoint> testPoints;

  InspectionInfo({
    this.photo,
    this.name = '',
    this.inspector = '',
    this.address = '',
    required this.time,
    List<TestPoint>? testPoints,
  }) : testPoints = testPoints != null ? List.from(testPoints) : [];
}
