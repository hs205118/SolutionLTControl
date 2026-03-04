import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/running_section_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import '../../../../services/data/data_processor.dart';
import 'package:provider/provider.dart';

import 'package:solutionltcontrol/services/communication/multi_comm_manager.dart';
import 'inspection_view_model.dart';
import 'widgets/inspection_base_infomation_widget.dart';
import 'widgets/inspection_test_point_widget.dart';

class InspectionPage extends StatefulWidget {
  final MultiCommManager multi;

  const InspectionPage({super.key, required this.multi});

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
    final lang = context.watch<DownloadLanguageProvider>();
    final running = context.read<RunningSectionProvider>();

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
          title: Text(lang.translate('inspection.title')),
          elevation: 0,
        ),
        body: Consumer<InspectionViewModel>(
          builder: (context, vm, child) {
            // 使用 ViewModel 中的 currentInspection
            // 如果没有历史的巡检记录，则显示创建巡检按钮否则直接显示巡检页面
            if (vm.currentInspection == null) {
              running.setIsInspection(false);
              return _buildInitialView(vm);
            } else {
              running.setIsInspection(true);
              return _buildInspectionView(vm);
            }
          },
        ),
      ),
    );
  }

  // 初始页面视图（改为接收 ViewModel）
  Widget _buildInitialView(InspectionViewModel vm) {
    final lang = context.watch<DownloadLanguageProvider>();

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.assignment_add,
            size: 100,
            color: Theme.of(context).primaryColor,
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () async {
              await _createNewInspection(vm);
            },
            icon: const Icon(Icons.add),
            label: Text(lang.translate('inspection.initial.create_button')),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 15),
              textStyle: const TextStyle(fontSize: 18),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _createNewInspection(InspectionViewModel vm) async {
    // 使用 ViewModel 创建新巡检（如果 ViewModel 提供此方法）
    final lang = context.read<DownloadLanguageProvider>();
    UserProvider userProvider = context.read<UserProvider>();
    bool bSuccess = await vm.createNewInspection(userProvider);
    if (!mounted) return;
    if (!bSuccess) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(lang.translate('inspection.create_failed_title')),
          content: Text(lang.translate('inspection.create_failed_content')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(lang.translate('common.ok')),
            ),
          ],
        ),
      );
      return;
    }
  }

  // 巡检页面视图（改为接收 ViewModel，方便在内部使用 vm）
  Widget _buildInspectionView(InspectionViewModel vm) {
    final lang = context.watch<DownloadLanguageProvider>();
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(
            tabs: [
              Tab(text: lang.translate('inspection.tab.base_info')),
              Tab(text: lang.translate('inspection.tab.test_points')),
            ],
          ),
          const Expanded(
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
