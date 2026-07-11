// 数据模型
import 'dart:typed_data';

import '../../../../data/entity/data_inspection_packet_entity.dart';
import '../../../../data/entity/data_inspection_point_entity.dart';
import '../../../../data/entity/data_inspection_record_entity.dart';

class TestData {
  final DateTime receiveTime;
  final double value;
  final String id;

  TestData({required this.receiveTime, required this.value, required this.id});

  factory TestData.fromEntity(DataInspectionPacketEntity entity) {
    return TestData(
      id: entity.uid,
      value: entity.value ?? 0.0,
      receiveTime: entity.createDateTime ?? DateTime.now(),
    );
  }
}

class TestPoint {
  String name;
  List<TestData> data;
  bool isCollecting;
  bool isExpanded;
  String uId;
  int? deviceCode;
  int? unitCode;
  String unitName;
  String material;

  TestPoint({
    required this.name,
    required this.uId,
    List<TestData> data = const [],
    this.isCollecting = false,
    this.isExpanded = true,
    this.deviceCode,
    this.unitCode,
    this.unitName = '',
    this.material = '',
  }) : data = List.from(data);

  factory TestPoint.fromEntity(DataInspectionPointEntity entity) {
    return TestPoint(
      uId: entity.uid,
      name: entity.pointName ?? '',
      deviceCode: entity.mtCode,
      unitCode: entity.uniteCode,
      unitName: entity.uniteName ?? '',
      data: const [],
      isCollecting: false,
      isExpanded: true, // 测试点将在后续单独加载
    );
  }
}

class InspectionInfo {
  String uid;
  //照片直接内存存储数据流
  Uint8List? photo;
  String name;
  String inspector;
  String address;
  DateTime time;
  List<TestPoint> testPoints;

  InspectionInfo({
    this.uid = '',
    this.photo,
    this.name = '',
    this.inspector = '',
    this.address = '',
    required this.time,
    List<TestPoint>? testPoints,
  }) : testPoints = testPoints != null ? List.from(testPoints) : [];

  // --- 添加这个工厂构造函数 ---
  factory InspectionInfo.fromEntity(DataInspectionRecordEntity entity) {
    return InspectionInfo(
      uid: entity.uid,
      name: entity.inspectionName ?? '',
      inspector: entity.inspectionPerson ?? '',
      address: entity.location ?? '',
      time: entity.createDateTime ?? DateTime.now(),
      // 直接赋值 Uint8List
      photo: entity.photo,
      testPoints: [], // 测试点将在后续单独加载
    );
  }
}
