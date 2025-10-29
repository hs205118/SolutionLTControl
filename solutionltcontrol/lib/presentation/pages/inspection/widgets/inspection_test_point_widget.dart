import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../inspection_view_model.dart';
import '../models/inspection_models.dart';
import 'inspection_base_widget.dart';

class InspectionTestPointWidget extends InspectionBaseWidget {
  const InspectionTestPointWidget({super.key});

  @override
  State<InspectionTestPointWidget> createState() =>
      _InspectionTestPointWidgetState();
}

class _InspectionTestPointWidgetState
    extends InspectionBaseWidgetState<InspectionTestPointWidget> {
  String? selectedDevice = "";

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<InspectionViewModel>();
    //final processor = viewModel.
    return Column(
      children: [
        // 标题
        Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          alignment: Alignment.centerLeft,
          child: const Text(
            '测试点数据',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        // 设备选择和按钮区域
        Container(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            children: [
              // 第一行：设备选择下拉框
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      decoration: const InputDecoration(
                        labelText: '选择数据源设备',
                        labelStyle: TextStyle(fontSize: 12),
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      items: viewModel
                          .getInspectionSupportDevice()
                          .map<DropdownMenuItem<String>>((mgr) {
                            final String name =
                                mgr.getDeviceName() ??
                                mgr.getDeviceType().toString();
                            return DropdownMenuItem<String>(
                              value: mgr.commManagerId,
                              child: Text(
                                name,
                                style: const TextStyle(fontSize: 14),
                              ),
                            );
                          })
                          .toList(),
                      initialValue:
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
              const SizedBox(height: 12),
              // 第二行：操作按钮
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        _addTestPoint(viewModel);
                      },
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text(
                        '添加测试点',
                        style: TextStyle(fontSize: 12),
                      ),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        _addTestPoint(viewModel);
                      },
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
            itemCount: viewModel.currentInspection?.testPoints.length ?? 0,
            itemBuilder: (context, index) {
              return _buildTestPointCard(viewModel, index);
            },
          ),
        ),
      ],
    );
  }

  // 测试点卡片
  Widget _buildTestPointCard(InspectionViewModel viewModel, int index) {
    final point = viewModel.currentInspection!.testPoints[index];
    final isCurrentlyCollecting =
        viewModel.currentCollectingPointIndex == index;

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
                      ? () => _toggleDataCollection(viewModel, index)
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
                                    _deleteTestData(viewModel, index, data.id),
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

  void _addTestPoint(InspectionViewModel viewModel) {
    debugPrint("添加测试点按钮点击");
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
              onPressed: () => _createTestPoint(viewModel, pointName),
              child: Text('添加'),
            ),
          ],
        );
      },
    );
  }

  void _createTestPoint(InspectionViewModel viewModel, String pointName) async {
    bool bSuccess = await viewModel.createTestPoint(pointName);
    Navigator.of(context).pop();
    if (!bSuccess) {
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
    }
  }

  // 开始/停止数据收集 - 修改为只允许一个测试点同时采集
  void _toggleDataCollection(InspectionViewModel viewModel, int pointIndex) {
    setState(() {
      final point = viewModel.currentInspection!.testPoints[pointIndex];

      if (point.isCollecting) {
        // 如果当前测试点正在采集，则停止
        point.isCollecting = false;
        viewModel.currentCollectingPointIndex = null;
      } else {
        // 如果当前有其他测试点正在采集，先停止它们
        if (viewModel.currentCollectingPointIndex != null) {
          viewModel
                  .currentInspection!
                  .testPoints[viewModel.currentCollectingPointIndex!]
                  .isCollecting =
              false;
        }

        // 开始当前测试点的采集
        point.isCollecting = true;
        viewModel.currentCollectingPointIndex = pointIndex;
        _collectDataFromDevice(viewModel, pointIndex);
      }
    });
  }

  // 删除测试数据
  void _deleteTestData(
    InspectionViewModel viewModel,
    int pointIndex,
    String dataId,
  ) async {
    final processor = viewModel.currentProcessor;

    try {
      await processor?.deleteTestData(dataId);
      setState(() {
        viewModel.currentInspection!.testPoints[pointIndex].data.removeWhere(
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

  // 从设备采集数据 - 使用真实设备数据
  void _collectDataFromDevice(
    InspectionViewModel viewModel,
    int pointIndex,
  ) async {
    final point = viewModel.currentInspection!.testPoints[pointIndex];
    final processor = viewModel.currentProcessor;

    while (point.isCollecting &&
        mounted &&
        viewModel.currentCollectingPointIndex == pointIndex) {
      await Future.delayed(const Duration(seconds: 2));

      if (point.isCollecting &&
          mounted &&
          viewModel.currentCollectingPointIndex == pointIndex) {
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

  // 完成巡检（提交）
  void _completeInspection() async {
    /*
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
    */
  }

  // 取消巡检 - 删除当前巡检数据
  void _cancelInspection() async {
    /*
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
    */
  }
}
