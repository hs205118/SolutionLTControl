import 'package:flutter/foundation.dart';
import 'package:solutionltcontrol/data/entity/data_collection_packet_entity.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_classification_entity.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_record_entity.dart';

import '../../data/entity/data_inspection_packet_entity.dart';
import '../../data/entity/data_inspection_point_entity.dart';
import 'data_storage.dart';
import 'package:uuid/uuid.dart';
import '../../data/models/parsed_data.dart';
import '../database/app_database.dart';
import '../../data/entity/data_collection_classification_entity.dart';
import '../../data/entity/data_collection_record_entity.dart';
import 'package:synchronized/synchronized.dart';

class DatabaseDataStorage implements BaseDataStorage {
  final List<ParsedData> _list = [];
  final _db = AppDatabase();
  final _lock = Lock();

  //数据采集
  //获取在哪个分类下，目前直接默认在第一个分类下
  String _strDataCollectionClassificationUId = '';
  //采集的时候需要获取针对这个deviceId有没有record
  final List<String> _listDataCollectionRecordUId = [];

  //数据巡检
  String _strDataInspectionClassificationUId = '';

  //数据采集
  @override
  Future<bool> saveCollectionData(ParsedData data) async {
    //因为deviceGroupId也是唯一的，所以直接用这个Id来做data_collection_record_entity的UID

    //1. 需要先在 data_collection_record_entity 里面添加一条记录
    //1.1 先维护一个成员变量，包括 ParsedData.deviceGroupId 与在 data_collection_record_entity里面的UID的mapping关系
    //1.2 如果有，说明data_collection_record_entity有数据，则不需要添加数据到data_collection_record_entity

    //2. 然后在data_collection_packet_entity里添加一条记录，其中dataCollectionRecordUId对应上面的recordid
    await _lock.synchronized(() async {
      if (!_listDataCollectionRecordUId.contains(data.deviceGroupId)) {
        if (_strDataCollectionClassificationUId == "") {
          String strClassificationUId = const Uuid().v4();
          //没有分类，则新建一条
          final first = await _db.getFirstDataCollectionClassification();
          if (first == null) {
            //新增一条数据
            DataCollectionClassificationEntity curData =
                new DataCollectionClassificationEntity(
                  uid: strClassificationUId,
                  //手机端这个用户Id无效
                  userId: 0,
                  //暂时只默认一个，所以没有ParentUId
                  parentUId: '',
                  //创建一个根目录
                  name: 'Root',
                  order: 0,
                );
            if (await _db.insertDataCollectionClassification(curData) <= 0) {
              return false;
            }
            _strDataCollectionClassificationUId = strClassificationUId;
          } else {
            _strDataCollectionClassificationUId = first.uid ?? "";
          }
        }
        //没有记录，则添加一条记录
        String strRecordUId = data.deviceGroupId;
        DataCollectionRecordEntity curRecord = new DataCollectionRecordEntity(
          uid: strRecordUId,
        );
        if (await _db.insertDataCollectionRecord(curRecord) <= 0) {
          return false;
        }
        _listDataCollectionRecordUId.add(strRecordUId);
      }
    });

    //存在记录，则添加一条数据到数据库
    DataCollectionPacketEntity curPacket = new DataCollectionPacketEntity(
      dataCollectionRecordUId: data.deviceGroupId,
    );
    //异步方式
    return await _db.insertDataCollectionPacket(curPacket) > 0;
  }

  //数据巡检
  @override
  Future<String> createInspection() async {
    //1.现有分类
    //2.在分类下挂这个
    //3. 然后挂测试点
    //4. 然后才是数据

    await _lock.synchronized(() async {
      if (_strDataInspectionClassificationUId == "") {
        String strClassificationUId = const Uuid().v4();
        //没有分类，则新建一条
        final first = await _db.getFirstDataInspectionClassifications();
        if (first == null) {
          //新增一条数据
          DataInspectionClassificationEntity curData =
              new DataInspectionClassificationEntity(
                uid: strClassificationUId,
                //手机端这个用户Id无效
                userId: 0,
                //暂时只默认一个，所以没有ParentUId
                parentUId: '',
                //创建一个根目录
                name: 'Root',
                order: 0,
              );
          if (await _db.insertDataInspectionClassification(curData) <= 0) {
            return false;
          }
          _strDataInspectionClassificationUId = strClassificationUId;
        } else {
          _strDataInspectionClassificationUId = first.uid ?? "";
        }
      }
    });

    //没有记录，则添加一条记录
    String strInspectionUId = const Uuid().v4();
    DataInspectionRecordEntity curRecord = new DataInspectionRecordEntity(
      uid: strInspectionUId,
      //新建
      inspectionStatue: 0,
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
        where:
            'inspectionStatue = 0 AND (deleteFlag IS NULL OR deleteFlag = 0)',
        orderBy: 'createTime DESC',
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

  // 获取最近一次状态为0的巡检记录
  @override
  Future<DataInspectionRecordEntity?>
  getLastUnfinishedInspectionEntity() async {
    try {
      final maps = await _db.query(
        'DataInspectionRecord',
        where:
            'inspectionStatue = 0 AND (deleteFlag IS NULL OR deleteFlag = 0)',
        orderBy: 'createTime DESC',
        limit: 1,
      );

      if (maps.isNotEmpty) {
        debugPrint("查询到未完成巡检实体: ${maps.first}");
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
        where:
            'inspectionStatue != 0 AND (deleteFlag IS NULL OR deleteFlag = 0)',
        orderBy: 'createTime DESC',
      );
      List<DataInspectionRecordEntity> listEntities = [];
      for (var map in maps) {
        var curRecordEntity = DataInspectionRecordEntity.fromMap(map);
        listEntities.add(curRecordEntity);
      }

      debugPrint(
        "获取导入测试点名字成功, 数量: ${listEntities.length}, 内容: ${listEntities}",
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
            'dataInspectionRecordUId = ? AND (deleteFlag IS NULL OR deleteFlag = 0)',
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
            'dataInspectionRecordUId = ? AND (deleteFlag IS NULL OR deleteFlag = 0)',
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
            'dataInspectionPointUId = ? AND (deleteFlag IS NULL OR deleteFlag = 0)',
        whereArgs: [testPointId],
        orderBy: 'createTime ASC',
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
            'dataInspectionPointUId = ? AND (deleteFlag IS NULL OR deleteFlag = 0)',
        whereArgs: [testPointId],
        orderBy: 'createTime ASC',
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
        'updateTime': DateTime.now().millisecondsSinceEpoch.toString(),
      };

      // 添加传入的数据
      if (data['name'] != null) updateData['inspecetionName'] = data['name'];
      if (data['inspector'] != null)
        updateData['inspecetionPerson'] = data['inspector'];
      if (data['address'] != null) updateData['location'] = data['address'];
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
      );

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
        mtCode: 0,
        mtName: '',
        uniteCode: 0,
        uniteName: '',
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
          'deleteFlag': 1,
          'updateTime': DateTime.now().millisecondsSinceEpoch.toString(),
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
                'deleteFlag': 1,
                'updateTime': DateTime.now().millisecondsSinceEpoch.toString(),
              },
              where: 'dataInspectionPointUId = ?',
              whereArgs: [point['uid']],
            );
          }

          // 3. 删除所有测试点
          await txn.update(
            'DataInspectionPoint',
            {
              'deleteFlag': 1,
              'updateTime': DateTime.now().millisecondsSinceEpoch.toString(),
            },
            where: 'dataInspectionRecordUId = ?',
            whereArgs: [inspectionId],
          );

          // 4. 删除巡检记录
          await txn.update(
            'DataInspectionRecord',
            {
              'deleteFlag': 1,
              'updateTime': DateTime.now().millisecondsSinceEpoch.toString(),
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
              'deleteFlag': 1,
              'updateTime': DateTime.now().millisecondsSinceEpoch.toString(),
            },
            where: 'dataInspectionPointUId = ?',
            whereArgs: [testPointId],
          );

          // 2. 删除所有测试点
          await txn.update(
            'DataInspectionPoint',
            {
              'deleteFlag': 1,
              'updateTime': DateTime.now().millisecondsSinceEpoch.toString(),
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
