import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import 'package:solutionltcontrol/core/utils/share_utils.dart';
import 'package:path/path.dart' as p;

import 'config/app_config.dart';
import 'config/download_language_provider.dart';
import 'core/utils/log.dart';
import 'services/security/token_storage.dart';

class ErrorApp extends StatefulWidget {
  final String error;

  const ErrorApp({required this.error, super.key});

  @override
  State<ErrorApp> createState() => _ErrorAppState();
}

class _ErrorAppState extends State<ErrorApp> {
  static const int _initialLogFileCount = 10;
  static const int _loadMoreLogFileCount = 20;
  static const int _maxPreviewBytes = 1024 * 1024;

  final ScrollController _scrollController = ScrollController();
  List<FileSystemEntity> logFiles = [];
  int _visibleLogFileCount = _initialLogFileCount;
  bool _isSelectionMode = false;
  bool _isDeleting = false;
  final Set<String> _selectedLogPaths = {};

  @override
  void initState() {
    super.initState();
    _loadLogFiles();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  List<FileSystemEntity> get _visibleLogFiles {
    final count = _visibleLogFileCount.clamp(0, logFiles.length);
    return logFiles.take(count).toList();
  }

  bool get _hasMoreLogFiles => _visibleLogFileCount < logFiles.length;

  void _onScroll() {
    if (!_scrollController.hasClients || !_hasMoreLogFiles) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 120) {
      _loadMoreLogFiles();
    }
  }

  void _loadMoreLogFiles() {
    setState(() {
      _visibleLogFileCount = (_visibleLogFileCount + _loadMoreLogFileCount)
          .clamp(0, logFiles.length)
          .toInt();
    });
  }

  void _loadLogFiles() {
    const int daysBack = 5;

    final dir = Log.getLogDir();
    if (!dir.existsSync()) {
      logFiles = [];
      _visibleLogFileCount = _initialLogFileCount;
      _selectedLogPaths.clear();
      _isSelectionMode = false;
      return;
    }
    final DateTime cutoff = DateTime.now().subtract(
      const Duration(days: daysBack),
    );

    logFiles = dir
        .listSync()
        .where((f) => f is File && p.extension(f.path).toLowerCase() == '.txt')
        .where((f) {
      // 仅保留修改时间在 cutoff 之后的文件
      final modified = (f as File).statSync().modified;
      return modified.isAfter(cutoff);
    }).toList();

    // 按修改时间倒序排列（最近的在前）
    logFiles.sort(
      (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
    );

    _visibleLogFileCount =
        _initialLogFileCount.clamp(0, logFiles.length).toInt();
    _selectedLogPaths
        .removeWhere((path) => !logFiles.any((file) => file.path == path));
    if (_selectedLogPaths.isEmpty) {
      _isSelectionMode = false;
    }
  }

  Future<bool> _confirmAction(
    BuildContext context,
    DownloadLanguageProvider lang, {
    required String title,
    required String content,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(lang.translate('common.cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(lang.translate('common.confirm')),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _deleteSelectedLogs(
      BuildContext context, DownloadLanguageProvider lang) async {
    if (_selectedLogPaths.isEmpty || _isDeleting) return;

    final confirmed = await _confirmAction(
      context,
      lang,
      title: lang.translate('run_log.delete_selected_title'),
      content: lang
          .translate('run_log.delete_selected_message')
          .replaceAll('{count}', _selectedLogPaths.length.toString()),
    );
    if (!confirmed || !context.mounted) return;

    setState(() => _isDeleting = true);
    final deletedCount =
        await Log.deleteLogFiles(paths: _selectedLogPaths.toList());
    if (!context.mounted) return;
    setState(() {
      _isDeleting = false;
      _loadLogFiles();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          lang
              .translate('run_log.deleted_count')
              .replaceAll('{count}', deletedCount.toString()),
        ),
      ),
    );
  }

  Future<void> _clearAllLogs(
      BuildContext context, DownloadLanguageProvider lang) async {
    if (logFiles.isEmpty || _isDeleting) return;

    final confirmed = await _confirmAction(
      context,
      lang,
      title: lang.translate('run_log.clear_all_title'),
      content: lang.translate('run_log.clear_all_message'),
    );
    if (!confirmed || !context.mounted) return;

    setState(() => _isDeleting = true);
    final deletedCount = await Log.deleteLogFiles();
    if (!context.mounted) return;
    setState(() {
      _isDeleting = false;
      _loadLogFiles();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          lang
              .translate('run_log.deleted_count')
              .replaceAll('{count}', deletedCount.toString()),
        ),
      ),
    );
  }

  void _toggleSelectionMode() {
    setState(() {
      _isSelectionMode = !_isSelectionMode;
      if (!_isSelectionMode) {
        _selectedLogPaths.clear();
      }
    });
  }

  void _toggleLogSelection(File file, bool? selected) {
    setState(() {
      if (selected == true) {
        _selectedLogPaths.add(file.path);
      } else {
        _selectedLogPaths.remove(file.path);
      }
    });
  }

  Widget _buildActionBar(BuildContext context, DownloadLanguageProvider lang) {
    final selectedCount = _selectedLogPaths.length;
    final canDeleteSelected = _isSelectionMode && selectedCount > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.end,
          children: [
            OutlinedButton.icon(
              onPressed: logFiles.isEmpty || _isDeleting
                  ? null
                  : canDeleteSelected
                      ? () => _deleteSelectedLogs(context, lang)
                      : _toggleSelectionMode,
              icon: Icon(
                canDeleteSelected ? Icons.delete_outline : Icons.checklist,
              ),
              label: Text(
                canDeleteSelected
                    ? lang.translate('run_log.delete_selected')
                    : lang.translate('run_log.batch_delete'),
              ),
            ),
            ElevatedButton.icon(
              onPressed: logFiles.isEmpty || _isDeleting
                  ? null
                  : () => _clearAllLogs(context, lang),
              icon: const Icon(Icons.delete_sweep_outlined),
              label: Text(lang.translate('run_log.clear_all')),
            ),
          ],
        ),
        if (_isSelectionMode) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  lang
                      .translate('run_log.selected_count')
                      .replaceAll('{count}', selectedCount.toString()),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              TextButton(
                onPressed: _isDeleting ? null : _toggleSelectionMode,
                child: Text(lang.translate('common.cancel')),
              ),
            ],
          ),
        ],
        if (_isDeleting) ...[
          const SizedBox(height: 8),
          const LinearProgressIndicator(),
        ],
      ],
    );
  }

  Widget _buildLogList(BuildContext context, DownloadLanguageProvider lang) {
    if (logFiles.isEmpty) {
      return Center(child: Text(lang.translate('log_dir_empty')));
    }

    final visibleLogFiles = _visibleLogFiles;
    final itemCount = visibleLogFiles.length + (_hasMoreLogFiles ? 1 : 0);

    return ListView.builder(
      controller: _scrollController,
      itemCount: itemCount,
      itemBuilder: (context, index) {
        if (index >= visibleLogFiles.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final file = visibleLogFiles[index] as File;
        final fileName = p.basename(file.path);
        final isSelected = _selectedLogPaths.contains(file.path);

        return Card(
          child: ListTile(
            leading: _isSelectionMode
                ? Checkbox(
                    value: isSelected,
                    onChanged: _isDeleting
                        ? null
                        : (value) => _toggleLogSelection(file, value),
                  )
                : null,
            title: Text(fileName),
            subtitle: Text(
              '${lang.translate('modified_time')}: ${file.statSync().modified.toLocal()}',
            ),
            onTap: _isSelectionMode
                ? () => _toggleLogSelection(file, !isSelected)
                : () => _showFileContent(context, file, lang),
            trailing: _isSelectionMode
                ? null
                : PopupMenuButton<String>(
                    onSelected: (value) async {
                      if (value == 'view') {
                        _showFileContent(context, file, lang);
                      } else if (value == 'open') {
                        await OpenFilex.open(file.path);
                      } else if (value == 'share') {
                        await ShareUtils.shareXFiles(
                            context,
                            [
                              XFile(file.path),
                            ],
                            text: lang.translate('share_log_file'));
                      } else if (value == 'upload') {
                        await _showUploadDialog(context, file, lang);
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'view',
                        child: Text(lang.translate('common.view')),
                      ),
                      PopupMenuItem(
                        value: 'open',
                        child: Text(lang.translate('common.open')),
                      ),
                      PopupMenuItem(
                        value: 'share',
                        child: Text(lang.translate('common.share')),
                      ),
                      PopupMenuItem(
                        value: 'upload',
                        child:
                            Text(lang.translate('upload_log.upload_to_server')),
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }

  void _showFileContent(
      BuildContext context, File file, DownloadLanguageProvider lang) {
    showDialog(
      context: context,
      builder: (context) {
        return FutureBuilder<String>(
          future: () async {
            try {
              return await _readLogPreview(file, lang);
            } catch (e) {
              return "Error reading file: $e";
            }
          }(),
          builder: (context, snapshot) {
            String content;
            if (snapshot.connectionState == ConnectionState.waiting) {
              content = lang.translate('common.loading');
            } else if (snapshot.hasError) {
              content = '${lang.translate('common.error')}: ${snapshot.error}';
            } else {
              content = snapshot.data ?? '';
            }

            return AlertDialog(
              title: Text(p.basename(file.path)),
              content: SizedBox(
                width: double.maxFinite,
                height: MediaQuery.of(context).size.height * 0.6,
                child: snapshot.connectionState == ConnectionState.waiting
                    ? const Center(child: CircularProgressIndicator())
                    : SingleChildScrollView(
                        child: SelectableText(
                          content,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                          ),
                        ),
                      ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(lang.translate('common.close')),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<String> _readLogPreview(
    File file,
    DownloadLanguageProvider lang,
  ) async {
    final length = await file.length();
    final start = length > _maxPreviewBytes ? length - _maxPreviewBytes : 0;
    final handle = await file.open();
    try {
      if (start > 0) await handle.setPosition(start);
      final bytes = await handle.read(_maxPreviewBytes);
      final content = const Utf8Decoder(allowMalformed: true).convert(bytes);
      if (start == 0) return content;
      return '${lang.translate('run_log.preview_truncated')}\n\n$content';
    } finally {
      await handle.close();
    }
  }

  // 修改时间：2026-03-30  修改原因：添加上传日志文件到服务器功能，包含确认对话框和用户备注输入
  Future<void> _showUploadDialog(
      BuildContext context, File file, DownloadLanguageProvider lang) async {
    final remarkController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(lang.translate('upload_log.title')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(lang.translate('upload_log.confirm_message')),
                const SizedBox(height: 16),
                TextField(
                  controller: remarkController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: lang.translate('upload_log.remark_label'),
                    hintText: lang.translate('upload_log.remark_hint'),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(lang.translate('common.cancel')),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(lang.translate('common.confirm')),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) return;

    _uploadLogFile(context, file, remarkController.text.trim(), lang);
  }

  // 修改时间：2026-03-31  修改原因：修复上传后页面卡住问题：改用 try-finally 确保弹窗一定关闭，使用 rootNavigator:true 保证弹窗被正确关闭
  Future<void> _uploadLogFile(BuildContext context, File file, String remark,
      DownloadLanguageProvider lang) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (context) => AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 16),
            Expanded(child: Text(lang.translate('upload_log.uploading'))),
          ],
        ),
      ),
    );

    String? successMsg;
    String? errorMsg;

    try {
      final url =
          Uri.parse('${AppConfig.instance.urlServer}/api/errorLog/upload');
      final request = http.MultipartRequest('POST', url);
      final token = await TokenStorage.read();
      if (token == null || token.isEmpty) {
        throw Exception('Authentication required');
      }
      request.headers['Authorization'] = 'Bearer $token';
      request.files.add(await http.MultipartFile.fromPath('file', file.path));
      if (remark.isNotEmpty) {
        request.fields['remark'] = remark;
      }
      request.fields['fileName'] = p.basename(file.path);

      final streamedResponse = await request.send().timeout(
            const Duration(seconds: 30),
          );
      final response = await http.Response.fromStream(streamedResponse).timeout(
        const Duration(seconds: 30),
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(utf8.decode(response.bodyBytes));
        if (json['Success'] == true) {
          successMsg = lang.translate('upload_log.success');
        } else {
          errorMsg =
              '${lang.translate('upload_log.failed')}: ${json['Message'] ?? ''}';
        }
      } else {
        errorMsg =
            '${lang.translate('upload_log.failed')}: HTTP ${response.statusCode}';
      }
    } catch (e) {
      errorMsg = '${lang.translate('upload_log.failed')}: $e';
    } finally {
      // 无论成功还是失败，确保关闭上传中弹窗
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
    }

    if (!context.mounted) return;
    if (successMsg != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(successMsg), backgroundColor: Colors.green),
      );
    } else if (errorMsg != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMsg), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = GetIt.I<DownloadLanguageProvider>(); // 多语言提供者

    // 修改时间：2026-03-30  修改原因：添加返回上一个页面功能，在AppBar添加返回按钮
    return MaterialApp(
      title: lang.translate('running_log'),
      home: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              // 使用SystemNavigator或直接退出，因为ErrorApp是顶层MaterialApp
              Navigator.of(context).maybePop();
            },
          ),
          title: Text(lang.translate('running_log')),
        ),
        body: Builder(
          builder: (context) => Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _buildActionBar(context, lang),
                const SizedBox(height: 12),
                Expanded(child: _buildLogList(context, lang)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
