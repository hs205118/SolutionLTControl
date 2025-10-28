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
import '../../../services/communication/multi_comm_manager.dart';
import 'models/inspection_models.dart';

class InspectionViewModel extends ChangeNotifier {
  final SimpleDataProcessor _processor;
  final MultiCommManager multi;
  InspectionViewModel(this._processor, this.multi) {
    _loadLastUnfinishedInspection();
  }

  // --- 状态 ---
  InspectionInfo? _currentInspection;
  InspectionInfo? get currentInspection => _currentInspection;

  String _strInspectionUId = "";
  String get inspectionUId => _strInspectionUId;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _selectedDevice;
  String? get selectedDevice => _selectedDevice;

  int? _currentCollectingPointIndex;

  final ImagePicker _picker = ImagePicker();
  final Location _location = Location();

  // 加载最近一次未完成的巡检记录
  Future<void> _loadLastUnfinishedInspection() async {
    _setLoading(true);
    // ... (从 inspection_page.dart 剪切 _loadLastUnfinishedInspection 的全部逻辑)
    // 注意：所有 setState({...}) 都替换为 notifyListeners()
    // 例如:
    // setState(() { ... }); -> _currentInspection = ...; notifyListeners();

    try {
      // 获取状态为0的最近一次巡检记录
      final unfinishedInspection = await _processor
          .getLastUnfinishedInspection();

      if (unfinishedInspection != null) {
        _strInspectionUId = unfinishedInspection['id'] ?? '';
        _currentInspection = InspectionInfo(
          time: DateTime.parse(
            unfinishedInspection['time'] ?? DateTime.now().toIso8601String(),
          ),
        );

        //_nameController.text = unfinishedInspection['name'] ?? '';
        //_inspectorController.text = unfinishedInspection['inspector'] ?? '';
        //_addressController.text = unfinishedInspection['address'] ?? '';

        // 如果有照片路径，加载照片
        if (unfinishedInspection['photo'] != null &&
            unfinishedInspection['photo'].toString().isNotEmpty) {
          final photoFile = File(unfinishedInspection['photo']);
          if (photoFile.existsSync()) {
            currentInspection!.photo = photoFile;
          }
        }

        // 加载测试点和测试数据
        //await _loadTestPointsForInspection(strInspectionUId);

        //通知UI去刷新数据
        notifyListeners();
      }
    } catch (e) {
      debugPrint("加载未完成巡检记录失败: $e");
    }

    _setLoading(false);
  }

  List<ICommManager> getInspectionSupportDevice() {
    return multi.getManagerNotDisconnect();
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
  Future<bool> saveInspectionInfoName(String strName) async {
    Map<String, dynamic> inspectionData = {'name': strName};
    return await saveInspectionInfo(inspectionData);
  }

  ///巡检人姓名
  Future<bool> saveInspectionInfoUserName(String strName) async {
    Map<String, dynamic> inspectionData = {'inspector': strName};
    return await saveInspectionInfo(inspectionData);
  }

  Future<bool> saveInspectionInfoAddress(String strAddress) async {
    Map<String, dynamic> inspectionData = {'address': strAddress};
    return await saveInspectionInfo(inspectionData);
  }

  Future<bool> saveInspectionInfo(Map<String, dynamic> inspectionData) async {
    if (_strInspectionUId.isEmpty) return false;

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
      await _processor.updateInspection(_strInspectionUId, inspectionData);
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
    _strInspectionUId = await _processor.createInspection();
    if (_strInspectionUId == '') {
      return false;
    }
    //创建一个巡检成功
    _currentInspection = InspectionInfo(time: DateTime.now());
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
  }
}
