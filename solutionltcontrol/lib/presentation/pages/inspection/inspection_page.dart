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

// 数据模型
class TestData {
  final DateTime receiveTime;
  final double value;
  final String id;

  TestData({required this.receiveTime, required this.value, required this.id});
}

class TestPoint {
  String name;
  List<TestData> data;
  bool isCollecting;
  bool isExpanded;
  String uId;

  TestPoint({
    required this.name,
    required this.uId,
    List<TestData> data = const [],
    this.isCollecting = false,
    this.isExpanded = true,
  }) : data = List.from(data);
}

class InspectionInfo {
  File? photo;
  String name;
  String inspector;
  String address;
  DateTime time;
  List<TestPoint> testPoints;

  InspectionInfo({
    this.photo,
    this.name = '',
    this.inspector = '',
    this.address = '',
    required this.time,
    List<TestPoint>? testPoints,
  }) : testPoints = testPoints != null ? List.from(testPoints) : [];
}

class InspectionPage extends StatefulWidget {
  @override
  _InspectionPageState createState() => _InspectionPageState();
}

class _InspectionPageState extends State<InspectionPage> {
  String? selectedDevice = "";

  ///当前创建的巡检Id
  String strInspectionUId = "";
  InspectionInfo? currentInspection;
  final ImagePicker _picker = ImagePicker();
  final Location _location = Location();

  final _nameController = TextEditingController();
  final _inspectorController = TextEditingController();
  final _addressController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _inspectorController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  // 创建新巡检
  void _createNewInspection(SimpleDataProcessor processor) async {
    //添加一条数据到数据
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
    });
  }

  // 拍照并添加水印
  Future<void> _takePictureWithWatermark() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 80,
      );

      if (image != null) {
        // 获取位置信息
        LocationData locationData = await _location.getLocation();
        List<Placemark> placemarks = await placemarkFromCoordinates(
          locationData.latitude!,
          locationData.longitude!,
        );

        String address = "未知位置";
        if (placemarks.isNotEmpty) {
          Placemark place = placemarks.first;
          address = "${place.locality ?? ''} ${place.street ?? ''}";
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
      }
    } catch (e) {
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
    final weekdayFormat = DateFormat('EEEE', 'zh_CN');

    final watermarkText =
        '${dateFormat.format(now)} ${weekdayFormat.format(now)}\n$address';

    // 设置文本样式
    final textStyle = ui.TextStyle(
      color: Colors.white,
      fontSize: 24,
      fontWeight: FontWeight.bold,
    );

    final paragraphStyle = ui.ParagraphStyle();

    final builder = ui.ParagraphBuilder(paragraphStyle)
      ..pushStyle(textStyle)
      ..addText(watermarkText);

    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: image.width.toDouble() - 40));

    // 绘制半透明背景
    final backgroundPaint = Paint()..color = Colors.black.withOpacity(0.7);

    final backgroundRect = Rect.fromLTWH(
      10,
      image.height - paragraph.height - 30,
      paragraph.longestLine + 20,
      paragraph.height + 20,
    );

    canvas.drawRect(backgroundRect, backgroundPaint);

    // 绘制水印文本
    canvas.drawParagraph(
      paragraph,
      Offset(20, image.height - paragraph.height - 20),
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
              onPressed: () {
                _createTestPoinntQ(pointName);
              },
              child: Text('取消'),
            ),
            ElevatedButton(onPressed: () {}, child: Text('添加')),
          ],
        );
      },
    );
  }

  void _createTestPoinntQ(String pointName) async {
    if (pointName.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    final processor = context.watch<SimpleDataProcessor>();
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

  // 开始/停止数据收集
  void _toggleDataCollection(int pointIndex) {
    setState(() {
      final point = currentInspection!.testPoints[pointIndex];
      if (point.isCollecting) {
        point.isCollecting = false;
      } else {
        point.isCollecting = true;
        _simulateDataCollection(pointIndex);
      }
    });
  }

  // 模拟数据收集
  void _simulateDataCollection(int pointIndex) async {
    final point = currentInspection!.testPoints[pointIndex];
    final processor = context.read<SimpleDataProcessor>();

    while (point.isCollecting && mounted) {
      await Future.delayed(const Duration(seconds: 2));

      if (point.isCollecting && mounted) {
        try {
          // 找到对应的设备组
          final deviceGroup = processor.listDeviceGroupData.firstWhere(
            (device) => device.deviceGroupId == selectedDevice,
          );

          if (deviceGroup.data.isNotEmpty) {
            var deviceData = deviceGroup.data.last;

            // 你自己的方法：从 deviceData 提取数值
            final value = deviceData.dValue;

            setState(() {
              final testData = TestData(
                receiveTime: DateTime.now(),
                value: value,
                id: DateTime.now().millisecondsSinceEpoch.toString(),
              );
              point.data.add(testData);
            });
          }
        } catch (e) {
          debugPrint("获取设备数据失败: $e");
        }
      }
    }
  }

  // 删除测试数据
  void _deleteTestData(int pointIndex, String dataId) {
    setState(() {
      currentInspection!.testPoints[pointIndex].data.removeWhere(
        (data) => data.id == dataId,
      );
    });
  }

  // 完成巡检
  void _completeInspection() {
    if (currentInspection != null) {
      // 停止所有数据收集
      for (var point in currentInspection!.testPoints) {
        point.isCollecting = false;
      }

      // 保存巡检信息
      currentInspection!.name = _nameController.text;
      currentInspection!.inspector = _inspectorController.text;
      currentInspection!.address = _addressController.text;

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
                  });
                },
                child: Text('确定'),
              ),
            ],
          );
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final processor = context.watch<SimpleDataProcessor>();
    final ncount = processor.listDeviceGroupData.length;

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
      length: 2, // 这里只有2个Tab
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

  // 基本信息区域
  Widget _buildBasicInfoSection() {
    return SingleChildScrollView(
      padding: EdgeInsets.all(16),
      child: Row(
        children: [
          // 左侧照片
          Expanded(
            flex: 1,
            child: GestureDetector(
              onTap: _takePictureWithWatermark,
              child: Container(
                height: 200,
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
                        ),
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.camera_alt, size: 40, color: Colors.grey),
                          SizedBox(height: 8),
                          Text(
                            '点击拍照',
                            style: TextStyle(color: Colors.grey, fontSize: 12),
                          ),
                        ],
                      ),
              ),
            ),
          ),
          SizedBox(width: 16),
          // 右侧信息表单
          Expanded(
            flex: 2,
            child: Column(
              children: [
                TextField(
                  controller: _nameController,
                  style: TextStyle(fontSize: 14),
                  decoration: InputDecoration(
                    labelText: '巡检名称',
                    labelStyle: TextStyle(fontSize: 12),
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.assignment, size: 18),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                ),
                SizedBox(height: 12),
                TextField(
                  controller: _inspectorController,
                  style: TextStyle(fontSize: 14),
                  decoration: InputDecoration(
                    labelText: '巡检人姓名',
                    labelStyle: TextStyle(fontSize: 12),
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.person, size: 18),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                ),
                SizedBox(height: 12),
                TextField(
                  controller: _addressController,
                  style: TextStyle(fontSize: 14),
                  decoration: InputDecoration(
                    labelText: '巡检地址',
                    labelStyle: TextStyle(fontSize: 12),
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.location_on, size: 18),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                ),
                SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.access_time,
                        color: Colors.grey[600],
                        size: 18,
                      ),
                      SizedBox(width: 12),
                      Text(
                        '巡检时间: ${DateFormat('yyyy-MM-dd HH:mm').format(currentInspection!.time)}',
                        style: TextStyle(fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ],
            ),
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
                      onPressed: () {
                        setState(() {
                          currentInspection = null;
                        });
                      },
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

    return Card(
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          // 测试点头部
          ListTile(
            title: Text(
              point.name,
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text('数据条数: ${point.data.length}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ElevatedButton(
                  onPressed: () => _toggleDataCollection(index),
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
                          '接收时间',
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

  // 底部操作按钮
  Widget _buildBottomActions() {
    return Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 4,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: ElevatedButton(
              onPressed: _completeInspection,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                padding: EdgeInsets.symmetric(vertical: 16),
              ),
              child: Text('完成巡检', style: TextStyle(fontSize: 16)),
            ),
          ),
          SizedBox(width: 16),
          ElevatedButton(
            onPressed: () {
              setState(() {
                currentInspection = null;
              });
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.grey,
              padding: EdgeInsets.symmetric(vertical: 16, horizontal: 24),
            ),
            child: Text('取消', style: TextStyle(fontSize: 16)),
          ),
        ],
      ),
    );
  }
}
