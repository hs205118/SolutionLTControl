import 'package:flutter_test/flutter_test.dart';
import 'package:solutionltcontrol/presentation/monitor_board/local_collection_session_policy.dart';

void main() {
  test('运行、暂停或存在报告时都视为活动会话', () {
    expect(
      hasActiveLocalCollectionSession(
        activeReportId: 'report-1',
        localReceiving: false,
        measurementStatus: 'idle',
        managerReceiving: false,
      ),
      isTrue,
    );
    expect(
      hasActiveLocalCollectionSession(
        activeReportId: null,
        localReceiving: false,
        measurementStatus: 'paused',
        managerReceiving: false,
      ),
      isTrue,
    );
    expect(
      hasActiveLocalCollectionSession(
        activeReportId: null,
        localReceiving: false,
        measurementStatus: 'idle',
        managerReceiving: false,
      ),
      isFalse,
    );
  });

  test('只有完整的运行中会话才自动恢复通信接收状态', () {
    expect(
      shouldRestoreLocalCollectionReceiving(
        activeReportId: 'report-1',
        localReceiving: true,
        measurementStatus: 'running',
      ),
      isTrue,
    );
    expect(
      shouldRestoreLocalCollectionReceiving(
        activeReportId: 'report-1',
        localReceiving: false,
        measurementStatus: 'paused',
      ),
      isFalse,
    );
    expect(
      shouldRestoreLocalCollectionReceiving(
        activeReportId: null,
        localReceiving: true,
        measurementStatus: 'running',
      ),
      isFalse,
    );
  });

  test('配置和通信管理器状态必须同时有效才接收本地数据包', () {
    expect(
      canAcceptLocalCollectionPacket(
        localReceiving: true,
        activeReportId: 'report-1',
        connectionMatches: true,
        managerConnected: true,
        managerReceiving: true,
      ),
      isTrue,
    );
    expect(
      canAcceptLocalCollectionPacket(
        localReceiving: true,
        activeReportId: 'report-1',
        connectionMatches: true,
        managerConnected: true,
        managerReceiving: false,
      ),
      isFalse,
    );
    expect(
      canAcceptLocalCollectionPacket(
        localReceiving: false,
        activeReportId: 'report-1',
        connectionMatches: true,
        managerConnected: true,
        managerReceiving: true,
      ),
      isFalse,
    );
  });

  test('刷新配置时保留活动会话对象，只合并可刷新的字段', () {
    final active = _Config(
      id: 'A',
      localReceiving: true,
      packetCount: 42,
      syncEnabled: false,
    );
    final idle = _Config(
      id: 'B',
      localReceiving: false,
      packetCount: 1,
      syncEnabled: false,
    );
    final loadedActive = _Config(
      id: 'A',
      localReceiving: false,
      packetCount: 10,
      syncEnabled: true,
    );
    final loadedIdle = _Config(
      id: 'B',
      localReceiving: false,
      packetCount: 2,
      syncEnabled: true,
    );

    final merged = mergeActiveLocalCollectionItems(
      currentItems: [active, idle],
      loadedItems: [loadedActive, loadedIdle],
      keyOf: (item) => item.id,
      isActive: (item) => item.localReceiving,
      copyRefreshableFields: (current, loaded) {
        current.syncEnabled = loaded.syncEnabled;
      },
    );

    expect(identical(merged[0], active), isTrue);
    expect(merged[0].packetCount, 42);
    expect(merged[0].localReceiving, isTrue);
    expect(merged[0].syncEnabled, isTrue);
    expect(identical(merged[1], loadedIdle), isTrue);
    expect(merged[1].packetCount, 2);
  });
}

class _Config {
  final String id;
  final int packetCount;
  bool localReceiving;
  bool syncEnabled;

  _Config({
    required this.id,
    required this.localReceiving,
    required this.packetCount,
    required this.syncEnabled,
  });
}
