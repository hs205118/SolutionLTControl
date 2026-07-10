import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';

/// 数据库调试页面 - 用于查看和验证数据库内容
class DatabaseDebugPage extends StatefulWidget {
  const DatabaseDebugPage({super.key});

  @override
  State<DatabaseDebugPage> createState() => _DatabaseDebugPageState();
}

class _DatabaseDebugPageState extends State<DatabaseDebugPage> {
  // 使用 GetIt 获取单例
  AppDatabase get _appDb => GetIt.I<AppDatabase>();

  List<String> _tables = [];
  String? _selectedTable;
  List<Map<String, dynamic>> _tableData = [];
  List<String> _columns = [];
  bool _isLoading = false;
  String? _error;
  String _customQuery = '';
  List<Map<String, dynamic>> _queryResult = [];
  List<String> _queryColumns = [];
  String _dbPath = '';

  @override
  void initState() {
    super.initState();
    _loadTables();
  }

  Future<void> _loadTables() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final db = await _appDb.database;
      _dbPath = db.path;

      // 首先检查 sqlite_master 表是否存在
      final result = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' ORDER BY name",
      );

      debugPrint('[DatabaseDebug] 数据库路径: ${db.path}');
      debugPrint('[DatabaseDebug] 查询到的表: $result');

      setState(() {
        _tables = result.map((e) => e['name'] as String).toList();
        _isLoading = false;
      });
    } catch (e, stack) {
      debugPrint('[DatabaseDebug] 加载表失败: $e');
      debugPrint('[DatabaseDebug] Stack: $stack');
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _loadTableData(String tableName) async {
    setState(() {
      _isLoading = true;
      _error = null;
      _selectedTable = tableName;
    });

    try {
      final db = await _appDb.database;

      // 获取表结构
      final tableInfo = await db.rawQuery("PRAGMA table_info($tableName)");
      _columns = tableInfo.map((e) => e['name'] as String).toList();

      // 获取数据（限制100条）
      final data = await db.rawQuery("SELECT * FROM $tableName LIMIT 100");

      setState(() {
        _tableData = data;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _executeCustomQuery() async {
    if (_customQuery.trim().isEmpty) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final db = await _appDb.database;
      final result = await db.rawQuery(_customQuery);

      setState(() {
        _queryResult = result;
        _queryColumns = result.isNotEmpty ? result.first.keys.toList() : [];
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _queryResult = [];
        _queryColumns = [];
        _isLoading = false;
      });
    }
  }

  Future<void> _getTableCount(String tableName) async {
    try {
      final lang = context.read<DownloadLanguageProvider>();
      final db = await _appDb.database;
      final result =
          await db.rawQuery("SELECT COUNT(*) as count FROM $tableName");
      final count = result.first['count'];
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(lang
                  .translate('database_debug.records_count')
                  .replaceAll('{table}', tableName)
                  .replaceAll('{count}', '$count'))),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  '${context.read<DownloadLanguageProvider>().translate('database_debug.query_failed').replaceAll('{error}', e.toString())}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<DownloadLanguageProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(lang.translate('database_debug.title')),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadTables,
            tooltip: lang.translate('database_debug.refresh_tables'),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('${lang.translate('common.error')}: $_error',
                          style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: _loadTables,
                        child: Text(lang.translate('common.retry')),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    // 数据库路径信息
                    if (_dbPath.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: SelectableText(
                          _dbPath,
                          style:
                              const TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ),

                    // 自定义SQL查询区域
                    ExpansionTile(
                      title: Text(lang.translate('database_debug.custom_sql')),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(8.0),
                          child: Column(
                            children: [
                              TextField(
                                decoration: InputDecoration(
                                  hintText: lang
                                      .translate('database_debug.enter_sql'),
                                  border: const OutlineInputBorder(),
                                ),
                                maxLines: 3,
                                onChanged: (value) => _customQuery = value,
                              ),
                              const SizedBox(height: 8),
                              ElevatedButton(
                                onPressed: _executeCustomQuery,
                                child: Text(lang
                                    .translate('database_debug.execute_query')),
                              ),
                              if (_queryResult.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(lang
                                    .translate('database_debug.query_result')
                                    .replaceAll(
                                        '{count}', '${_queryResult.length}')),
                                SizedBox(
                                  height: 200,
                                  child: _buildDataTable(
                                      _queryColumns, _queryResult),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),

                    // 表列表
                    Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: Text(
                        lang
                            .translate('database_debug.db_tables')
                            .replaceAll('{count}', '${_tables.length}'),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),

                    // 表格选择
                    SizedBox(
                      height: 50,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: _tables.length,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        itemBuilder: (context, index) {
                          final table = _tables[index];
                          final isSelected = table == _selectedTable;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: GestureDetector(
                              onLongPress: () => _getTableCount(table),
                              child: ChoiceChip(
                                label: Text(table),
                                selected: isSelected,
                                onSelected: (_) => _loadTableData(table),
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                    const Divider(),

                    // 表数据
                    if (_selectedTable != null) ...[
                      Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '$_selectedTable (${_tableData.length})',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                            TextButton(
                              onPressed: () => _loadTableData(_selectedTable!),
                              child: Text(lang.translate('refresh')),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: _tableData.isEmpty
                            ? Center(
                                child: Text(lang.translate(
                                    'database_debug.no_data_in_table')))
                            : _buildDataTable(_columns, _tableData),
                      ),
                    ] else
                      Expanded(
                        child: Center(
                            child: Text(
                                lang.translate('database_debug.select_table'))),
                      ),
                  ],
                ),
    );
  }

  Widget _buildDataTable(
      List<String> columns, List<Map<String, dynamic>> data) {
    final lang = context.read<DownloadLanguageProvider>();
    if (columns.isEmpty || data.isEmpty) {
      return Center(child: Text(lang.translate('common.no_data')));
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SingleChildScrollView(
        child: DataTable(
          columnSpacing: 20,
          columns: columns
              .map((col) => DataColumn(
                    label: Text(
                      col,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ))
              .toList(),
          rows: data
              .map((row) => DataRow(
                    cells: columns.map((col) {
                      final value = row[col];
                      String displayValue;
                      if (value == null) {
                        displayValue = 'NULL';
                      } else if (value is String && value.length > 50) {
                        displayValue = '${value.substring(0, 47)}...';
                      } else {
                        displayValue = value.toString();
                      }
                      return DataCell(
                        Text(displayValue),
                        onTap: () {
                          // 点击单元格显示完整内容
                          showDialog(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: Text(col),
                              content: SingleChildScrollView(
                                child:
                                    SelectableText(value?.toString() ?? 'NULL'),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: Text(lang.translate('common.close')),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    }).toList(),
                  ))
              .toList(),
        ),
      ),
    );
  }
}
