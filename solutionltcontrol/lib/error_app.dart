import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import 'package:solutionltcontrol/core/utils/share_utils.dart';
import 'package:path/path.dart' as p;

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

  @override
  Widget build(BuildContext context) {
    final lang = GetIt.I<DownloadLanguageProvider>(); // 多语言提供者

    return MaterialApp(
      title: lang.translate('common.error'),
      home: Scaffold(
        appBar: AppBar(title: Text(lang.translate('common.error'))),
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
                              trailing: PopupMenuButton<String>(
                                onSelected: (value) async {
                                  if (value == 'view') {
                                    _showFileContent(context, file, lang);
                                  } else if (value == 'open') {
                                    await OpenFilex.open(file.path);
                                  } else if (value == 'share') {
                                    await ShareUtils.shareXFiles(context, [
                                      XFile(file.path),
                                    ], text: lang.translate('share_log_file'));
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
