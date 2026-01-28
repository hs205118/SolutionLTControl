import 'dart:io';

/// 平台检测工具类
class PlatformUtils {
  PlatformUtils._();

  /// 检测是否为鸿蒙（HarmonyOS/OpenHarmony）平台
  /// 鸿蒙系统的 operatingSystem 返回 "ohos"
  static bool get isOHOS {
    try {
      return Platform.operatingSystem.toLowerCase() == 'ohos';
    } catch (e) {
      return false;
    }
  }

  /// 检测是否为移动平台（Android、iOS、鸿蒙）
  static bool get isMobile {
    return Platform.isAndroid || Platform.isIOS || isOHOS;
  }

  /// 检测是否为桌面平台（Windows、Linux、macOS）
  static bool get isDesktop {
    return Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  }

  /// 检测是否支持蓝牙功能
  /// 鸿蒙模拟器不支持蓝牙
  static bool get supportsBluetooth {
    // Windows 暂不支持
    if (Platform.isWindows) return false;
    // Android、iOS、macOS 支持
    if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) return true;
    // 鸿蒙真机支持，模拟器不支持（需要运行时检测）
    if (isOHOS) return true;
    return false;
  }

  /// 获取当前平台名称
  static String get platformName {
    if (isOHOS) return 'HarmonyOS';
    return Platform.operatingSystem;
  }
}
