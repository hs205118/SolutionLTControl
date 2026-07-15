import '../../data/datasources/communication/i_comm_manager.dart';

enum DataPipelineRoute {
  monitorBoardLocal,
  disconnected,
  receiveDisabled,
  process,
}

DataPipelineRoute dataPipelineRouteFor(ICommManager manager) {
  if (manager.usage == CommManagerUsage.monitorBoardLocal) {
    return DataPipelineRoute.monitorBoardLocal;
  }
  if (manager.status != CommStatus.connected) {
    return DataPipelineRoute.disconnected;
  }
  if (manager.recvStatus != CommDataRecvStatus.recving) {
    return DataPipelineRoute.receiveDisabled;
  }
  return DataPipelineRoute.process;
}

class DropReasonDeduplicator {
  final Map<String, String> _lastReasonByConnection = {};

  bool shouldReport(String connectionId, String reason) {
    if (_lastReasonByConnection[connectionId] == reason) return false;
    _lastReasonByConnection[connectionId] = reason;
    return true;
  }

  void clear(String connectionId) {
    _lastReasonByConnection.remove(connectionId);
  }

  void clearAll() {
    _lastReasonByConnection.clear();
  }
}
