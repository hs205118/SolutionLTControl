import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/core/utils/error_handler.dart';
import 'package:solutionltcontrol/core/utils/log.dart';
import 'package:solutionltcontrol/data/models/inspection_data_append_event.dart';
import '../../../../services/data/data_processor.dart';
import '../../../data/datasources/communication/i_comm_manager.dart';
import '../../../data/entity/data_inspection_point_entity.dart';
import '../../../data/entity/data_inspection_record_entity.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import 'package:solutionltcontrol/services/sync/sync_service.dart';
import 'models/inspection_models.dart';
import 'watermark_help.dart';

class InspectionViewModel extends ChangeNotifier {
  final SimpleDataProcessor _processor;
  SimpleDataProcessor get currentProcessor => _processor;

  final MultiCommManager _multi;
  MultiCommManager get multi => _multi;

  final SyncService? _syncService;

  InspectionInfo? _currentInspection;
  InspectionInfo? get currentInspection => _currentInspection;

  String get inspectionUId => _currentInspection?.uid ?? "";

  final nameController = TextEditingController();
  final inspectorController = TextEditingController();
  final addressController = TextEditingController();

  final WatermarkHelper _watermarkHelp = WatermarkHelper();

  int? currentCollectingPointIndex;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _selectedDevice;
  String? get selectedDevice => _selectedDevice;

  // 添加释放标志
  bool _disposed = false;

  // 订阅巡检数据追加事件
  StreamSubscription<InspectionDataAppendEvent>? _inspectionDataSub;

  InspectionViewModel(this._processor, this._multi, [this._syncService]) {
    _loadLastUnfinishedInspection();
    _subscribeInspectionDataAppend();
  }

  // 订阅巡检数据追加事件
  void _subscribeInspectionDataAppend() {
    _inspectionDataSub = _multi.onInspectionDataAppend.listen((event) {
      try {
        if (_currentInspection == null) return;

        // 找到对应的测试点
        final pointIndex = _currentInspection!.testPoints
            .indexWhere((p) => p.uId == event.testPointUId);

        if (pointIndex < 0) return;

        final point = _currentInspection!.testPoints[pointIndex];

        // 巡检表中的单位和材料属于当前测点。实时数据到达时同步刷新，
        // 这样首次采集无需退出并重新进入页面即可看到完整信息。
        point.deviceCode = event.deviceCode;
        point.unitCode = event.unitCode;
        point.unitName = event.unitName;
        point.material = event.material;

        // 追加新数据（使用数据库返回的真实 packetUId）
        point.data.add(
          TestData(
            id: event.packetUId, // 使用真实的 packet uid
            receiveTime: event.receiveTime,
            value: event.value,
          ),
        );

        if (!_disposed) {
          notifyListeners(); // 通知 UI 刷新
        }
      } catch (e) {
        debugPrint("处理巡检数据追加事件出错: $e");
      }
    });
  }

  void _unsubscribeInspectionDataAppend() {
    _inspectionDataSub?.cancel();
    _inspectionDataSub = null;
  }

  String _t(String key) {
    try {
      if (GetIt.I.isRegistered<DownloadLanguageProvider>()) {
        return GetIt.I<DownloadLanguageProvider>().translate(key);
      }
    } catch (_) {}
    return key;
  }

  // 加载最近一次未完成的巡检记录
  Future<void> _loadLastUnfinishedInspection() async {
    _setLoading(true);
    await ErrorHandler.safeExecute(
      operation: () async {
        var curInspectionEntity =
            await _processor.getLastUnfinishedInspectionEntity();
        if (curInspectionEntity != null) {
          Log.i("查询到巡检历史记录: ${curInspectionEntity.uid}");
          _currentInspection = InspectionInfo.fromEntity(curInspectionEntity);

          await _loadTestPointsForInspection(_currentInspection!.uid);

          nameController.text = _currentInspection!.name;
          inspectorController.text = _currentInspection!.inspector;
          addressController.text = _currentInspection!.address;
        } else {
          _currentInspection = null;
          Log.i("没有查询到巡检历史记录");
          _clearControllers();
        }
      },
      operationName: 'InspectionViewModel._loadLastUnfinishedInspection',
      onError: (error, stackTrace) {
        _currentInspection = null;
        _clearControllers();
      },
    );

    if (!_disposed) {
      notifyListeners();
    }
    _setLoading(false);
  }

  void _clearControllers() {
    nameController.clear();
    inspectorController.clear();
    addressController.clear();
  }

  // 加载巡检的测试点数据
  Future<void> _loadTestPointsForInspection(String inspectionId) async {
    await ErrorHandler.safeExecute(
      operation: () async {
        final testPoints = await _processor.getTestPointsForInspectionEntity(
          inspectionId,
        );
        _currentInspection!.testPoints.clear();

        if (testPoints != null && testPoints.isNotEmpty) {
          for (var testPointData in testPoints) {
            final testPoint = TestPoint.fromEntity(testPointData);
            await _loadTestDataForPoint(testPoint, testPointData.uid);
            currentInspection!.testPoints.add(testPoint);
          }
        }
      },
      operationName: 'InspectionViewModel._loadTestPointsForInspection',
    );
  }

  // 加载测试点的测试数据
  Future<void> _loadTestDataForPoint(
    TestPoint testPoint,
    String testPointId,
  ) async {
    await ErrorHandler.safeExecute(
      operation: () async {
        final testDataList = await _processor.getTestDataForPointEntity(
          testPointId,
        );

        if (testDataList != null && testDataList.isNotEmpty) {
          for (var data in testDataList) {
            final testData = TestData.fromEntity(data);
            testPoint.data.add(testData);
          }
        }
      },
      operationName: 'InspectionViewModel._loadTestDataForPoint',
    );
  }

  // 创建新巡检
  Future<bool> createNewInspection(UserProvider userProvider) async {
    return await ErrorHandler.safeExecute(
          operation: () async {
            final curId = await _processor.createInspection(userProvider);
            if (curId == '') {
              return false;
            }
            _currentInspection =
                InspectionInfo(uid: curId, time: DateTime.now());

            if (!_disposed) {
              notifyListeners();
            }
            return true;
          },
          operationName: 'InspectionViewModel.createNewInspection',
          defaultValue: false,
        ) ??
        false;
  }

  // 拍照并添加水印 - 优化错误处理
  Future<void> takePictureWithWatermark(BuildContext context) async {
    debugPrint('[InspectionViewModel] takePictureWithWatermark started');
    try {
      // 检查当前是否有已获取的地址
      String? currentAddress;
      if (addressController.text.isNotEmpty) {
        currentAddress = addressController.text;
      } else if (_currentInspection?.address != null &&
          _currentInspection!.address.isNotEmpty) {
        currentAddress = _currentInspection!.address;
      }

      final result = await _watermarkHelp.takePictureWithWatermark(
        context,
        currentAddress: currentAddress,
      );
      debugPrint(
          '[InspectionViewModel] watermark help returned. result valid: ${result != null}');

      if (result == null) {
        debugPrint("拍照操作被取消或失败。");
        return;
      }

      if (_currentInspection == null) {
        debugPrint("当前没有巡检记录，无法保存照片");
        return;
      }

      // 更新照片
      _currentInspection!.photo = result.imageBytes;

      // 如果地址为空且获取到了有效地址，则更新地址
      if (addressController.text.isEmpty && result.address.isNotEmpty) {
        addressController.text = result.address;
        _currentInspection!.address = result.address;

        // 保存地址到数据库
        await saveInspectionInfoAddress();
      }

      // 通知UI更新
      if (!_disposed) {
        notifyListeners();
      }

      // 保存到数据库
      bool success = await saveInspectionInfoPhoto();
      if (!success) {
        debugPrint("保存照片到数据库失败");
      } else {
        debugPrint("照片已成功保存");
      }
    } catch (e) {
      debugPrint("拍照添加水印过程出错: $e");
    }
  }

  // 刷新位置和水印 - 新增方法
  Future<void> refreshLocationAndWatermark() async {
    if (_currentInspection == null) {
      // 如果没有当前巡检信息，直接返回
      return;
    }

    try {
      // 获取当前位置
      final result = await _watermarkHelp.getLocationOnly();

      if (!result.success) {
        throw Exception(_t('inspection.location_unavailable'));
      }

      // 更新地址
      addressController.text = result.data;
      _currentInspection!.address = result.data;

      // 保存地址到数据库
      await saveInspectionInfoAddress();

      // 如果已有照片，则直接更新照片水印
      if (_currentInspection!.photo != null) {
        // 重新给原始照片添加水印（使用新地址）
        final newWatermarkedImage =
            await _watermarkHelp.addWatermarkToExistingImage(
          _currentInspection!.photo!,
          address: result.data,
        );

        if (newWatermarkedImage != null) {
          _currentInspection!.photo = newWatermarkedImage;

          // 保存更新后的照片
          await saveInspectionInfoPhoto();
          debugPrint("位置和水印已更新");
        } else {
          // 如果水印生成失败，但不影响地址更新，这里只打印日志
          debugPrint("更新水印失败");
        }
      } else {
        debugPrint("位置已更新，当前无照片");
      }

      // 通知UI更新
      if (!_disposed) {
        notifyListeners();
      }
    } catch (e) {
      debugPrint("刷新位置和水印失败: $e");
      rethrow;
    }
  }

  Future<bool> saveInspectionInfoPhoto() async {
    if (_currentInspection == null || _currentInspection!.photo == null) {
      return false;
    }
    Map<String, dynamic> inspectionData = {'photo': _currentInspection!.photo};
    return await saveInspectionInfo(inspectionData);
  }

  Future<bool> saveInspectionInfoName() async {
    String strName = nameController.text;
    _currentInspection?.name = strName;
    Map<String, dynamic> inspectionData = {'inspectionName': strName};
    return await saveInspectionInfo(inspectionData);
  }

  //巡检人名字
  Future<bool> saveInspectionInfoUserName() async {
    String strName = inspectorController.text;
    _currentInspection?.inspector = strName;
    Map<String, dynamic> inspectionData = {'inspectionPerson': strName};
    return await saveInspectionInfo(inspectionData);
  }

  Future<bool> saveInspectionInfoAddress() async {
    String strAddress = addressController.text;
    _currentInspection?.address = strAddress;
    Map<String, dynamic> inspectionData = {'location': strAddress};
    return await saveInspectionInfo(inspectionData);
  }

  Future<bool> saveInspectionInfo(Map<String, dynamic> inspectionData) async {
    if (_currentInspection == null) return false;

    try {
      await _processor.updateInspection(
        _currentInspection?.uid ?? '',
        inspectionData,
      );
      debugPrint("保存巡检信息成功");
      return true;
    } catch (e) {
      debugPrint("保存巡检信息失败: $e");
      return false;
    }
  }

  Future<List<DataInspectionRecordEntity>?>
      getTestDataForRecordImportEntity() async {
    return await _processor.getTestDataForRecordImportEntity();
  }

  Future<List<DataInspectionPointEntity>?> getTestDataForPointsImportEntity(
    String inspectionId,
  ) async {
    return await _processor.getTestPointsForInspectionEntity(inspectionId);
  }

  List<ICommManager> getInspectionSupportDevice() {
    return _multi
        .getManagerNotDisconnect()
        .where((manager) => manager.usage == CommManagerUsage.inspection)
        .toList();
  }

  // 添加测试点
  Future<bool> createTestPoint(String pointName) async {
    if (pointName.isEmpty) {
      return false;
    }
    if (_currentInspection == null || _currentInspection!.uid.isEmpty) {
      return false;
    }

    String strTestPointUId = await _processor.createTestPoint(
      _currentInspection!.uid,
      pointName,
    );

    if (strTestPointUId == '') {
      return false;
    }

    currentInspection?.testPoints.add(
      TestPoint(name: pointName, uId: strTestPointUId),
    );

    // 检查是否已被释放
    if (!_disposed) {
      notifyListeners();
    }
    return true;
  }

  // 导入测试点 - 新增功能
  Future<bool> importTestPoints(
    List<String> pointUids,
    List<String> pointNames,
  ) async {
    if (_currentInspection == null || _currentInspection!.uid.isEmpty) {
      debugPrint("当前没有巡检记录，无法导入测试点");
      return false;
    }

    if (pointUids.isEmpty ||
        pointNames.isEmpty ||
        pointUids.length != pointNames.length) {
      debugPrint("导入数据无效");
      return false;
    }

    try {
      // 批量导入测试点
      for (int i = 0; i < pointUids.length; i++) {
        String pointName = pointNames[i];

        // 创建测试点
        String newPointUid = await _processor.createTestPoint(
          _currentInspection!.uid,
          pointName,
        );

        if (newPointUid.isNotEmpty) {
          currentInspection?.testPoints.add(
            TestPoint(name: pointName, uId: newPointUid),
          );
        } else {
          debugPrint("导入测试点失败: $pointName");
        }
      }

      if (!_disposed) {
        notifyListeners();
      }
      debugPrint("成功导入 ${pointUids.length} 个测试点");
      return true;
    } catch (e) {
      debugPrint("导入测试点失败: $e");
      return false;
    }
  }

  // 验证巡检信息完整性 - 新增功能
  ValidationResult validateInspectionInfo() {
    List<String> errors = [];

    // 检查巡检名称
    if (nameController.text.trim().isEmpty) {
      errors.add(_t('inspection.validation.name_required'));
    }

    // 检查巡检人姓名
    if (inspectorController.text.trim().isEmpty) {
      errors.add(_t('inspection.validation.inspector_required'));
    }

    // 检查巡检地址
    if (addressController.text.trim().isEmpty) {
      errors.add(_t('inspection.validation.address_required'));
    }

    // 检查照片
    if (_currentInspection?.photo == null) {
      errors.add(_t('inspection.validation.photo_required'));
    }

    // 检查测试点
    if (_currentInspection?.testPoints.isEmpty ?? true) {
      errors.add(_t('inspection.validation.point_required'));
    } else {
      // 检查是否有测试点没有数据
      int emptyPointCount = 0;
      for (var point in _currentInspection!.testPoints) {
        if (point.data.isEmpty) {
          emptyPointCount++;
        }
      }
      if (emptyPointCount > 0) {
        errors.add(
          _t(
            'inspection.validation.empty_points',
          ).replaceAll('{count}', '$emptyPointCount'),
        );
      }
    }

    return ValidationResult(isValid: errors.isEmpty, errors: errors);
  }

  // 完成巡检 - 优化验证逻辑
  Future<bool> completeInspection() async {
    if (_currentInspection == null || _currentInspection!.uid.isEmpty) {
      return false;
    }

    // 验证信息完整性
    ValidationResult validation = validateInspectionInfo();
    if (!validation.isValid) {
      debugPrint("巡检信息不完整: ${validation.errors.join(', ')}");
      return false;
    }

    try {
      // 停止所有数据收集
      for (var point in currentInspection!.testPoints) {
        point.isCollecting = false;
      }
      currentCollectingPointIndex = null;

      // 保存最新的基本信息
      _currentInspection!.name = nameController.text.trim();
      _currentInspection!.inspector = inspectorController.text.trim();
      _currentInspection!.address = addressController.text.trim();

      var strInspectionUId = _currentInspection!.uid;

      // 更新巡检状态为完成
      bool bRet = await _processor.submitInspection(strInspectionUId);

      if (bRet) {
        // syncUploadToServer 会检查用户是否登录以及是否启用了数据同步。
        // 同步失败不影响本地巡检完成状态，记录会保持未同步并可在之后重试。
        if (_syncService != null) {
          try {
            final syncResult = await _syncService.syncUploadToServer(
              includeInspectionReports: true,
            );
            if (!syncResult.success) {
              Log.i(
                  '[InspectionViewModel] 完成巡检后自动同步未执行: ${syncResult.message}');
            }
          } catch (e, stackTrace) {
            Log.e(
              '[InspectionViewModel] 完成巡检后自动同步失败',
              error: e,
              stackTrace: stackTrace,
            );
          }
        }

        _currentInspection = null;
        _selectedDevice = '';
        _processor.runningSectionProvider.setInspectionTestPointUId('', '');
        _processor.runningSectionProvider.setInspectionConnectionId('');
        _clearControllers();
        if (!_disposed) {
          notifyListeners();
        }
        debugPrint("巡检完成并提交成功");
      }

      return bRet;
    } catch (e) {
      debugPrint("完成巡检失败: $e");
      return false;
    }
  }

  // 取消巡检
  Future<bool> cancelInspection() async {
    if (_currentInspection == null || _currentInspection!.uid.isEmpty) {
      return false;
    }

    try {
      // 停止所有采集
      for (var point in currentInspection!.testPoints) {
        point.isCollecting = false;
      }
      currentCollectingPointIndex = null;

      var strInspectionUId = _currentInspection!.uid;
      await _processor.deleteInspection(strInspectionUId);

      _currentInspection = null;
      _selectedDevice = '';
      _processor.runningSectionProvider.setInspectionTestPointUId('', '');
      _processor.runningSectionProvider.setInspectionConnectionId('');
      _clearControllers();

      if (!_disposed) {
        notifyListeners();
      }

      debugPrint("巡检已取消并删除");
      return true;
    } catch (e) {
      debugPrint("取消巡检失败: $e");
      return false;
    }
  }

  void setSelectedDevice(String? deviceId) {
    _selectedDevice = deviceId;
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _setLoading(bool loading) {
    _isLoading = loading;
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true; // 标记为已释放
    _unsubscribeInspectionDataAppend();
    nameController.dispose();
    inspectorController.dispose();
    addressController.dispose();
    super.dispose();
  }
}

// 验证结果类
class ValidationResult {
  final bool isValid;
  final List<String> errors;

  ValidationResult({required this.isValid, required this.errors});
}
