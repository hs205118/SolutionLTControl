import 'dart:io';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path/path.dart' as p;

import 'config/language_provider.dart';
import 'core/utils/log.dart';

class ErrorApp extends StatefulWidget {
  final String error;

  const ErrorApp({required this.error, Key? key}) : super(key: key);

  @override
  _ErrorAppState createState() => _ErrorAppState();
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
        })
        .toList();

    // 按修改时间倒序排列（最近的在前）
    logFiles.sort(
      (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = GetIt.I<LanguageProvider>(); // 多语言提供者

    return MaterialApp(
      title: lang.translate('error_title') ?? 'Error',
      home: Scaffold(
        appBar: AppBar(title: Text(lang.translate('error_title') ?? 'Error')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Text(
                '${lang.translate('init_failed') ?? 'Init Failed'}:\n${widget.error}',
                style: const TextStyle(color: Colors.red, fontSize: 16),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Expanded(
                child: logFiles.isEmpty
                    ? Center(
                        child: Text(
                          lang.translate('log_dir_empty') ?? "日志目录为空",
                        ),
                      )
                    : ListView.builder(
                        itemCount: logFiles.length,
                        itemBuilder: (context, index) {
                          final file = logFiles[index] as File;
                          final fileName = p.basename(file.path);
                          return Card(
                            child: ListTile(
                              title: Text(fileName),
                              subtitle: Text(
                                '${lang.translate('modified_time') ?? '修改时间'}: ${file.statSync().modified.toLocal()}',
                              ),
                              trailing: PopupMenuButton<String>(
                                onSelected: (value) async {
                                  if (value == 'open') {
                                    await OpenFilex.open(file.path);
                                  } else if (value == 'share') {
                                    await Share.shareXFiles(
                                      [XFile(file.path)],
                                      text:
                                          lang.translate('share_log_file') ??
                                          '错误日志文件',
                                    );
                                  }
                                },
                                itemBuilder: (context) => [
                                  PopupMenuItem(
                                    value: 'open',
                                    child: Text(lang.translate('open') ?? '打开'),
                                  ),
                                  PopupMenuItem(
                                    value: 'share',
                                    child: Text(
                                      lang.translate('share') ?? '分享',
                                    ),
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
