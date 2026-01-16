import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

class UnusedKeysFinder {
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
    debugPrint('Starting unused keys analysis...');

    final zhFile = File(_zhPath);
    if (!zhFile.existsSync()) {
      debugPrint('Error: $_zhPath not found.');
      return;
    }

    // 1. Get all keys
    final zhContent = await zhFile.readAsString();
    final Map<String, dynamic> zhMap = jsonDecode(zhContent);
    // Filter out ignored keys
    final List<String> allKeys =
        zhMap.keys.where((k) => !_ignoredKeys.contains(k)).toList();

    debugPrint('Total translation keys found: ${allKeys.length}');

    // 2. Read all dart files
    final libDir = Directory(_libPath);
    if (!libDir.existsSync()) {
      debugPrint('Error: $_libPath not found.');
      return;
    }

    final List<File> dartFiles = libDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();

    debugPrint('Scanning ${dartFiles.length} Dart files...');

    // 3. Scan files for keys
    final Set<String> foundKeys = {};

    // Optimization: Read all files into memory once if possilble,
    // but for larger projects, processing file by file is safer.
    // However, we need to find keys.
    // Let's optimize by checking remaining keys against files.

    List<String> remainingKeys = List.from(allKeys);

    for (final file in dartFiles) {
      if (remainingKeys.isEmpty) break;

      try {
        final content = await file.readAsString();

        // Remove keys found in this file from remaining list
        remainingKeys.removeWhere((key) {
          // Check for 'key' or "key" to avoid partial matches on common words
          // We handle single and double quotes.
          if (content.contains("'$key'") || content.contains('"$key"')) {
            foundKeys.add(key);
            return true;
          }
          return false;
        });
      } catch (e) {
        debugPrint('Error reading file ${file.path}: $e');
      }
    }

    // 4. Report
    debugPrint('\n--------------------------------------------------');
    debugPrint('Unused Keys Analysis Report');
    debugPrint('--------------------------------------------------');

    if (remainingKeys.isEmpty) {
      debugPrint('All keys are used.');
    } else {
      debugPrint('Found ${remainingKeys.length} potentially unused keys:');
      for (final key in remainingKeys) {
        debugPrint(key);
      }
    }
    debugPrint('--------------------------------------------------');
  }
}

void main() {
  final finder = UnusedKeysFinder();
  finder.find();
}
