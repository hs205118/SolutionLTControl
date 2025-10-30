import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:location/location.dart';
import 'package:geocoding/geocoding.dart' hide Location;
import 'package:intl/intl.dart';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../../../../services/data/data_processor.dart';
import '../../../data/datasources/communication/i_comm_manager.dart';
import '../../../data/entity/data_inspection_point_entity.dart';
import '../../../data/entity/data_inspection_record_entity.dart';
import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import 'models/inspection_models.dart';
import 'watermark_help.dart';

class InspectionViewModel extends ChangeNotifier {
  final SimpleDataProcessor _processor;
  SimpleDataProcessor get currentProcessor => _processor;

  final MultiCommManager _multi;
  //当前UI模型管控的数据
  InspectionInfo? _currentInspection;
  InspectionInfo? get currentInspection => _currentInspection;

  String get inspectionUId => _currentInspection?.uid ?? "";

  final nameController = TextEditingController();
  final inspectorController = TextEditingController();
  final addressController = TextEditingController();

  final WatermarkHelper _watermarkHelp = WatermarkHelper();

  int? currentCollectingPointIndex; // 当前正在采集的测试点索引

  InspectionViewModel(this._processor, this._multi) {
    //初始化加载数据
    _loadLastUnfinishedInspection();
  }

  // 加载最近一次未完成的巡检记录
  Future<void> _loadLastUnfinishedInspection() async {
    _setLoading(true);
    try {
      // 获取状态为0的最近一次巡检记录
      var curInspectionEntity = await _processor
          .getLastUnfinishedInspectionEntity();
      if (curInspectionEntity != null) {
        debugPrint("查询到巡检历史记录: ${curInspectionEntity.uid}");
        _currentInspection = InspectionInfo.fromEntity(curInspectionEntity);

        // 加载测试点和测试数据
        await _loadTestPointsForInspection(_currentInspection!.uid);

        //更新UI内容
        nameController.text = _currentInspection!.name;
        inspectorController.text = _currentInspection!.inspector;
        addressController.text = _currentInspection!.address;
      } else {
        _currentInspection = null;
        debugPrint("没有查询到巡检历史记录");
        //清空UI内容
        nameController.clear();
        inspectorController.clear();
        addressController.clear();
      }
      //对应测试点也查询出来
    } catch (e) {
      debugPrint("加载未完成巡检记录失败: $e");
      //查询失败的时候，则默认没有这个记录
      //当没有历史巡检记录的时候，UI就显示创建巡检对话框
      _currentInspection = null;

      //清空UI内容
      nameController.clear();
      inspectorController.clear();
      addressController.clear();
    }

    //通知UI去刷新
    notifyListeners();

    _setLoading(false);
  }

  // 加载巡检的测试点数据
  Future<void> _loadTestPointsForInspection(String inspectionId) async {
    try {
      final testPoints = await _processor.getTestPointsForInspectionEntity(
        inspectionId,
      );
      _currentInspection!.testPoints.clear();

      if (testPoints != null && testPoints.isNotEmpty) {
        //更新测试点列表
        for (var testPointData in testPoints) {
          final testPoint = TestPoint.fromEntity(testPointData);

          // 加载该测试点的测试数据
          _loadTestDataForPoint(testPoint, testPointData.uid ?? '');

          currentInspection!.testPoints.add(testPoint);
        }
      }
    } catch (e) {
      debugPrint("加载测试点数据失败: $e");
    }
  }

  // 加载测试点的测试数据
  Future<void> _loadTestDataForPoint(
    TestPoint testPoint,
    String testPointId,
  ) async {
    try {
      final testDataList = await _processor.getTestDataForPointEntity(
        testPointId,
      );

      if (testDataList != null && testDataList.isNotEmpty) {
        for (var data in testDataList) {
          final testData = TestData.fromEntity(data);
          testPoint.data.add(testData);
        }
      }
    } catch (e) {
      debugPrint("加载测试数据失败: $e");
    }
  }

  // 创建新巡检
  Future<bool> createNewInspection() async {
    //添加一条数据到数据库，状态为0
    final curId = await _processor.createInspection();
    if (curId == '') {
      return false;
    }
    //创建一个巡检成功
    _currentInspection = InspectionInfo(uid: curId, time: DateTime.now());
    _currentCollectingPointIndex = null;
    notifyListeners();

    return true;
  }

  // 拍照并添加水印
  Future<void> takePictureWithWatermark() async {
    final result = await _watermarkHelp.takePictureWithWatermark();
    // 如果用户取消了拍照或过程中发生错误，result 会是 null
    if (result == null) {
      debugPrint("拍照操作被取消或失败。");
      // 可以在这里设置一个错误状态，让UI显示SnackBar
      // e.g., setErrorMessage("拍照失败！");
      return;
    }
    // 操作成功，使用返回的结果来更新 ViewModel 的状态
    if (_currentInspection != null) {
      _currentInspection!.photo = result.imageBytes;
      if (addressController.text.isEmpty && result.address != "位置获取失败") {
        addressController.text = result.address;
      }

      // 通知UI更新
      notifyListeners();

      // 将包含新照片的数据保存到数据库
      await saveInspectionInfoPhoto();
    }
  }

  Future<bool> saveInspectionInfoPhoto() async {
    if (_currentInspection == null) return false;
    Map<String, dynamic> inspectionData = {'photo': _currentInspection!.photo};
    return await saveInspectionInfo(inspectionData);
  }

  // 保存巡检基本信息
  Future<bool> saveInspectionInfoName() async {
    String strName = nameController.text;
    Map<String, dynamic> inspectionData = {'name': strName};
    return await saveInspectionInfo(inspectionData);
  }

  ///巡检人姓名
  Future<bool> saveInspectionInfoUserName() async {
    String strName = inspectorController.text;
    Map<String, dynamic> inspectionData = {'inspector': strName};
    return await saveInspectionInfo(inspectionData);
  }

  Future<bool> saveInspectionInfoAddress() async {
    String strAddress = addressController.text;
    Map<String, dynamic> inspectionData = {'address': strAddress};
    return await saveInspectionInfo(inspectionData);
  }

  Future<bool> saveInspectionInfo(Map<String, dynamic> inspectionData) async {
    if (_currentInspection == null) return false;
    // 调用数据处理器保存信息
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

  //测试点

  // --- 状态 ---

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _selectedDevice;
  String? get selectedDevice => _selectedDevice;

  int? _currentCollectingPointIndex;

  final ImagePicker _picker = ImagePicker();
  final Location _location = Location();

  // 加载最近一次未完成的巡检记录

  List<ICommManager> getInspectionSupportDevice() {
    return _multi.getManagerNotDisconnect();
  }

  // 添加测试点
  void _createTestPoint(String pointName) async {
    /*
    if (pointName.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    final processor = context.read<SimpleDataProcessor>();
    String strTestPointUId = await processor.createTestPoint(
      strInspectionUId,
      pointName,
    );
    if (strTestPointUId == '') {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text("错误"),
          content: Text("创建失败，操作数据库失败！"),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text("确定"),
            ),
          ],
        ),
      );
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      currentInspection?.testPoints.add(
        TestPoint(name: pointName, uId: strTestPointUId),
      );
    });
    Navigator.of(context).pop();
    */
  }

  // --- 逻辑方法 ---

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
    notifyListeners();
    return true;
  }

  // 开始/停止数据收集
  void toggleDataCollection(int pointIndex) {
    final point = currentInspection!.testPoints[pointIndex];

    if (point.isCollecting) {
      // 如果当前测试点正在采集，则停止
      point.isCollecting = false;
      currentCollectingPointIndex = null;
    } else {
      // 如果当前有其他测试点正在采集，先停止它们
      if (currentCollectingPointIndex != null) {
        currentInspection!
                .testPoints[currentCollectingPointIndex!]
                .isCollecting =
            false;
      }

      // 开始当前测试点的采集
      point.isCollecting = true;
      currentCollectingPointIndex = pointIndex;
      _collectDataFromDevice(pointIndex);
    }
  }

  // 从设备采集数据
  Future<void> _collectDataFromDevice(int pointIndex) async {
    // ... (从 inspection_page.dart 剪切 _collectDataFromDevice 的全部逻辑)
    // ...
    // setState(() { ... }); -> ...; notifyListeners();
  }

  // ... 其他所有逻辑方法 (_saveInspectionInfo, _deleteTestData, _completeInspection, _cancelInspection 等)
  // 都从 _InspectionPageState 剪切到这里，并把 setState 替换为 notifyListeners()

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
      // 删除巡检数据（包括测试点和测试数据）
      await _processor.deleteInspection(strInspectionUId);
      _currentInspection = null;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint("取消巡检失败: $e");
      notifyListeners();
      return false;
    }
  }

  Future<bool> completeInspection() async {
    if (_currentInspection == null || _currentInspection!.uid.isEmpty) {
      return false;
    }

    // 停止所有数据收集
    for (var point in currentInspection!.testPoints) {
      point.isCollecting = false;
    }
    currentCollectingPointIndex = null;

    // 保存巡检信息
    currentInspection!.name = nameController.text;
    currentInspection!.inspector = inspectorController.text;
    currentInspection!.address = addressController.text;
    var strInspectionUId = _currentInspection!.uid;
    // 更新巡检状态为完成（状态改为1）
    bool bRet = false;
    try {
      bRet = await _processor.submitInspection(strInspectionUId);
      if (bRet) {
        //成功则让UI刷新将当前显示的巡检不显示，去显示创建巡检页面
        _currentInspection = null;
        notifyListeners();
      }
    } catch (e) {
      debugPrint("完成巡检失败: $e");
      bRet = false;
    }
    return bRet;
  }

  void setSelectedDevice(String? deviceId) {
    _selectedDevice = deviceId;
    notifyListeners();
  }

  void _setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  @override
  void dispose() {
    super.dispose();
    nameController.dispose();
    inspectorController.dispose();
    addressController.dispose();
  }
}
