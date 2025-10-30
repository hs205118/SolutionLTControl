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

import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import 'inspection_view_model.dart';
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

  // ...existing code...
  @override
  Widget build(BuildContext context) {
    // 3. 这里就是“提供 ChangeNotifierProvider” 的地方
    // 我们用它来包裹整个页面的UI
    return ChangeNotifierProvider(
      // `create` 回调函数负责创建 ViewModel 的实例。
      // 它只会在 Widget 第一次构建时被调用一次。
      create: (context) => InspectionViewModel(
        // 如果ViewModel需要依赖其他服务，可以从上层Provider读取
        context.read<SimpleDataProcessor>(),
        widget.multi, // 将 multi manager 传递给 ViewModel
      ),
      // `ChangeNotifierProvider` 的 child 是页面的实际UI
      child: Scaffold(
        appBar: AppBar(title: Text('巡检管理'), elevation: 0),
        body: Consumer<InspectionViewModel>(
          builder: (context, vm, child) {
            // 使用 ViewModel 中的 currentInspection
            // 如果没有历史的巡检记录，则显示创建巡检按钮否则直接显示巡检页面
            return vm.currentInspection == null
                ? _buildInitialView(vm)
                : _buildInspectionView(vm);
          },
        ),
      ),
    );
  }

  // 初始页面视图（改为接收 ViewModel）
  Widget _buildInitialView(InspectionViewModel vm) {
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
            onPressed: () async {
              await _createNewInspection(vm);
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

  Future<void> _createNewInspection(InspectionViewModel vm) async {
    // 使用 ViewModel 创建新巡检（如果 ViewModel 提供此方法）
    bool bSuccess = await vm.createNewInspection();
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
      return;
    }
  }

  // 巡检页面视图（改为接收 ViewModel，方便在内部使用 vm）
  Widget _buildInspectionView(InspectionViewModel vm) {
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
              children: [
                InspectionBaseInfomationWidget(),
                InspectionTestPointWidget(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ...existing code...
}
