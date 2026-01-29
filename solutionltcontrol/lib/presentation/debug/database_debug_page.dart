import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:solutionltcontrol/config/download_language_provider.dart';
import 'package:solutionltcontrol/services/database/app_database.dart';
import 'package:sqflite/sqflite.dart';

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
      final db = await _appDb.database;
      final result =
          await db.rawQuery("SELECT COUNT(*) as count FROM $tableName");
      final count = result.first['count'];
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$tableName: $count 条记录')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('查询失败: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = GetIt.I<DownloadLanguageProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('数据库调试'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadTables,
            tooltip: '刷新表列表',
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
                      Text('错误: $_error',
                          style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: _loadTables,
                        child: const Text('重试'),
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
                          '数据库路径: $_dbPath',
                          style:
                              const TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ),

                    // 自定义SQL查询区域
                    ExpansionTile(
                      title: const Text('自定义SQL查询'),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(8.0),
                          child: Column(
                            children: [
                              TextField(
                                decoration: const InputDecoration(
                                  hintText: '输入SQL查询语句...',
                                  border: OutlineInputBorder(),
                                ),
                                maxLines: 3,
                                onChanged: (value) => _customQuery = value,
                              ),
                              const SizedBox(height: 8),
                              ElevatedButton(
                                onPressed: _executeCustomQuery,
                                child: const Text('执行查询'),
                              ),
                              if (_queryResult.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text('查询结果: ${_queryResult.length} 条'),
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
                        '数据库表 (${_tables.length}个)',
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
                            Text(
                              '$_selectedTable (${_tableData.length}条，最多显示100条)',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const Spacer(),
                            TextButton(
                              onPressed: () => _loadTableData(_selectedTable!),
                              child: const Text('刷新'),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: _tableData.isEmpty
                            ? const Center(child: Text('表中没有数据'))
                            : _buildDataTable(_columns, _tableData),
                      ),
                    ] else
                      const Expanded(
                        child: Center(child: Text('选择一个表查看数据')),
                      ),
                  ],
                ),
    );
  }

  Widget _buildDataTable(
      List<String> columns, List<Map<String, dynamic>> data) {
    if (columns.isEmpty || data.isEmpty) {
      return const Center(child: Text('无数据'));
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
                                  child: const Text('关闭'),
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
