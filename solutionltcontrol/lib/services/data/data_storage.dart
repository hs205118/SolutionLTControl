import '../../data/models/parsed_data.dart';

abstract class BaseDataStorage {
  // 数据采集存储
  Future<bool> saveCollectionData(ParsedData data);

  // 巡检相关操作
  Future<String> createInspection();

  //提交完成巡检
  Future<bool> submitInspection(String strInspectionUId);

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
