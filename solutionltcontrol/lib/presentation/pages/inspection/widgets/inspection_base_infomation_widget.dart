import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../inspection_view_model.dart';
import 'inspection_base_widget.dart';

class InspectionBaseInfomationWidget extends InspectionBaseWidget {
  const InspectionBaseInfomationWidget({super.key});

  @override
  State<InspectionBaseInfomationWidget> createState() =>
      _InspectionBaseInfomationWidgetState();
}

class _InspectionBaseInfomationWidgetState
    extends InspectionBaseWidgetState<InspectionBaseInfomationWidget> {
  //基本信息区域 - 修改为上下布局

  final _nameController = TextEditingController();
  final _inspectorController = TextEditingController();
  final _addressController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<InspectionViewModel>();
    final currentInspection = viewModel.currentInspection;

    return SingleChildScrollView(
      padding: EdgeInsets.all(16),
      child: Column(
        children: [
          // 上方照片区域
          GestureDetector(
            onTap: viewModel.takePictureWithWatermark,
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
                onChanged: (value) =>
                    viewModel.saveInspectionInfoName(_nameController.text),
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
                onChanged: (value) => viewModel.saveInspectionInfoUserName(
                  _inspectorController.text,
                ),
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
                onChanged: (value) => viewModel.saveInspectionInfoAddress(
                  _addressController.text,
                ),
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
}
