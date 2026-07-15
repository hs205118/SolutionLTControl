import 'dart:io';

import 'package:path_provider/path_provider.dart';

Future<String> saveDiagnosticFile(String fileName, String contents) async {
  final directory =
      await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
  await directory.create(recursive: true);
  final path = '${directory.path}${Platform.pathSeparator}$fileName';
  await File(path).writeAsString(contents, flush: true);
  return path;
}
