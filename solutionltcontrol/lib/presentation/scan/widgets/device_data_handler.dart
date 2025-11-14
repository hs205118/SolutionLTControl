import 'package:solutionltcontrol/data/datasources/communication/i_comm_manager.dart';
import 'package:solutionltcontrol/services/data/data_processor.dart';

/// 新增：用于封装与数据模式相关的操作的抽象接口
abstract class DeviceDataHandler {
  final ICommManager device;
  final SimpleDataProcessor processor;

  DeviceDataHandler(this.device, this.processor);

  /// 检查是否有可保存的数据
  bool hasDataToSave();

  /// 执行保存操作
  Future<bool> saveData();

  /// 如果未保存，执行删除临时数据的操作
  Future<void> deleteUnsavedData();

  bool getExistData();
}
