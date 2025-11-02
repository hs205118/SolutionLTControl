//有些配置绑定对应用户的继承自UserAwareProvider
import 'user_aware_provider.dart';

class UserConfigProvider extends UserAwareProvider {
  ///是否允许启用巡检
  static const String _enableInspectionKey = 'enable_inspection';

  ///允许同时连接的设备数量
  static const String _deviceQuantityKey = 'device_quantity';

  bool _enableInspection = true;
  //默认一个
  int _deviceQuantity = 1;

  //bool get enableInspection => _enableInspection;
  //int get deviceQuantity => _deviceQuantity;

  Future<void> initialize() async {
    await initializeUser();
    await initializeValue();
  }

  @override
  Future<void> onUserChanged() async {
    await initializeValue();
  }

  Future<void> initializeValue() async {
    //此处只是登录后的值，没登录直接返回的是false
    _enableInspection = await getValue<bool>(_enableInspectionKey) ?? true;
    //没登录直接返回的是1
    _deviceQuantity = await getValue<int>(_deviceQuantityKey) ?? 1;
  }

  Future<void> setEnableInspection(bool enableInspection) async {
    _enableInspection = enableInspection;
    await saveValue<bool>(_enableInspectionKey, _enableInspection);
    notifyListeners();
  }

  Future<void> setDeviceQuantity(int quantity) async {
    _deviceQuantity = quantity;
    await saveValue<int>(_deviceQuantityKey, _deviceQuantity);
    notifyListeners();
  }

  Future<bool> getEnableInspection() async {
    if (!isLogin()) {
      //只要没登录就不允许巡检
      return false;
    }
    return _enableInspection;
  }

  int getDeviceQuantity() {
    if (!isLogin()) {
      //只要没登录就默认1个
      return 1;
    }
    if (_deviceQuantity < 0) {
      return 9999;
    }
    return _deviceQuantity;
  }

  bool getShowInspectionFeatures(bool bLogin) {
    if (!bLogin) {
      return false;
    }
    return _enableInspection;
  }
}
