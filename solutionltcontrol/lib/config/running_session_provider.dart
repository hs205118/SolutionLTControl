import 'package:flutter/foundation.dart';

class RunningSessionProvider extends ChangeNotifier {
  bool _active = false;

  bool get isInspectionActive => _active;

  void start() {
    if (_active) return;
    _active = true;
    notifyListeners();
  }

  void end() {
    if (!_active) return;
    _active = false;
    notifyListeners();
  }
}
