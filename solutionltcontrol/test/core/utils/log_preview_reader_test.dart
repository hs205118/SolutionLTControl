import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:solutionltcontrol/core/utils/log_preview_reader.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('log_preview_test_');
  });

  tearDown(() async {
    await tempDir.delete(recursive: true);
  });

  test('小日志完整读取且不标记截断', () async {
    final file = File('${tempDir.path}/small.txt');
    await file.writeAsString('line-1\nline-2');

    final preview = await LogPreviewReader.read(file, maxBytes: 1024);

    expect(preview.content, 'line-1\nline-2');
    expect(preview.truncated, isFalse);
  });

  test('大日志只读取最新尾部，原文件保持完整', () async {
    final file = File('${tempDir.path}/large.txt');
    await file.writeAsString('0123456789LATEST');

    final preview = await LogPreviewReader.read(file, maxBytes: 6);

    expect(preview.content, 'LATEST');
    expect(preview.truncated, isTrue);
    expect(await file.readAsString(), '0123456789LATEST');
  });

  test('拒绝非正数预览大小', () async {
    final file = File('${tempDir.path}/invalid.txt');
    await file.writeAsString('content');

    expect(
      () => LogPreviewReader.read(file, maxBytes: 0),
      throwsArgumentError,
    );
  });
}
