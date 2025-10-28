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

  final nameController = TextEditingController();
  final inspectorController = TextEditingController();
  final addressController = TextEditingController();

  final ImagePicker _picker = ImagePicker();
  final Location _location = Location();

  // --- 逻辑方法 ---

  // 加载最近一次未完成的巡检记录
  Future<void> _loadLastUnfinishedInspection() async {
    _setLoading(true);
    // ... (从 inspection_page.dart 剪切 _loadLastUnfinishedInspection 的全部逻辑)
    // 注意：所有 setState({...}) 都替换为 notifyListeners()
    // 例如:
    // setState(() { ... }); -> _currentInspection = ...; notifyListeners();
    _setLoading(false);
  }

  // 创建新巡检
  Future<void> createNewInspection() async {
    // ... (从 inspection_page.dart 剪切 _createNewInspection 的全部逻辑)
    // ...
    _currentInspection = InspectionInfo(time: DateTime.now());
    nameController.clear();
    inspectorController.clear();
    addressController.clear();
    _currentCollectingPointIndex = null;
    notifyListeners();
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
    nameController.dispose();
    inspectorController.dispose();
    addressController.dispose();
    super.dispose();
  }
}
