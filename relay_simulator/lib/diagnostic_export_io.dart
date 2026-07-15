import 'dart:io';

import 'package:path_provider/path_provider.dart';

Future<String> saveDiagnosticFile(String fileName, String contents) async {
  final downloadsDirectory = await getDownloadsDirectory();
  final documentsDirectory = await getApplicationDocumentsDirectory();
  final directories = <Directory>[
    if (downloadsDirectory != null) downloadsDirectory,
    if (downloadsDirectory?.path != documentsDirectory.path) documentsDirectory,
  ];

  FileSystemException? lastError;
  for (final directory in directories) {
    try {
      await directory.create(recursive: true);
      final path = '${directory.path}${Platform.pathSeparator}$fileName';
      await File(path).writeAsString(contents, flush: true);
      return path;
    } on FileSystemException catch (error) {
      // macOS 沙盒或系统策略可能拒绝 Downloads；此时保存到应用文档目录。
      lastError = error;
    }
  }

  throw lastError ?? FileSystemException('没有可用的诊断日志导出目录');
}
