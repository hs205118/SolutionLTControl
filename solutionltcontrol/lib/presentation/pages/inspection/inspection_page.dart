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
        appBar: AppBar(
          title: const Text("巡检管理"),
          bottom: TabBar(
            controller: _tabController, // 将 controller 关联到 TabBar
            tabs: const [
              Tab(text: "基本信息"),
              Tab(text: "测试点"),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tabController, // 将 controller 关联到 TabBarView
          children: [
            // 子Widget现在可以直接从 Provider 获取 ViewModel，不再需要手动传递 multi
            const InspectionBaseInfomationWidget(),
            const InspectionTestPointWidget(),
          ],
        ),
      ),
    );
  }
}
