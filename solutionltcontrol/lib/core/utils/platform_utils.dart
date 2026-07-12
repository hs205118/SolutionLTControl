import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// Whether collection pages should use the desktop grid layout.
bool get isDesktopGridPlatform {
  if (kIsWeb) return false;
  return Platform.isWindows || Platform.isMacOS || Platform.isLinux;
}
