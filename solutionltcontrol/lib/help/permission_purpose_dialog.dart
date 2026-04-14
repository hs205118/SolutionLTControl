import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/download_language_provider.dart';

/// Describes a single permission purpose to be shown in the dialog.
class PermissionPurpose {
  final IconData icon;
  final String titleKey;
  final String descriptionKey;

  const PermissionPurpose({
    required this.icon,
    required this.titleKey,
    required this.descriptionKey,
  });
}

/// Shows a dialog explaining why certain permissions are needed.
///
/// Returns `true` if the user taps "I Understand, Continue",
/// or `false` if the dialog is dismissed or canceled.
Future<bool> showPermissionPurposeDialog(
  BuildContext context,
  List<PermissionPurpose> purposes,
) async {
  final lang = context.read<DownloadLanguageProvider>();

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.info_outline, color: Colors.blue),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              lang.translate('permission.purpose.title'),
              style: const TextStyle(fontSize: 18),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: purposes.map((purpose) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 16.0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(purpose.icon, size: 28, color: Colors.blue),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          lang.translate(purpose.titleKey),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          lang.translate(purpose.descriptionKey),
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey[700],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(lang.translate('common.cancel')),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(lang.translate('permission.purpose.continue')),
        ),
      ],
    ),
  );

  return result ?? false;
}
