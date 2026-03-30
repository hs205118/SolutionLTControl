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

class ErrorApp extends StatefulWidget {
  final String error;

  const ErrorApp({required this.error, super.key});

  @override
  State<ErrorApp> createState() => _ErrorAppState();
}

class _ErrorAppState extends State<ErrorApp> {
  late List<FileSystemEntity> logFiles;

  @override
  void initState() {
    super.initState();
    _loadLogFiles();
  }

  void _loadLogFiles() {
    const int daysBack = 5;

    final dir = Log.getLogDir();
    if (!dir.existsSync()) {
      logFiles = [];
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
  }

  void _showFileContent(
      BuildContext context, File file, DownloadLanguageProvider lang) {
    showDialog(
      context: context,
      builder: (context) {
        return FutureBuilder<String>(
          future: () async {
            try {
              // 使用允许畸形字符的 UTF-8 解码，防止因编码问题崩溃
              final bytes = await file.readAsBytes();
              /*
              // 移除可能存在的 BOM 头 (0xEF, 0xBB, 0xBF)
              int start = 0;
              if (bytes.length >= 3 &&
                  bytes[0] == 0xEF &&
                  bytes[1] == 0xBB &&
                  bytes[2] == 0xBF) {
                start = 3;
              }
              // Skip BOM manually if needed, but utf8.decode usually handles it or we ignore it
              */
              return const Utf8Decoder(allowMalformed: true).convert(bytes);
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
      title: lang.translate('common.error'),
      home: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              // 使用SystemNavigator或直接退出，因为ErrorApp是顶层MaterialApp
              Navigator.of(context).maybePop();
            },
          ),
          title: Text(lang.translate('common.error')),
        ),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Text(
                '${lang.translate('init_failed')}:\n${widget.error}',
                style: const TextStyle(color: Colors.red, fontSize: 16),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Expanded(
                child: logFiles.isEmpty
                    ? Center(child: Text(lang.translate('log_dir_empty')))
                    : ListView.builder(
                        itemCount: logFiles.length,
                        itemBuilder: (context, index) {
                          final file = logFiles[index] as File;
                          final fileName = p.basename(file.path);
                          return Card(
                            child: ListTile(
                              title: Text(fileName),
                              subtitle: Text(
                                '${lang.translate('modified_time')}: ${file.statSync().modified.toLocal()}',
                              ),
                              // 修改时间：2026-03-30  修改原因：在下拉菜单中添加"上传到服务器"选项
                              trailing: PopupMenuButton<String>(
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
                                    await _showUploadDialog(
                                        context, file, lang);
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
                                    child: Text(lang.translate(
                                        'upload_log.upload_to_server')),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
