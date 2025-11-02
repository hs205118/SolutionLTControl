//有些配置绑定对应用户的继承自UserAwareProvider
import 'user_aware_provider.dart';

class UserConfigProvider extends UserAwareProvider {
  ///是否允许启用巡检
  static const String _enableInspectionKey = 'enable_inspection';

  bool _enableInspection = true;

  bool get enableInspection => _enableInspection;

  Future<void> initialize() async {
    await initializeUser();
    _enableInspection =
        await getValue(_enableInspectionKey) ?? _enableInspection;
  }

  @override
  Future<void> onUserChanged() async {
    // 用户切换时重新加载配置
    final value = await getValue(_enableInspectionKey);
    _enableInspection = value ?? true;
  }

  Future<void> setEnableInspection(bool enableInspection) async {
    _enableInspection = enableInspection;
    await saveValue(_enableInspectionKey, _enableInspection);
    notifyListeners();
  }

  Future<bool> getEnableInspection() async {
    return _enableInspection;
  }

  bool getShowInspectionFeatures(bool bLogin) {
    if (!bLogin) {
      return false;
    }
    return _enableInspection;
  }
}
