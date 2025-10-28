import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:location/location.dart';
import 'package:geocoding/geocoding.dart' hide Location;
import 'package:intl/intl.dart';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../../../../services/data/data_processor.dart';
import 'package:provider/provider.dart';
import 'package:permission_handler/permission_handler.dart'
    hide PermissionStatus;

import '../../../services/communication/multi_comm_manager.dart';
import 'models/inspection_models.dart';
import 'widgets/inspection_base_infomation_widget.dart';
import 'widgets/inspection_test_point_widget.dart';

class InspectionPage extends StatefulWidget {
  final MultiCommManager multi;

  const InspectionPage({Key? key, required this.multi}) : super(key: key);

  @override
  State<InspectionPage> createState() => _InspectionPageState();
}

class _InspectionPageState extends State<InspectionPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text("巡检管理"),
          bottom: const TabBar(
            tabs: [
              Tab(text: "基本信息"),
              Tab(text: "测试点"),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            InspectionBaseInfomationWidget(multi: widget.multi),
            //ScanNetworkWidget(multi: widget.multi),
            InspectionTestPointWidget(multi: widget.multi),
          ],
        ),
      ),
    );
  }
}

class _InspectionPageState2 extends State<InspectionPage> {
  String? selectedDevice = "";

  ///当前创建的巡检Id
  String strInspectionUId = "";
  InspectionInfo? currentInspection;
  final ImagePicker _picker = ImagePicker();
  final Location _location = Location();

  final _nameController = TextEditingController();
  final _inspectorController = TextEditingController();
  final _addressController = TextEditingController();

  int? currentCollectingPointIndex; // 当前正在采集的测试点索引

  @override
  void initState() {
    super.initState();
    _loadLastUnfinishedInspection();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _inspectorController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  // 加载最近一次未完成的巡检记录
  void _loadLastUnfinishedInspection() async {
    final processor = context.read<SimpleDataProcessor>();

    try {
      // 获取状态为0的最近一次巡检记录
      final unfinishedInspection = await processor
          .getLastUnfinishedInspection();

      if (unfinishedInspection != null) {
        setState(() {
          strInspectionUId = unfinishedInspection['id'] ?? '';
          currentInspection = InspectionInfo(
            time: DateTime.parse(
              unfinishedInspection['time'] ?? DateTime.now().toIso8601String(),
            ),
          );

          _nameController.text = unfinishedInspection['name'] ?? '';
          _inspectorController.text = unfinishedInspection['inspector'] ?? '';
          _addressController.text = unfinishedInspection['address'] ?? '';

          // 如果有照片路径，加载照片
          if (unfinishedInspection['photo'] != null &&
              unfinishedInspection['photo'].toString().isNotEmpty) {
            final photoFile = File(unfinishedInspection['photo']);
            if (photoFile.existsSync()) {
              currentInspection!.photo = photoFile;
            }
          }
        });

        // 加载测试点和测试数据
        await _loadTestPointsForInspection(strInspectionUId);
      }
    } catch (e) {
      debugPrint("加载未完成巡检记录失败: $e");
    }
  }

  // 加载巡检的测试点数据
  Future<void> _loadTestPointsForInspection(String inspectionId) async {
    final processor = context.read<SimpleDataProcessor>();

    try {
      final testPoints = await processor.getTestPointsForInspection(
        inspectionId,
      );

      if (testPoints != null && testPoints.isNotEmpty) {
        setState(() {
          currentInspection!.testPoints.clear();

          for (var testPointData in testPoints) {
            final testPoint = TestPoint(
              name: testPointData['name'] ?? '',
              uId: testPointData['id'] ?? '',
              isCollecting: false,
              isExpanded: true,
            );

            // 加载该测试点的测试数据
            _loadTestDataForPoint(testPoint, testPointData['id']);

            currentInspection!.testPoints.add(testPoint);
          }
        });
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
    final processor = context.read<SimpleDataProcessor>();

    try {
      final testDataList = await processor.getTestDataForPoint(testPointId);

      if (testDataList != null && testDataList.isNotEmpty) {
        for (var data in testDataList) {
          final testData = TestData(
            receiveTime: DateTime.parse(data['receiveTime']),
            value: data['value']?.toDouble() ?? 0.0,
            id:
                data['id']?.toString() ??
                DateTime.now().millisecondsSinceEpoch.toString(),
          );
          testPoint.data.add(testData);
        }
      }
    } catch (e) {
      debugPrint("加载测试数据失败: $e");
    }
  }

  // 创建新巡检
  void _createNewInspection(SimpleDataProcessor processor) async {
    //添加一条数据到数据库，状态为0
    strInspectionUId = await processor.createInspection();
    if (strInspectionUId == '') {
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
      return;
    }
    setState(() {
      currentInspection = InspectionInfo(time: DateTime.now());
      _nameController.clear();
      _inspectorController.clear();
      _addressController.clear();
      currentCollectingPointIndex = null;
    });
  }

  // 请求权限
  Future<bool> _requestPermissions() async {
    // 请求相机权限
    /*
    PermissionStatus cameraStatus = await Permission.camera.request();

    // 请求位置权限
    PermissionStatus locationStatus = await Permission.locationWhenInUse
        .request();

    if (cameraStatus != PermissionStatus.granted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('需要相机权限才能拍照')));
      return false;
    }

    if (locationStatus != PermissionStatus.granted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('需要位置权限才能获取地理位置信息')));
      return false;
    }
    */
    return true;
  }

  // 保存巡检基本信息
  Future<void> _saveInspectionInfo() async {
    if (strInspectionUId.isEmpty) return;

    final processor = context.read<SimpleDataProcessor>();

    // 构造要保存的数据
    Map<String, dynamic> inspectionData = {
      'name': _nameController.text,
      'inspector': _inspectorController.text,
      'address': _addressController.text,
      'photo': currentInspection?.photo?.path ?? '',
    };

    // 调用数据处理器保存信息
    try {
      await processor.updateInspection(strInspectionUId, inspectionData);
      debugPrint("保存巡检信息成功");
    } catch (e) {
      debugPrint("保存巡检信息失败: $e");
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('保存失败: $e')));
    }
  }

  // 拍照并添加水印
  Future<void> _takePictureWithWatermark() async {
    try {
      // 检查并请求权限
      bool hasPermission = await _requestPermissions();
      if (!hasPermission) {
        return;
      }

      final XFile? image = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 80,
      );

      if (image != null) {
        // 获取位置信息
        try {
          bool serviceEnabled = await _location.serviceEnabled();
          if (!serviceEnabled) {
            serviceEnabled = await _location.requestService();
            if (!serviceEnabled) {
              throw Exception('位置服务未启用');
            }
          }

          PermissionStatus permissionGranted = await _location.hasPermission();
          if (permissionGranted == PermissionStatus.denied) {
            permissionGranted = await _location.requestPermission();
            if (permissionGranted != PermissionStatus.granted) {
              throw Exception('位置权限被拒绝');
            }
          }

          LocationData locationData = await _location.getLocation();
          List<Placemark> placemarks = await placemarkFromCoordinates(
            locationData.latitude!,
            locationData.longitude!,
          );

          String address = "未知位置";
          if (placemarks.isNotEmpty) {
            Placemark place = placemarks.first;
            address = "${place.locality ?? ''} ${place.street ?? ''}".trim();
            if (address.isEmpty) {
              address =
                  "${place.subAdministrativeArea ?? ''} ${place.administrativeArea ?? ''}"
                      .trim();
            }
            if (address.isEmpty) {
              address =
                  "纬度:${locationData.latitude!.toStringAsFixed(6)}, 经度:${locationData.longitude!.toStringAsFixed(6)}";
            }
          }

          // 添加水印
          File watermarkedImage = await _addWatermarkToImage(
            File(image.path),
            address,
          );

          setState(() {
            currentInspection?.photo = watermarkedImage;
            if (_addressController.text.isEmpty) {
              _addressController.text = address;
            }
          });

          // 保存信息到数据库
          await _saveInspectionInfo();
        } catch (e) {
          debugPrint("获取位置信息失败: $e");
          // 即使获取位置失败，也添加没有位置信息的水印
          File watermarkedImage = await _addWatermarkToImage(
            File(image.path),
            "位置获取失败",
          );

          setState(() {
            currentInspection?.photo = watermarkedImage;
          });

          // 保存信息到数据库
          await _saveInspectionInfo();
        }
      }
    } catch (e) {
      debugPrint("拍照失败: $e");
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('拍照失败: $e')));
    }
  }

  // 为图片添加水印
  Future<File> _addWatermarkToImage(File imageFile, String address) async {
    final Uint8List imageBytes = await imageFile.readAsBytes();
    final ui.Image image = await decodeImageFromList(imageBytes);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint();

    // 绘制原图
    canvas.drawImage(image, Offset.zero, paint);

    // 准备水印文本
    final now = DateTime.now();
    final dateFormat = DateFormat('yyyy-MM-dd HH:mm:ss');

    final watermarkText = '${dateFormat.format(now)}\n$address';

    // 设置文本样式 - 增加字体大小以确保清晰度
    final textStyle = ui.TextStyle(
      color: Colors.white,
      fontSize: 32, // 增加字体大小
      fontWeight: FontWeight.bold,
    );

    final paragraphStyle = ui.ParagraphStyle();

    final builder = ui.ParagraphBuilder(paragraphStyle)
      ..pushStyle(textStyle)
      ..addText(watermarkText);

    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: image.width.toDouble() - 60));

    // 绘制半透明背景
    final backgroundPaint = Paint()..color = Colors.black.withOpacity(0.8);

    final backgroundRect = Rect.fromLTWH(
      20,
      image.height - paragraph.height - 40,
      paragraph.longestLine + 40,
      paragraph.height + 30,
    );

    canvas.drawRect(backgroundRect, backgroundPaint);

    // 绘制水印文本
    canvas.drawParagraph(
      paragraph,
      Offset(40, image.height - paragraph.height - 25),
    );

    final picture = recorder.endRecording();
    final ui.Image watermarkedImage = await picture.toImage(
      image.width,
      image.height,
    );

    final ByteData? byteData = await watermarkedImage.toByteData(
      format: ui.ImageByteFormat.png,
    );
    final Uint8List pngBytes = byteData!.buffer.asUint8List();

    // 保存到临时文件
    final tempDir = await Directory.systemTemp.createTemp();
    final watermarkedFile = File(
      '${tempDir.path}/watermarked_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await watermarkedFile.writeAsBytes(pngBytes);

    return watermarkedFile;
  }

  // 添加测试点
  void _addTestPoint() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        String pointName = '';
        return AlertDialog(
          title: Text('添加测试点'),
          content: TextField(
            onChanged: (value) => pointName = value,
            decoration: InputDecoration(
              hintText: '输入测试点名称',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('取消'),
            ),
            ElevatedButton(
              onPressed: () => _createTestPoint(pointName),
              child: Text('添加'),
            ),
          ],
        );
      },
    );
  }

  void _createTestPoint(String pointName) async {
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
  }

  // 开始/停止数据收集 - 修改为只允许一个测试点同时采集
  void _toggleDataCollection(int pointIndex) {
    setState(() {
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
    });
  }

  // 从设备采集数据 - 使用真实设备数据
  void _collectDataFromDevice(int pointIndex) async {
    final point = currentInspection!.testPoints[pointIndex];
    final processor = context.read<SimpleDataProcessor>();

    while (point.isCollecting &&
        mounted &&
        currentCollectingPointIndex == pointIndex) {
      await Future.delayed(const Duration(seconds: 2));

      if (point.isCollecting &&
          mounted &&
          currentCollectingPointIndex == pointIndex) {
        try {
          // 检查是否有选择的设备
          if (selectedDevice == null || selectedDevice!.isEmpty) {
            debugPrint("未选择设备");
            continue;
          }

          // 找到对应的设备组
          final deviceGroupIndex = processor.listDeviceGroupData.indexWhere(
            (device) => device.deviceGroupId == selectedDevice,
          );

          if (deviceGroupIndex == -1) {
            debugPrint("未找到设备组");
            continue;
          }

          final device = processor.listDeviceGroupData[deviceGroupIndex];

          if (device.data.isNotEmpty) {
            var deviceData = device.data.last;

            // 从 deviceData 提取数值
            final value = deviceData.dValue;

            final testData = TestData(
              receiveTime: DateTime.now(),
              value: value,
              id: DateTime.now().millisecondsSinceEpoch.toString(),
            );

            setState(() {
              point.data.add(testData);
            });

            // 保存测试数据到数据库
            try {
              await processor.createTestData(
                point.uId,
                testData.receiveTime,
                value,
                testData.id,
              );
              debugPrint("测试数据保存成功: ${testData.value}");
            } catch (e) {
              debugPrint("保存测试数据失败: $e");
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text('保存测试数据失败: $e')));
            }
          } else {
            debugPrint("设备数据为空");
          }
        } catch (e) {
          debugPrint("获取设备数据失败: $e");
        }
      }
    }
  }

  // 删除测试数据
  void _deleteTestData(int pointIndex, String dataId) async {
    final processor = context.read<SimpleDataProcessor>();

    try {
      await processor.deleteTestData(dataId);
      setState(() {
        currentInspection!.testPoints[pointIndex].data.removeWhere(
          (data) => data.id == dataId,
        );
      });
      debugPrint("删除测试数据成功");
    } catch (e) {
      debugPrint("删除测试数据失败: $e");
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('删除测试数据失败: $e')));
    }
  }

  // 完成巡检（提交）
  void _completeInspection() async {
    if (currentInspection != null) {
      // 检查是否有测试点
      if (currentInspection!.testPoints.isEmpty) {
        showDialog(
          context: context,
          builder: (BuildContext context) {
            return AlertDialog(
              title: Text('提示'),
              content: Text('至少需要添加一个测试点才能完成巡检！'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text('确定'),
                ),
              ],
            );
          },
        );
        return;
      }

      // 停止所有数据收集
      for (var point in currentInspection!.testPoints) {
        point.isCollecting = false;
      }
      currentCollectingPointIndex = null;

      // 保存巡检信息
      currentInspection!.name = _nameController.text;
      currentInspection!.inspector = _inspectorController.text;
      currentInspection!.address = _addressController.text;

      // 更新巡检状态为完成（状态改为1）
      final processor = context.read<SimpleDataProcessor>();
      try {
        await processor.submitInspection(strInspectionUId);

        showDialog(
          context: context,
          builder: (BuildContext context) {
            return AlertDialog(
              title: Text('巡检完成'),
              content: Text('巡检数据已保存成功！'),
              actions: [
                ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    setState(() {
                      currentInspection = null;
                      strInspectionUId = "";
                    });
                  },
                  child: Text('确定'),
                ),
              ],
            );
          },
        );
      } catch (e) {
        debugPrint("完成巡检失败: $e");
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('完成巡检失败: $e')));
      }
    }
  }

  // 取消巡检 - 删除当前巡检数据
  void _cancelInspection() async {
    if (strInspectionUId.isNotEmpty) {
      final processor = context.read<SimpleDataProcessor>();

      try {
        // 停止所有采集
        for (var point in currentInspection!.testPoints) {
          point.isCollecting = false;
        }
        currentCollectingPointIndex = null;

        // 删除巡检数据（包括测试点和测试数据）
        await processor.deleteInspection(strInspectionUId);

        setState(() {
          currentInspection = null;
          strInspectionUId = "";
        });

        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('已取消巡检并删除相关数据')));
      } catch (e) {
        debugPrint("取消巡检失败: $e");
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('取消巡检失败: $e')));
      }
    } else {
      setState(() {
        currentInspection = null;
        strInspectionUId = "";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final processor = context.watch<SimpleDataProcessor>();

    return Scaffold(
      appBar: AppBar(title: Text('巡检管理'), elevation: 0),
      body: currentInspection == null
          ? _buildInitialView(processor)
          : _buildInspectionView(),
    );
  }

  // 初始页面视图
  Widget _buildInitialView(SimpleDataProcessor processor) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.assignment_add,
            size: 100,
            color: Theme.of(context).primaryColor,
          ),
          SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () {
              _createNewInspection(processor);
            },
            icon: Icon(Icons.add),
            label: Text('新建巡检'),
            style: ElevatedButton.styleFrom(
              padding: EdgeInsets.symmetric(horizontal: 30, vertical: 15),
              textStyle: TextStyle(fontSize: 18),
            ),
          ),
        ],
      ),
    );
  }

  // 巡检页面视图
  Widget _buildInspectionView() {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: "基本信息"),
              Tab(text: "测试点"),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [_buildBasicInfoSection(), _buildTestPointsSection()],
            ),
          ),
        ],
      ),
    );
  }

  // 基本信息区域 - 修改为上下布局
  Widget _buildBasicInfoSection() {
    return SingleChildScrollView(
      padding: EdgeInsets.all(16),
      child: Column(
        children: [
          // 上方照片区域
          GestureDetector(
            onTap: _takePictureWithWatermark,
            child: Container(
              width: double.infinity,
              height: 250, // 增加高度
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey),
                borderRadius: BorderRadius.circular(8),
              ),
              child: currentInspection?.photo != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(
                        currentInspection!.photo!,
                        fit: BoxFit.cover,
                        width: double.infinity,
                      ),
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.camera_alt, size: 60, color: Colors.grey),
                        SizedBox(height: 12),
                        Text(
                          '点击拍照',
                          style: TextStyle(color: Colors.grey, fontSize: 16),
                        ),
                      ],
                    ),
            ),
          ),
          SizedBox(height: 20),
          // 下方信息表单
          Column(
            children: [
              TextField(
                controller: _nameController,
                style: TextStyle(fontSize: 16),
                decoration: InputDecoration(
                  labelText: '巡检名称',
                  labelStyle: TextStyle(fontSize: 14),
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.assignment, size: 20),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                onChanged: (value) => _saveInspectionInfo(),
              ),
              SizedBox(height: 16),
              TextField(
                controller: _inspectorController,
                style: TextStyle(fontSize: 16),
                decoration: InputDecoration(
                  labelText: '巡检人姓名',
                  labelStyle: TextStyle(fontSize: 14),
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person, size: 20),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                onChanged: (value) => _saveInspectionInfo(),
              ),
              SizedBox(height: 16),
              TextField(
                controller: _addressController,
                style: TextStyle(fontSize: 16),
                decoration: InputDecoration(
                  labelText: '巡检地址',
                  labelStyle: TextStyle(fontSize: 14),
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.location_on, size: 20),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                onChanged: (value) => _saveInspectionInfo(),
              ),
              SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  children: [
                    Icon(Icons.access_time, color: Colors.grey[600], size: 20),
                    SizedBox(width: 16),
                    Text(
                      '巡检时间: ${DateFormat('yyyy-MM-dd HH:mm').format(currentInspection!.time)}',
                      style: TextStyle(fontSize: 16),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 测试点区域
  Widget _buildTestPointsSection() {
    final processor = context.watch<SimpleDataProcessor>();

    return Column(
      children: [
        // 标题
        Container(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
          alignment: Alignment.centerLeft,
          child: Text(
            '测试点数据',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        // 设备选择和按钮区域
        Container(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            children: [
              // 第一行：设备选择下拉框
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      decoration: InputDecoration(
                        labelText: '选择数据源设备',
                        labelStyle: TextStyle(fontSize: 12),
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      items: processor.listDeviceGroupData
                          .where((device) => device.data.isNotEmpty)
                          .map<DropdownMenuItem<String>>((device) {
                            String deviceName = device.data[0].deviceName;
                            return DropdownMenuItem<String>(
                              value: device.deviceGroupId,
                              child: Text(
                                deviceName,
                                style: const TextStyle(fontSize: 14),
                              ),
                            );
                          })
                          .toList(),
                      value:
                          (selectedDevice != null && selectedDevice!.isNotEmpty)
                          ? selectedDevice
                          : null,
                      onChanged: (String? newValue) {
                        setState(() {
                          selectedDevice = newValue ?? '';
                        });
                      },
                      isExpanded: true,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 12),
              // 第二行：操作按钮
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _addTestPoint,
                      icon: Icon(Icons.add, size: 16),
                      label: Text('添加测试点', style: TextStyle(fontSize: 12)),
                      style: ElevatedButton.styleFrom(
                        padding: EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _addTestPoint,
                      icon: Icon(Icons.add, size: 16),
                      label: Text('导入测试点', style: TextStyle(fontSize: 12)),
                      style: ElevatedButton.styleFrom(
                        padding: EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _completeInspection,
                      icon: Icon(Icons.check, size: 16),
                      label: Text('完成巡检', style: TextStyle(fontSize: 12)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        padding: EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _cancelInspection,
                      icon: Icon(Icons.cancel, size: 16),
                      label: Text('取消', style: TextStyle(fontSize: 12)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.grey,
                        padding: EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Divider(height: 1),
        // 测试点列表
        Expanded(
          child: ListView.builder(
            itemCount: currentInspection?.testPoints.length ?? 0,
            itemBuilder: (context, index) {
              return _buildTestPointCard(index);
            },
          ),
        ),
      ],
    );
  }

  // 测试点卡片
  Widget _buildTestPointCard(int index) {
    final point = currentInspection!.testPoints[index];
    final isCurrentlyCollecting = currentCollectingPointIndex == index;

    return Card(
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          // 测试点头部
          ListTile(
            title: Row(
              children: [
                Text(point.name, style: TextStyle(fontWeight: FontWeight.bold)),
                if (isCurrentlyCollecting)
                  Container(
                    margin: EdgeInsets.only(left: 8),
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.green,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '采集中',
                      style: TextStyle(color: Colors.white, fontSize: 10),
                    ),
                  ),
              ],
            ),
            subtitle: Text('数据条数: ${point.data.length}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ElevatedButton(
                  onPressed:
                      selectedDevice != null && selectedDevice!.isNotEmpty
                      ? () => _toggleDataCollection(index)
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: point.isCollecting
                        ? Colors.red
                        : Colors.green,
                  ),
                  child: Text(point.isCollecting ? '停止采集' : '开始采集'),
                ),
                IconButton(
                  icon: Icon(
                    point.isExpanded ? Icons.expand_less : Icons.expand_more,
                  ),
                  onPressed: () {
                    setState(() {
                      point.isExpanded = !point.isExpanded;
                    });
                  },
                ),
              ],
            ),
          ),
          // 数据表格（可折叠）
          if (point.isExpanded && point.data.isNotEmpty)
            Container(
              margin: EdgeInsets.all(16),
              child: Table(
                border: TableBorder.all(color: Colors.grey),
                children: [
                  // 表头
                  TableRow(
                    decoration: BoxDecoration(color: Colors.grey[200]),
                    children: [
                      Padding(
                        padding: EdgeInsets.all(8),
                        child: Text(
                          '时间',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.all(8),
                        child: Text(
                          '数值',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.all(8),
                        child: Text(
                          '操作',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  // 数据行
                  ...point.data
                      .map(
                        (data) => TableRow(
                          children: [
                            Padding(
                              padding: EdgeInsets.all(8),
                              child: Text(
                                DateFormat('HH:mm:ss').format(data.receiveTime),
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.all(8),
                              child: Text(data.value.toStringAsFixed(2)),
                            ),
                            Padding(
                              padding: EdgeInsets.all(8),
                              child: IconButton(
                                icon: Icon(
                                  Icons.delete,
                                  size: 18,
                                  color: Colors.red,
                                ),
                                onPressed: () =>
                                    _deleteTestData(index, data.id),
                              ),
                            ),
                          ],
                        ),
                      )
                      .toList(),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
