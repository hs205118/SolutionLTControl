import 'package:flutter/foundation.dart';

class RunningSectionProvider extends ChangeNotifier {
  ///正在巡检则不允许退出登录 不允许关闭巡检
  bool _isInspection = false;

  bool getIsInspection() {
    return _isInspection;
  }

  void setIsInspection(bool bInspection) {
    _isInspection = bInspection;
  }
}
