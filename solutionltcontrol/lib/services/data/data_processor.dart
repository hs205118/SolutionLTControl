import 'package:flutter/foundation.dart';
import 'package:solutionltcontrol/config/running_section_provider.dart';
import 'package:solutionltcontrol/config/user_config_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/core/utils/error_handler.dart';
import 'package:solutionltcontrol/core/utils/exten_utils.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/data/datasources/communication/connection.dart';
import 'package:solutionltcontrol/data/models/inspection_data_append_event.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import 'package:synchronized/synchronized.dart';
import '../../data/entity/data_inspection_packet_entity.dart';
import '../../data/entity/data_inspection_point_entity.dart';
import '../../data/repositories/ignore_config.dart';
import 'data_storage.dart';
import 'dart:async';
import '../../config/config_storage_provider.dart';
import '../../data/models/parsed_data.dart';
import '../../data/entity/data_inspection_record_entity.dart';

class DataStatistics {
  double min = double.infinity;
  double max = -double.infinity;
  //小数点位数
  int nDecimalPlaces = 0;
  double sum = 0.0;
  int count = 0;

  void add(double v, int curDecimalPlaces) {
    if (v < min) min = v;
    if (v > max) max = v;
    sum += v;
    count++;
    nDecimalPlaces = curDecimalPlaces;
  }

  double get avg => count == 0 ? 0.0 : sum / count;
}

//一组数据（一个连接可能对应多个设备分组数据）
class DeviceGroupData {
  final String connectionId;
  final String deviceGroupId;

  ///这个分组对应N份数据
  final List<ParsedData> data;
  //对应这个分组的统计数据
  final DataStatistics stats;
  DeviceGroupData({
    required this.connectionId,
    required this.deviceGroupId,
    required this.data,
    required this.stats,
  });

  void addData(ParsedData d) {
    data.add(d);
    stats.add(d.dValue, d.nDecimalPlaces);
  }
}

class SimpleDataProcessor extends ChangeNotifier {
  final BaseDataStorage storage;
  final ConfigStorageProvider configStorageProvider;
  final UserProvider userProvider;
  final RunningSectionProvider runningSectionProvider;
  final UserConfigProvider userConfigProvider;
  final MultiCommManager multiCommManager; // 新增依赖
  final List<DeviceGroupData> listDeviceGroupData = [];
  //当前巡检的设备Id用于巡检数据的存储
  final String inspectionDeviceGroupId = '';
  //巡检数据相关数据存储
  final _lockForInspectionDataSave = Lock();
  // 新增：用于在精简模式下直接传递原始数据的 StreamController
  final _rawConnectionDataController =
      StreamController<ConnectionData>.broadcast();
  // 新增：暴露给 ViewModel 使用的 Stream
  Stream<ConnectionData> get rawConnectionDataStream =>
      _rawConnectionDataController.stream;

  // 新增：用于跟踪上一次的精简模式状态
  late bool _wasLiteMode;

  SimpleDataProcessor({
    required this.storage,
    required this.configStorageProvider,
    required this.userProvider,
    required this.runningSectionProvider,
    required this.multiCommManager, // 新增参数
    required this.userConfigProvider,
  }) {
    // 新增：添加监听器
    userConfigProvider.addListener(_onUserConfigChanged);
    // 在构造函数中初始化上一次的状态
    _wasLiteMode = userConfigProvider.getUseLiteMode();
  }

  /// 新增：当用户配置变化时触发的回调
  void _onUserConfigChanged() {
    final isNowLiteMode = userConfigProvider.getUseLiteMode();

    // 检查精简模式的状态是否真的发生了变化
    if (_wasLiteMode != isNowLiteMode) {
      // 更新状态记录
      _wasLiteMode = isNowLiteMode;
      multiCommManager.managers.clear();
      // 如果数据列表不为空，则清空
      if (listDeviceGroupData.isNotEmpty) {
        listDeviceGroupData.clear();
        Log.i(
            '[SimpleDataProcessor] Lite Mode state changed. Clearing device group data.');
        // 通知UI更新
        notifyListeners();
      }
    }
  }

// 新增：供 DataPipeline 调用的方法
  void processRawData(ConnectionData data) {
    _rawConnectionDataController.add(data);

    addRawDataToGroup(data);
  }

  void addRawDataToGroup(ConnectionData newData) {
    //异步方式存储这条数据到数据库
    storage.saveRawData(newData, userProvider);
  }

  Future<void> process(ParsedData d) async {
    await ErrorHandler.safeExecute(
      operation: () async {
        //找到有没有配置
        IgnoreConfig? vFindIgnore = configStorageProvider.listIgnoreConfig
            .firstWhereOrNull((element) => element.deviceCode == d.dtypeCode);
        if (vFindIgnore != null) {
          //当不为空的时候则去判断对应值是否在指定范围
          if (vFindIgnore.enableMinIgnore && vFindIgnore.minValue >= d.dValue) {
            //直接忽略
            return;
          }
          if (vFindIgnore.enableMaxIgnore && vFindIgnore.maxValue <= d.dValue) {
            return;
          }
        }
        //添加一条数据
        addDataToGroup(d);

        scheduleMicrotask(() {
          notifyListeners(); // 确保在主线程调用
        });
      },
      operationName: 'DataProcessor.process',
    );
  }

  void addDataToGroup(ParsedData newData) {
    ErrorHandler.safeExecuteSync(
      operation: () {
        // 查找是否已有该 groupId
        final group = listDeviceGroupData.firstWhere(
          (g) => g.deviceGroupId == newData.deviceGroupId,
          orElse: () {
            // 如果没有，就创建新的 group
            final newGroup = DeviceGroupData(
              connectionId: newData.connectionId,
              deviceGroupId: newData.deviceGroupId,
              data: [],
              stats: DataStatistics(),
            );
            listDeviceGroupData.insert(0, newGroup);
            return newGroup;
          },
        );

        //异步方式存储这条数据到数据库
        ErrorHandler.safeExecute(
          operation: () => storage.saveCollectionData(newData, userProvider),
          operationName: 'saveCollectionData',
        );

        //异步方式存储巡检数据到数据库
        addData2Inspection(newData);

        // 添加数据
        group.addData(newData);
      },
      operationName: 'DataProcessor.addDataToGroup',
    );
  }

  Future<void> addData2Inspection(ParsedData parseData) async {
    await ErrorHandler.safeExecute(
      operation: () async {
        await _lockForInspectionDataSave.synchronized(() async {
          try {
            //1. 判断是不是在巡检
            if (!runningSectionProvider.getIsInspection()) {
              //没有在巡检
              return;
            }

            //2 判断当前数据是不是选择的设备
            String? strConnectionId =
                runningSectionProvider.getInspectionConnectionId();
            if (strConnectionId == null) {
              return;
            }
            if (strConnectionId != parseData.connectionId) {
              return;
            }

            //3.在巡检则判断当前有没有设置测试点开始采集
            String strInspectionTestPointUId =
                runningSectionProvider.getInspectionTestPointUId();
            if (strInspectionTestPointUId == '') {
              //没有选择巡检点
              return;
            }

            //4 获取上次保存的mtcode信息，可能重复更新，不管
            final strInspectionSaveMTCodeTestPointUId =
                runningSectionProvider.getInspectionSaveMTCodeTestPointUId();
            if (strInspectionTestPointUId !=
                strInspectionSaveMTCodeTestPointUId) {
              //去存储MTCode相关信息
              Log.i(
                  '[Inspection] Updating TestPoint with mtCode=${parseData.mtypeCode}, '
                  'deviceName=${parseData.deviceName}, uniteCode=${parseData.dtypeCode}, '
                  'uniteName=${parseData.unitName}, showName=${parseData.showName}');
              if (await storage.updateTestPoint(
                  strInspectionTestPointUId, parseData)) {
                runningSectionProvider.setInspectionSaveMTCodeTestPointUId(
                    strInspectionTestPointUId);
                Log.i('[Inspection] TestPoint updated successfully');
              } else {
                Log.e('[Inspection] TestPoint update failed');
              }
            }
            //5. 去存储当前数据到巡检的packet
            final packetUId = await storage.insertInspectionPacket(
                strInspectionTestPointUId, parseData);

            // 6. 存储成功后，通过 MultiCommManager 发布事件，通知 UI 追加数据
            if (packetUId.isNotEmpty) {
              multiCommManager.notifyInspectionDataAppend(
                InspectionDataAppendEvent(
                  testPointUId: strInspectionTestPointUId,
                  packetUId: packetUId,
                  receiveTime: DateTime.now(),
                  value: parseData.dValue,
                  deviceCode: parseData.mtypeCode,
                  unitCode: parseData.dtypeCode,
                  unitName: parseData.unitName,
                  material: parseData.material,
                ),
              );
            }
          } catch (e, stackTrace) {
            Log.e(
              '保存巡检数据失败',
              error: e,
              stackTrace: stackTrace,
            );
          }
        });
      },
      operationName: 'DataProcessor.addData2Inspection',
    );
  }

  DeviceGroupData getLatest(String deviceGroupId) =>
      listDeviceGroupData.lastWhere((g) => g.deviceGroupId == deviceGroupId);

  //巡检相关的
  //创建一个巡检，创建成功则把该巡检ID丢给UI让其后面每次都传递进来
  Future<String> createInspection(UserProvider userProvider) async {
    //创建的时候，应该是什么信息都没有
    return await storage.createInspection(userProvider);
  }

  Future<bool> updateInspectionInfo(DataInspectionRecordEntity curData) async {
    //创建的时候，应该是什么信息都没有
    return true;
  }

  Future<bool> submitInspection(String strInspectionUId) async {
    //最终完成测试
    return await storage.submitInspection(strInspectionUId);
  }

  Future<bool> submitCollectionData(String strCollectionDataUId) async {
    //最终完成测试
    return await storage.submitCollectionData(strCollectionDataUId);
  }

  Future<bool> submitRawDataCollectionData(String strCollectionDataUId) async {
    //最终完成测试
    return await storage.submitRawDataCollectionData(strCollectionDataUId);
  }

  //更新当前巡检使用的是哪个设备Id的数据
  Future<bool> setInspectionDevice(
    String strInspectionUId,
    String strDeviceGroupId,
  ) async {
    //创建的时候，应该是什么信息都没有
    return true;
  }

  //更新这个时候的数据是哪个测试点上
  Future<bool> setTestPoint(
    String strInspectionUId,
    String strTestPointUId,
  ) async {
    //创建的时候，应该是什么信息都没有
    return true;
  }

  // 获取最近一次状态为0的巡检记录
  Future<Map<String, dynamic>?> getLastUnfinishedInspection() async {
    return await storage.getLastUnfinishedInspection();
  }

  // 获取最近一次状态为0的巡检记录
  Future<DataInspectionRecordEntity?>
      getLastUnfinishedInspectionEntity() async {
    return await storage.getLastUnfinishedInspectionEntity();
  }

  // 获取巡检的测试点列表
  Future<List<Map<String, dynamic>>?> getTestPointsForInspection(
    String inspectionId,
  ) async {
    return await storage.getTestPointsForInspection(inspectionId);
  }

  Future<List<DataInspectionPointEntity>?> getTestPointsForInspectionEntity(
    String inspectionId,
  ) async {
    return await storage.getTestPointsForInspectionEntity(inspectionId);
  }

  // 获取测试点的测试数据
  Future<List<Map<String, dynamic>>?> getTestDataForPoint(
    String testPointId,
  ) async {
    return await storage.getTestDataForPoint(testPointId);
  }

  Future<List<DataInspectionPacketEntity>?> getTestDataForPointEntity(
    String testPointId,
  ) async {
    return await storage.getTestDataForPointEntity(testPointId);
  }

  Future<List<DataInspectionRecordEntity>?>
      getTestDataForRecordImportEntity() async {
    return await storage.getTestDataForRecordImportEntity();
  }

  // 更新巡检信息
  Future<void> updateInspection(
    String inspectionId,
    Map<String, dynamic> data,
  ) async {
    await storage.updateInspection(inspectionId, data);
  }

  // 创建测试点
  //创建一个测试点也返回一个Id便于UI切换测试点
  Future<String> createTestPoint(
    String strInspectionUId,
    String strPointName,
  ) async {
    return await storage.createTestPoint(strInspectionUId, strPointName);
  }

  // 创建测试数据
  Future<void> createTestData(
    String testPointId,
    DateTime receiveTime,
    double value,
    String id,
  ) async {
    await storage.createTestData(testPointId, receiveTime, value, id);
  }

  // 修改时间：2026-03-28  修改原因：传递userCode以确保删除操作能同步到服务器
  // 删除测试数据
  Future<void> deleteTestData(String dataId) async {
    await storage.deleteTestData(dataId, userCode: userProvider.userCode);
  }

  Future<void> deleteRawCollectionData(String collectionId) async {
    await storage.deleteRawDataCollectionData(collectionId,
        userCode: userProvider.userCode);
  }

  // 删除巡检
  Future<void> deleteInspection(String inspectionId) async {
    await storage.deleteInspection(inspectionId,
        userCode: userProvider.userCode);
  }

  //删除巡检测试点
  Future<bool> deleteInspectionTestPoint(String testPointId) async {
    return await storage.deleteInspectionTestPoint(testPointId,
        userCode: userProvider.userCode);
  }

  @override
  void dispose() {
    userConfigProvider.removeListener(_onUserConfigChanged);
    _rawConnectionDataController.close(); // 确保在销毁时关闭
    super.dispose();
  }
}
