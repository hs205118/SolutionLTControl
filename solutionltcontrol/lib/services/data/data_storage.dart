import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/connection.dart';

import '../../data/entity/data_inspection_packet_entity.dart';
import '../../data/entity/data_inspection_point_entity.dart';
import '../../data/entity/data_inspection_record_entity.dart';
import '../../data/models/parsed_data.dart';

abstract class BaseDataStorage {
  Future<int> transferAnonymousDataToUser(String userCode);

  // 原始数据存储
  Future<bool> saveRawData(ConnectionData data, UserProvider userProvider);

  Future<bool> submitRawDataCollectionData(String strRawDataCollectionDataUId);
  // 修改时间：2026-03-28  修改原因：增加userCode参数以支持删除同步
  Future<bool> deleteRawDataCollectionData(String strRawDataCollectionDataUId,
      {String? userCode});
  // 数据采集存储
  Future<bool> saveCollectionData(ParsedData data, UserProvider userProvider);

  //提交完成采集
  Future<bool> submitCollectionData(String strCollectionDataUId);

  // 删除采集
  Future<bool> deleteCollectionData(String strCollectionDataUId,
      {String? userCode});

  // 巡检相关操作
  Future<String> createInspection(UserProvider userProvider);

  //提交完成巡检
  Future<bool> submitInspection(String strInspectionUId);

  // 获取最近一次状态为0的巡检记录
  Future<Map<String, dynamic>?> getLastUnfinishedInspection();

  // 获取最近一次状态为0的巡检记录
  Future<DataInspectionRecordEntity?> getLastUnfinishedInspectionEntity();

  // 获取巡检的测试点列表
  Future<List<Map<String, dynamic>>?> getTestPointsForInspection(
    String inspectionId,
  );
  // 获取巡检的测试点列表
  Future<List<DataInspectionPointEntity>?> getTestPointsForInspectionEntity(
    String inspectionId,
  );

  // 获取测试点的测试数据
  Future<List<Map<String, dynamic>>?> getTestDataForPoint(String testPointId);

  Future<List<DataInspectionPacketEntity>?> getTestDataForPointEntity(
    String testPointId,
  );

  ///用于导入的测试点
  Future<List<DataInspectionRecordEntity>?> getTestDataForRecordImportEntity();

  // 更新巡检信息
  Future<void> updateInspection(String inspectionId, Map<String, dynamic> data);

  // 创建测试点
  Future<String> createTestPoint(String inspectionId, String pointName);

  Future<bool> updateTestPoint(String testPointId, ParsedData parseData);

  Future<String> insertInspectionPacket(
      String testPointId, ParsedData parseData);
  // 创建测试数据
  Future<void> createTestData(
    String testPointId,
    DateTime receiveTime,
    double value,
    String id,
  );

  // 修改时间：2026-03-28  修改原因：增加userCode参数以支持删除同步
  // 删除测试数据
  Future<void> deleteTestData(String dataId, {String? userCode});

  // 删除巡检
  Future<void> deleteInspection(String inspectionId, {String? userCode});

  Future<bool> deleteInspectionTestPoint(String testPointId,
      {String? userCode});

  //Future<void> createTestPoint(String inspectionId, TestPointModel testPoint);
  //Future<void> saveTestPointData(String testPointId, ParsedData data);

  // 查询操作
  //Future<List<ParsedData>> getRawDataByTimeRange(DateTime start, DateTime end);
  //Future<InspectionModel?> getInspection(String inspectionId);
  //Future<List<TestPointData>> getTestPointData(String testPointId);

  Future<void> saveData(ParsedData data);
  Future<List<ParsedData>> getAllData();
  Future<void> clear();
}

/*
class MemoryDataStorage implements BaseDataStorage {
  final List<ParsedData> _list = [];

  @override
  Future<void> saveData(ParsedData data) async {
    _list.add(data);
  }

  @override
  Future<List<ParsedData>> getAllData() async => List.unmodifiable(_list);

  @override
  Future<void> clear() async => _list.clear();
}
*/
