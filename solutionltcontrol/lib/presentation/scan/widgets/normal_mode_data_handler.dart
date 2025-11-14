import 'package:solutionltcontrol/presentation/scan/widgets/device_data_handler.dart';

/// 新增：正常模式下的数据处理器
class NormalModeDataHandler extends DeviceDataHandler {
  NormalModeDataHandler(super.device, super.processor);

  @override
  bool hasDataToSave() {
    return device.getLastPacket() != null;
  }

  @override
  Future<bool> saveData() async {
    final lastPacket = device.getLastPacket();
    if (lastPacket == null || lastPacket.deviceGroupId.isEmpty) {
      return Future.value(false);
    }
    return await processor.submitCollectionData(lastPacket.deviceGroupId);
  }

  @override
  Future<void> deleteUnsavedData() async {
    final lastPacket = device.getLastPacket();
    if (lastPacket != null && lastPacket.deviceGroupId.isNotEmpty) {
      return processor.deleteTestData(lastPacket.deviceGroupId);
    }
    return Future.value();
  }

  @override
  bool getExistData() {
    return device.getLastConnectionData() != null;
  }
}
