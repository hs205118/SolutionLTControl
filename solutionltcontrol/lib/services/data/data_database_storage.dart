import 'package:solutionltcontrol/data/entity/data_collection_packet_entity.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_classification_entity.dart';
import 'package:solutionltcontrol/data/entity/data_inspection_record_entity.dart';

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
      inspecetionStatue: 0,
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
}
