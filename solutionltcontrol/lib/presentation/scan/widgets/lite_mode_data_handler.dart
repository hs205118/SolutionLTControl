import 'package:solutionltcontrol/presentation/scan/widgets/device_data_handler.dart';

/// 新增：精简模式下的数据处理器
class LiteModeDataHandler extends DeviceDataHandler {
  LiteModeDataHandler(super.device, super.processor);

  @override
  bool hasDataToSave() {
    return device.getLastConnectionData() != null;
  }

  @override
  Future<bool> saveData() async {
    final recordId = device.activeRawDataCollectionRecordId ??
        device.getLastConnectionData()?.rawDataCollectionRecordId ??
        device.connectionId;
    return await processor.submitRawDataCollectionData(recordId);
  }

  @override
  Future<void> deleteUnsavedData() async {
    var vLastPacket = device.getLastConnectionData();
    if (vLastPacket != null) {
      await processor.deleteRawCollectionData(
        vLastPacket.rawDataCollectionRecordId ?? vLastPacket.connectionId,
      );
    }

    // 假设 processor 中有或将要添加 deleteRawTestData 方法
    //return processor.deleteRawTestData(device.connectionId);
    return Future.value();
  }

  @override
  bool getExistData() {
    return device.getLastConnectionData() != null;
  }
}
