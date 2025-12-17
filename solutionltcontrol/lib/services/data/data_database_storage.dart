import 'package:flutter/foundation.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/data/datasources/communication/connection.dart';
import 'package:solutionltcontrol/data/entity/data_collection_packet_entity.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_record_entity.dart';
import 'package:solutionltcontrol/data/entity/raw_data_collection_packet_entity.dart';
import 'package:solutionltcontrol/data/entity/raw_data_collection_record_entity.dart';

import '../../data/entity/data_inspection_packet_entity.dart';
import '../../data/entity/data_inspection_point_entity.dart';
import 'data_storage.dart';
import 'package:uuid/uuid.dart';
import '../../data/models/parsed_data.dart';
import '../database/app_database.dart';
import '../../data/entity/data_collection_record_entity.dart';
import 'package:synchronized/synchronized.dart';

class DatabaseDataStorage implements BaseDataStorage {
  final List<ParsedData> _list = [];
  final _db = AppDatabase();
  final _lock = Lock();

  //数据采集
  //采集的时候需要获取针对这个deviceId有没有record
  final List<String> _listDataCollectionRecordUId = [];
  //原始数据采集
  final List<String> _listRawDataCollectionRecordUId = [];

  @override
  Future<bool> saveRawData(
      ConnectionData data, UserProvider userProvider) async {
    //因为connectionId也是唯一的，所以直接用这个Id来做raw_data_collection_record_entity的UID
    await _lock.synchronized(() async {
      if (!_listRawDataCollectionRecordUId.contains(data.connectionId)) {
        //没有记录，则添加一条记录
        String strRecordUId = data.connectionId;
        RawDataCollectionRecordEntity curRecord = RawDataCollectionRecordEntity(
            uid: strRecordUId,
            userCode: userProvider.userCode,
            version: 0,
            //刚新建
            dataStatus: 0,
            showName: data.showName);
        if (await _db.insertRawDataCollectionRecord(curRecord) <= 0) {
          return false;
        }
        _listRawDataCollectionRecordUId.add(strRecordUId);
      }
    });

    //存在记录，则添加一条数据到数据库
    RawDataCollectionPacketEntity curPacket = RawDataCollectionPacketEntity(
      version: 0,
      rawDataCollectionRecordUId: data.connectionId,
      rawData: Uint8List.fromList(data.bytes),
    );
    //异步方式
    return await _db.insertRawDataCollectionPacket(curPacket) > 0;
  }

  //数据采集
  @override
  Future<bool> saveCollectionData(
      ParsedData data, UserProvider userProvider) async {
    //因为deviceGroupId也是唯一的，所以直接用这个Id来做data_collection_record_entity的UID

    //1. 需要先在 data_collection_record_entity 里面添加一条记录
    //1.1 先维护一个成员变量，包括 ParsedData.deviceGroupId 与在 data_collection_record_entity里面的UID的mapping关系
    //1.2 如果有，说明data_collection_record_entity有数据，则不需要添加数据到data_collection_record_entity

    //2. 然后在data_collection_packet_entity里添加一条记录，其中dataCollectionRecordUId对应上面的recordid
    await _lock.synchronized(() async {
      if (!_listDataCollectionRecordUId.contains(data.deviceGroupId)) {
        //没有记录，则添加一条记录
        String strRecordUId = data.deviceGroupId;
        DataCollectionRecordEntity curRecord = DataCollectionRecordEntity(
            uid: strRecordUId,
            userCode: userProvider.userCode,
            version: 0,
            //刚新建
            dataStatus: 0,
            mtCode: data.mtypeCode,
            mtName: data.deviceName,
            uniteCode: data.dtypeCode,
            uniteName: data.unitName,
            showName: data.showName);
        if (await _db.insertDataCollectionRecord(curRecord) <= 0) {
          return false;
        }
        _listDataCollectionRecordUId.add(strRecordUId);
      }
    });

    //存在记录，则添加一条数据到数据库
    DataCollectionPacketEntity curPacket = DataCollectionPacketEntity(
        dataCollectionRecordUId: data.deviceGroupId,
        decimalPlaces: data.nDecimalPlaces,
        value: data.dValue,
        version: 0);
    //异步方式
    return await _db.insertDataCollectionPacket(curPacket) > 0;
  }

  @override
  Future<bool> submitRawDataCollectionData(
      String strRawDataCollectionDataUId) async {
    //最终完成测试
    return await _db.updateRawCollectionRecordStatus(
        strRawDataCollectionDataUId, 1);
  }

  @override
  Future<bool> deleteRawDataCollectionData(
      String strRawDataCollectionDataUId) async {
    return await _db.deleteRawDataCollectionData(strRawDataCollectionDataUId);
  }

  @override
  Future<bool> submitCollectionData(String strCollectionDataUId) async {
    //最终完成测试
    return await _db.updateCollectionRecordStatus(strCollectionDataUId, 1);
  }

  @override
  Future<bool> deleteCollectionData(String strCollectionDataUId,
      {String? userCode}) async {
    return await _db.deleteCollectionData(strCollectionDataUId,
        userCode: userCode);
  }

  //数据巡检
  @override
  Future<String> createInspection(UserProvider userProvider) async {
    //1.现有分类
    //2.在分类下挂这个
    //3. 然后挂测试点
    //4. 然后才是数据

    //没有记录，则添加一条记录
    String strInspectionUId = const Uuid().v4();
    DataInspectionRecordEntity curRecord = DataInspectionRecordEntity(
      uid: strInspectionUId,
      userCode: userProvider.userCode,
      version: 0,
      //新建
      dataStatus: 0,
    );
    if (await _db.insertDataInspectionRecord(curRecord) <= 0) {
      return "";
    }
    return strInspectionUId;
  }

  @override
  Future<bool> submitInspection(String strInspectionUId) async {
    //最终完成测试
    return await _db.updateInspectionStatus(strInspectionUId, 1);
  }

  @override
  Future<void> saveData(ParsedData data) async {
    _list.add(data);
  }

  @override
  Future<List<ParsedData>> getAllData() async => List.unmodifiable(_list);

  @override
  Future<void> clear() async => _list.clear();

  // 获取最近一次状态为0的巡检记录
  @override
  Future<Map<String, dynamic>?> getLastUnfinishedInspection() async {
    try {
      final maps = await _db.query(
        'DataInspectionRecord',
        where: 'dataStatus = 0 AND (isDeleted IS NULL OR isDeleted = 0)',
        orderBy: 'createDateTime DESC',
        limit: 1,
      );

      if (maps.isNotEmpty) {
        return maps.first;
      }
      return null;
    } catch (e) {
      debugPrint("获取未完成巡检记录失败: $e");
      return null;
    }
  }

  @override
  Future<int> transferAnonymousDataToUser(String userCode) async {
    return await _db.transferAnonymousDataToUser(userCode);
  }

  // 获取最近一次状态为0的巡检记录
  @override
  Future<DataInspectionRecordEntity?>
      getLastUnfinishedInspectionEntity() async {
    try {
      final maps = await _db.query(
        'DataInspectionRecord',
        where: 'dataStatus = 0 AND (isDeleted IS NULL OR isDeleted = 0)',
        orderBy: 'createDateTime DESC',
        limit: 1,
      );

      if (maps.isNotEmpty) {
        debugPrint("查询到未完成巡检实体");
        // 将查询到的 Map 转换为 DataInspectionRecordEntity 对象
        return DataInspectionRecordEntity.fromMap(maps.first);
      }
      return null;
    } catch (e) {
      debugPrint("获取未完成巡检实体失败: $e");
      return null;
    }
  }

  @override
  Future<List<DataInspectionRecordEntity>?>
      getTestDataForRecordImportEntity() async {
    try {
      final maps = await _db.query(
        'DataInspectionRecord',
        where: 'dataStatus != 0 AND (isDeleted IS NULL OR isDeleted = 0)',
        orderBy: 'createDateTime DESC',
      );
      List<DataInspectionRecordEntity> listEntities = [];
      for (var map in maps) {
        var curRecordEntity = DataInspectionRecordEntity.fromMap(map);
        listEntities.add(curRecordEntity);
      }

      debugPrint(
        "获取导入测试点名字成功, 数量: ${listEntities.length}, 内容: $listEntities",
      );

      return listEntities;
    } catch (e) {
      debugPrint("获取导入测试点名字失败: $e");
      return null;
    }
  }

  // 获取巡检的测试点列表
  @override
  Future<List<Map<String, dynamic>>?> getTestPointsForInspection(
    String inspectionId,
  ) async {
    try {
      final maps = await _db.query(
        'DataInspectionPoint',
        where:
            'dataInspectionRecordUId = ? AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: [inspectionId],
        orderBy: 'pointOrder ASC',
      );

      return maps;
    } catch (e) {
      debugPrint("获取测试点失败: $e");
      return null;
    }
  }

  @override
  Future<List<DataInspectionPointEntity>?> getTestPointsForInspectionEntity(
    String inspectionId,
  ) async {
    try {
      final maps = await _db.query(
        'DataInspectionPoint',
        where:
            'dataInspectionRecordUId = ? AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: [inspectionId],
        orderBy: 'pointOrder ASC',
      );
      List<DataInspectionPointEntity> listEntities = [];
      for (var map in maps) {
        listEntities.add(DataInspectionPointEntity.fromMap(map));
      }

      return listEntities;
    } catch (e) {
      debugPrint("获取测试点失败: $e");
      return null;
    }
  }

  // 获取测试点的测试数据
  @override
  Future<List<Map<String, dynamic>>?> getTestDataForPoint(
    String testPointId,
  ) async {
    try {
      final maps = await _db.query(
        'DataInspectionPacket',
        where:
            'dataInspectionPointUId = ? AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: [testPointId],
        orderBy: 'createDateTime ASC',
      );

      return maps;
    } catch (e) {
      debugPrint("获取测试数据失败: $e");
      return null;
    }
  }

  @override
  Future<List<DataInspectionPacketEntity>?> getTestDataForPointEntity(
    String testPointId,
  ) async {
    try {
      final maps = await _db.query(
        'DataInspectionPacket',
        where:
            'dataInspectionPointUId = ? AND (isDeleted IS NULL OR isDeleted = 0)',
        whereArgs: [testPointId],
        orderBy: 'createDateTime ASC',
      );

      List<DataInspectionPacketEntity> listEntities = [];
      for (var map in maps) {
        listEntities.add(DataInspectionPacketEntity.fromMap(map));
      }

      return listEntities;
    } catch (e) {
      debugPrint("获取测试数据失败: $e");
      return null;
    }
  }

  // 更新巡检信息
  @override
  Future<void> updateInspection(
    String inspectionId,
    Map<String, dynamic> data,
  ) async {
    try {
      final updateData = <String, dynamic>{
        'updateDateTime': DateTime.now().millisecondsSinceEpoch.toString(),
      };

      // 添加传入的数据
      if (data['inspecetionName'] != null)
        updateData['inspecetionName'] = data['inspecetionName'];
      if (data['inspecetionPerson'] != null) {
        updateData['inspecetionPerson'] = data['inspecetionPerson'];
      }
      if (data['location'] != null) updateData['location'] = data['location'];
      if (data['photo'] != null) updateData['photo'] = data['photo'];

      await _db.update(
        'DataInspectionRecord',
        updateData,
        where: 'uid = ?',
        whereArgs: [inspectionId],
      );
    } catch (e) {
      debugPrint("更新巡检信息失败: $e");
      throw Exception("更新巡检信息失败: $e");
    }
  }

  // 创建测试点
  @override
  Future<String> createTestPoint(String inspectionId, String pointName) async {
    try {
      final testPointId = const Uuid().v4();

      final entity = DataInspectionPointEntity(
          uid: testPointId,
          dataInspectionRecordUId: inspectionId,
          pointName: pointName,
          pointMark: '',
          pointOrder: 0,
          version: 0);

      final result = await _db.insertDataInspectionPoint(entity);
      if (result > 0) {
        return testPointId;
      }
      return '';
    } catch (e) {
      debugPrint("创建测试点失败: $e");
      return '';
    }
  }

  @override
  Future<bool> updateTestPoint(String testPointId, ParsedData parseData) async {
    try {
      final updateData = <String, dynamic>{
        'updateDateTime': DateTime.now().millisecondsSinceEpoch.toString(),
      };
      updateData['mtCode'] = parseData.mtypeCode;
      updateData['mtName'] = parseData.deviceName;
      updateData['uniteCode'] = parseData.dtypeCode;
      updateData['uniteName'] = parseData.unitName;
      updateData['showName'] = parseData.showName;

      await _db.update(
        'DataInspectionPoint',
        updateData,
        where: 'uid = ?',
        whereArgs: [testPointId],
      );
      return true;
    } catch (e) {
      debugPrint("更新检测点信息失败: $e");
      return false;
    }
  }

  @override
  Future<String> insertInspectionPacket(
      String testPointId, ParsedData parseData) async {
    try {
      final entity = DataInspectionPacketEntity(
          dataInspectionPointUId: testPointId,
          decimalPlaces: parseData.nDecimalPlaces,
          value: parseData.dValue);

      final result = await _db.insertDataInspectionPacket(entity);
      if (result > 0) {
        return entity.uid;
      }
      return "";
    } catch (e) {
      debugPrint("添加测试点数据失败: $e");
      return "";
    }
  }

  // 创建测试数据
  @override
  Future<void> createTestData(
    String testPointId,
    DateTime receiveTime,
    double value,
    String id,
  ) async {
    try {
      final entity = DataInspectionPacketEntity(
        uid: id,
        decimalPlaces: 2,
        value: value,
        dataInspectionPointUId: testPointId,
      );

      await _db.insertDataInspectionPacket(entity);
    } catch (e) {
      debugPrint("创建测试数据失败: $e");
      throw Exception("创建测试数据失败: $e");
    }
  }

  // 删除测试数据
  @override
  Future<void> deleteTestData(String dataId) async {
    try {
      await _db.update(
        'DataInspectionPacket',
        {
          'isDeleted': 1,
          'updateDateTime': DateTime.now().millisecondsSinceEpoch.toString(),
        },
        where: 'uid = ?',
        whereArgs: [dataId],
      );
    } catch (e) {
      debugPrint("删除测试数据失败: $e");
      throw Exception("删除测试数据失败: $e");
    }
  }

  // 删除巡检（包括相关的测试点和测试数据）
  @override
  Future<void> deleteInspection(String inspectionId) async {
    try {
      await _lock.synchronized(() async {
        final db = await _db.database;

        // 开始事务
        await db.transaction((txn) async {
          // 1. 先获取所有测试点
          final testPoints = await txn.query(
            'DataInspectionPoint',
            columns: ['uid'],
            where: 'dataInspectionRecordUId = ?',
            whereArgs: [inspectionId],
          );

          // 2. 删除所有测试数据
          for (var point in testPoints) {
            await txn.update(
              'DataInspectionPacket',
              {
                'isDeleted': 1,
                'updateDateTime':
                    DateTime.now().millisecondsSinceEpoch.toString(),
              },
              where: 'dataInspectionPointUId = ?',
              whereArgs: [point['uid']],
            );
          }

          // 3. 删除所有测试点
          await txn.update(
            'DataInspectionPoint',
            {
              'isDeleted': 1,
              'updateDateTime':
                  DateTime.now().millisecondsSinceEpoch.toString(),
            },
            where: 'dataInspectionRecordUId = ?',
            whereArgs: [inspectionId],
          );

          // 4. 删除巡检记录
          await txn.update(
            'DataInspectionRecord',
            {
              'isDeleted': 1,
              'updateDateTime':
                  DateTime.now().millisecondsSinceEpoch.toString(),
            },
            where: 'uid = ?',
            whereArgs: [inspectionId],
          );
        });
      });
    } catch (e) {
      debugPrint("删除巡检失败: $e");
      throw Exception("删除巡检失败: $e");
    }
  }

  @override
  Future<bool> deleteInspectionTestPoint(String testPointId) async {
    try {
      await _lock.synchronized(() async {
        final db = await _db.database;

        // 开始事务
        await db.transaction((txn) async {
          // 1. 删除所有测试数据
          await txn.update(
            'DataInspectionPacket',
            {
              'isDeleted': 1,
              'updateDateTime':
                  DateTime.now().millisecondsSinceEpoch.toString(),
            },
            where: 'dataInspectionPointUId = ?',
            whereArgs: [testPointId],
          );

          // 2. 删除所有测试点
          await txn.update(
            'DataInspectionPoint',
            {
              'isDeleted': 1,
              'updateDateTime':
                  DateTime.now().millisecondsSinceEpoch.toString(),
            },
            where: 'uid = ?',
            whereArgs: [testPointId],
          );
        });
      });
      return true;
    } catch (e) {
      debugPrint("删除巡检失败: $e");
      return false;
    }
  }
}
