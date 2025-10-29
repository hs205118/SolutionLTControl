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
import '../../../data/entity/data_inspection_record_entity.dart';
import '../../../services/communication/multi_comm_manager.dart';
import 'models/inspection_models.dart';

class InspectionViewModel extends ChangeNotifier {
  final SimpleDataProcessor _processor;
  final MultiCommManager _multi;
  //当前UI模型管控的数据
  InspectionInfo? _currentInspection;
  InspectionInfo? get currentInspection => _currentInspection;

  String get inspectionUId => _currentInspection?.uid ?? "";

  final nameController = TextEditingController();
  final inspectorController = TextEditingController();
  final addressController = TextEditingController();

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

    //final processor = context.read<SimpleDataProcessor>();

    // 构造要保存的数据
    //Map<String, dynamic> inspectionData = {
    //  'name': _nameController.text,
    //  'inspector': _inspectorController.text,
    //  'address': _addressController.text,
    //  'photo': currentInspection?.photo?.path ?? '',
    //};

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
      //ScaffoldMessenger.of(
      //  context,
      //).showSnackBar(SnackBar(content: Text('保存失败: $e')));
      return false;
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
    // ... (从 inspection_page.dart 剪切 _takePictureWithWatermark 的全部逻辑)
    // ...
    // setState(() { ... }); -> _currentInspection?.photo = ...; notifyListeners();
  }

  // 添加测试点
  Future<void> createTestPoint(String pointName) async {
    // ... (从 inspection_page.dart 剪切 _createTestPoint 的全部逻辑)
    // ...
    // setState(() { ... }); -> _currentInspection?.testPoints.add(...); notifyListeners();
  }

  // 开始/停止数据收集
  void toggleDataCollection(int pointIndex) {
    // ... (从 inspection_page.dart 剪切 _toggleDataCollection 的全部逻辑)
    // ...
    // setState(() { ... }); -> ...; notifyListeners();
    //if (point.isCollecting) {
    // _collectDataFromDevice(pointIndex);
    //}
  }

  // 从设备采集数据
  Future<void> _collectDataFromDevice(int pointIndex) async {
    // ... (从 inspection_page.dart 剪切 _collectDataFromDevice 的全部逻辑)
    // ...
    // setState(() { ... }); -> ...; notifyListeners();
  }

  // ... 其他所有逻辑方法 (_saveInspectionInfo, _deleteTestData, _completeInspection, _cancelInspection 等)
  // 都从 _InspectionPageState 剪切到这里，并把 setState 替换为 notifyListeners()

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
