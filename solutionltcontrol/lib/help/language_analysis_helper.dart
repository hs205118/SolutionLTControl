import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

class LanguageAnalysisHelper {
  static const String _enPath = 'assets/languages/en_US.json';
  static const String _zhPath = 'assets/languages/zh_CN.json';
  static const String _outputPath = 'language_analysis_report.txt';

  Future<void> analyze() async {
    debugPrint('Starting language analysis...');

    final enFile = File(_enPath);
    final zhFile = File(_zhPath);

    if (!enFile.existsSync()) {
      debugPrint('Error: $_enPath not found.');
      return;
    }
    if (!zhFile.existsSync()) {
      debugPrint('Error: $_zhPath not found.');
      return;
    }

    try {
      final enContent = await enFile.readAsString();
      final zhContent = await zhFile.readAsString();

      final Map<String, dynamic> enMap = jsonDecode(enContent);
      final Map<String, dynamic> zhMap = jsonDecode(zhContent);

      final buffer = StringBuffer();
      buffer.writeln('Language Analysis Report');
      buffer.writeln('Generated at: ${DateTime.now()}');
      buffer.writeln('--------------------------------------------------');

      // 1. Key and Value Identical (Potentially untranslated)
      _anaLyzeSameKeySameValue(enMap, zhMap, buffer);

      // 2. Key Identical but Value Different (Translated)
      _analyzeSameKeyDiffValue(enMap, zhMap, buffer);

      // 3. Value Identical but Key Different (Cross-reference check)
      _analyzeSameValueDiffKey(enMap, zhMap, buffer);

      // Save to file
      final file = File(_outputPath);
      await file.writeAsString(buffer.toString());
      debugPrint('Analysis saved to $_outputPath');
    } catch (e) {
      debugPrint('Error during analysis: $e');
    }
  }

  void _anaLyzeSameKeySameValue(Map<String, dynamic> enMap,
      Map<String, dynamic> zhMap, StringBuffer buffer) {
    buffer.writeln(
        '\n[1. Key and Value Identical (Potential Untranslated items)]');
    int count = 0;

    final sortedKeys = enMap.keys.toList()..sort();

    for (var key in sortedKeys) {
      if (zhMap.containsKey(key)) {
        final enValue = enMap[key].toString();
        final zhValue = zhMap[key].toString();

        if (enValue == zhValue) {
          buffer.writeln('Key: "$key"');
          buffer.writeln('  Value: "$enValue"');
          count++;
        }
      }
    }
    buffer.writeln('Total: $count items');
    buffer.writeln('--------------------------------------------------');
  }

  void _analyzeSameKeyDiffValue(Map<String, dynamic> enMap,
      Map<String, dynamic> zhMap, StringBuffer buffer) {
    buffer
        .writeln('\n[2. Key Identical but Value Different (Translated items)]');
    int count = 0;

    final sortedKeys = enMap.keys.toList()..sort();

    for (var key in sortedKeys) {
      if (zhMap.containsKey(key)) {
        final enValue = enMap[key].toString();
        final zhValue = zhMap[key].toString();

        if (enValue != zhValue) {
          buffer.writeln('Key: "$key"');
          buffer.writeln('  EN: "$enValue"');
          buffer.writeln('  ZH: "$zhValue"');
          buffer.writeln('');
          count++;
        }
      }
    }
    buffer.writeln('Total: $count items');
    buffer.writeln('--------------------------------------------------');
  }

  void _analyzeSameValueDiffKey(Map<String, dynamic> enMap,
      Map<String, dynamic> zhMap, StringBuffer buffer) {
    buffer.writeln('\n[3. Value Identical but Key Different]');
    int count = 0;

    // Build reverse lookup for optimization?
    // Since N is small (<2000), nested loop is fine ~4M comparisons max.
    // But let's verify exact string match.

    final enKeys = enMap.keys.toList()..sort();
    final zhKeys = zhMap.keys.toList()..sort();

    for (var enKey in enKeys) {
      final enValue = enMap[enKey].toString();

      // Skip very short values or empty values to reduce noise?
      // User didn't ask to filter, but empty strings match everywhere.
      if (enValue.trim().isEmpty) continue;

      for (var zhKey in zhKeys) {
        // "Key Different"
        if (enKey == zhKey) continue;

        final zhValue = zhMap[zhKey].toString();

        if (enValue == zhValue) {
          buffer.writeln('Match Found:');
          buffer.writeln('  Value: "$enValue"');
          buffer.writeln('  EN Key: "$enKey"');
          buffer.writeln('  ZH Key: "$zhKey"');
          buffer.writeln('');
          count++;
        }
      }
    }
    buffer.writeln('Total: $count items');
    buffer.writeln('--------------------------------------------------');
  }
}

void main() {
  final analyzer = LanguageAnalysisHelper();
  analyzer.analyze();
}
