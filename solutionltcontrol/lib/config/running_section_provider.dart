import 'package:flutter/foundation.dart';

class RunningSectionProvider extends ChangeNotifier {
  ///正在巡检则不允许退出登录 不允许关闭巡检
  bool _isInspection = false;

  /// 新增：是否有设备处于连接状态（包括远程断开但仍显示在列表中的）
  bool _hasConnectedDevices = false;

  ///如果正在巡检有监听某个巡检点设置这个值
  String _inspectionTestPointUId = '';

  //当前连接的设备id
  String? _inspectionConnectionId = '';

  //根据packet去更新TestPoint里面的MTCode记录一次减少重复更新
  String _inspectionSaveMTCodeTestPointUId = '';

  bool getIsInspection() {
    return _isInspection;
  }

  void setIsInspection(bool bInspection) {
    _isInspection = bInspection;
  }

  String getInspectionTestPointUId() {
    return _inspectionTestPointUId;
  }

  void setInspectionConnectionId(String? inspectionConnectionId) {
    _inspectionConnectionId = inspectionConnectionId;
  }

  String? getInspectionConnectionId() {
    return _inspectionConnectionId;
  }

  void setInspectionTestPointUId(
      String inspectionTestPointUId, String? connectionId) {
    _inspectionSaveMTCodeTestPointUId = '';
    _inspectionTestPointUId = inspectionTestPointUId;
    _inspectionConnectionId = connectionId;
  }

  String getInspectionSaveMTCodeTestPointUId() {
    return _inspectionSaveMTCodeTestPointUId;
  }

  void setInspectionSaveMTCodeTestPointUId(
      String inspectionSaveMTCodeTestPointUId) {
    _inspectionSaveMTCodeTestPointUId = inspectionSaveMTCodeTestPointUId;
  }

  /// 新增：获取是否有设备连接的状态
  bool get hasConnectedDevices => _hasConnectedDevices;

  /// 新增：设置是否有设备连接的状态，并在变化时通知监听者
  void setHasConnectedDevices(bool hasDevices) {
    if (_hasConnectedDevices != hasDevices) {
      _hasConnectedDevices = hasDevices;
      notifyListeners();
    }
  }
}
