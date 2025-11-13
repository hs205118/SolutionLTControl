import 'package:flutter/foundation.dart';

class RunningSectionProvider extends ChangeNotifier {
  ///正在巡检则不允许退出登录 不允许关闭巡检
  bool _isInspection = false;

  ///正在采集数据
  bool _isColectting = false;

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

  bool getIsColectting() {
    return _isColectting;
  }

  void setIsColectting(bool bColectting) {
    _isColectting = bColectting;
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
}
