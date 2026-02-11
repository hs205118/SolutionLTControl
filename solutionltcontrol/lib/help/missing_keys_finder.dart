import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

class MissingKeysFinder {
  static const String _zhPath = 'assets/languages/zh_CN.json';
  static const String _libPath = 'lib';

  // Metadata keys to ignore
  static const Set<String> _ignoredKeys = {
    'VerifyTag',
    'Name',
    'Code',
    'Version',
  };

  Future<void> find() async {
    debugPrint('Starting missing keys analysis...');

    // 1. Get defined keys
    final zhFile = File(_zhPath);
    if (!zhFile.existsSync()) {
      debugPrint('Error: $_zhPath not found.');
      return;
    }

    final zhContent = await zhFile.readAsString();
    final Map<String, dynamic> zhMap = jsonDecode(zhContent);
    final Set<String> definedKeys = zhMap.keys.toSet();

    debugPrint('Total defined keys: ${definedKeys.length}');

    // 2. Read all dart files
    final libDir = Directory(_libPath);
    if (!libDir.existsSync()) {
      print('Error: $_libPath not found.');
      return;
    }

    final List<File> dartFiles = libDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();

    print('Scanning ${dartFiles.length} Dart files...');

    final Set<String> missingKeys = {};

    // Even simpler regex, avoiding grouping issues with quotes inside char class
    final translateRegex = RegExp("translate\\(['\"](.*?)['\"]\\)");

    for (final file in dartFiles) {
      try {
        final content = await file.readAsString();
        final matches = translateRegex.allMatches(content);

        for (final match in matches) {
          final key = match.group(1);
          if (key != null &&
              !definedKeys.contains(key) &&
              !_ignoredKeys.contains(key)) {
            // Filter out variable interpolation which might be false positives
            if (!key.contains(r'$')) {
              missingKeys.add(key);
            }
          }
        }
      } catch (e) {
        print('Error reading file ${file.path}: $e');
      }
    }

    // 4. Report
    print('\n--------------------------------------------------');
    print('Missing (Undefined) Keys Analysis Report');
    print('--------------------------------------------------');

    if (missingKeys.isEmpty) {
      print('All used keys are defined.');
    } else {
      print(
          'Found ${missingKeys.length} missing keys (used in code but not in JSON):');
      final sortedKeys = missingKeys.toList()..sort();
      for (final key in sortedKeys) {
        print(key);
      }
    }
    print('--------------------------------------------------');
  }
}

void main() {
  final finder = MissingKeysFinder();
  finder.find();
}
