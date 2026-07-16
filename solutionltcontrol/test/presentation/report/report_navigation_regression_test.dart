import 'dart:async';
import 'dart:io';

import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_config_provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/config/user_provider.dart';
import 'package:solutionltcontrol/presentation/report/widgets/base_data_query_widget.dart';

void main() {
  test('Android 主 Activity 保留默认任务栈归属', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

    // 修改时间：2026-07-16  修改原因：防止后续再次将主 Activity
    // 配置为空 taskAffinity，否则系统保存页和微信都无法稳定返回原应用。
    expect(manifest, isNot(contains('android:taskAffinity=""')));
  });

  testWidgets('取消报告改名后弹窗完整移出且无 Flutter 断言', (tester) async {
    final language = DownloadLanguageProvider()
      ..currentLanguageData = {
        'mb_report.edit_report': '编辑报告',
        'mb_server.report_name': '报告名称',
        'common.cancel': '取消',
        'common.save': '保存',
      };
    final userProvider = UserProvider(purgeUserData: (_) async {});
    final key = GlobalKey<_ReportNameHarnessState>();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<DownloadLanguageProvider>.value(
            value: language,
          ),
          ChangeNotifierProvider<UserProvider>.value(value: userProvider),
        ],
        child: MaterialApp(home: _ReportNameHarness(key: key)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    expect(find.text('编辑报告'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(key.currentState?.result, isNull);
    expect(find.text('编辑报告'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('报告查询完成前页面销毁不会在 dispose 后 setState', (tester) async {
    final recordsCompleter = Completer<List<String>>();
    final userProvider = UserProvider(purgeUserData: (_) async {});

    await tester.pumpWidget(
      ChangeNotifierProvider<UserProvider>.value(
        value: userProvider,
        child: MaterialApp(
          home: _DelayedQueryHarness(recordsCompleter: recordsCompleter),
        ),
      ),
    );
    await tester.pump();

    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    recordsCompleter.complete(const []);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}

class _DelayedQueryHarness extends BaseDataQueryWidget<String> {
  final Completer<List<String>> recordsCompleter;

  const _DelayedQueryHarness({required this.recordsCompleter});

  @override
  State<_DelayedQueryHarness> createState() => _DelayedQueryHarnessState();
}

class _DelayedQueryHarnessState
    extends BaseDataQueryState<String, _DelayedQueryHarness> {
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();

  @override
  Future<int> getRecordsCount({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
  }) async =>
      0;

  @override
  Future<List<String>> queryRecordsPaginated({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    required int page,
    required int pageSize,
  }) =>
      widget.recordsCompleter.future;

  @override
  Future<void> deleteRecords(List<String> uids) async {}

  @override
  Future<void> deletePacket(String packetUid) async {}

  @override
  String getItemUid(String item) => item;

  @override
  String getExcelFileName() => 'test';

  @override
  String getExcelSheetName() => 'test';

  @override
  List<CellValue> getExcelHeaders() => const [];

  @override
  List<List<CellValue>> getExcelRowsForItem(
    String item,
    DownloadConfigProvider downloadConfigProvider,
  ) =>
      const [];

  @override
  Widget buildListItem(BuildContext context, String item, bool isSelected) =>
      const SizedBox.shrink();

  @override
  String getRecordTypeText() => 'test';

  @override
  void navigateToDetailPage(
    DownloadConfigProvider downloadConfigProvider,
    String item,
  ) {}
}

class _ReportNameHarness extends BaseDataQueryWidget<String> {
  const _ReportNameHarness({super.key});

  @override
  State<_ReportNameHarness> createState() => _ReportNameHarnessState();
}

class _ReportNameHarnessState
    extends BaseDataQueryState<String, _ReportNameHarness> {
  String? result;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: () async {
            result = await showReportNameEditDialog('原报告名');
          },
          child: const Text('编辑'),
        ),
      ),
    );
  }

  @override
  Future<int> getRecordsCount({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
  }) async =>
      0;

  @override
  Future<List<String>> queryRecordsPaginated({
    String? userCode,
    DateTime? startTime,
    DateTime? endTime,
    String? searchKeyword,
    required int page,
    required int pageSize,
  }) async =>
      const [];

  @override
  Future<void> deleteRecords(List<String> uids) async {}

  @override
  Future<void> deletePacket(String packetUid) async {}

  @override
  String getItemUid(String item) => item;

  @override
  String getExcelFileName() => 'test';

  @override
  String getExcelSheetName() => 'test';

  @override
  List<CellValue> getExcelHeaders() => const [];

  @override
  List<List<CellValue>> getExcelRowsForItem(
    String item,
    DownloadConfigProvider downloadConfigProvider,
  ) =>
      const [];

  @override
  Widget buildListItem(BuildContext context, String item, bool isSelected) =>
      const SizedBox.shrink();

  @override
  String getRecordTypeText() => 'test';

  @override
  void navigateToDetailPage(
    DownloadConfigProvider downloadConfigProvider,
    String item,
  ) {}
}
