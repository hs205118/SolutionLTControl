import 'package:flutter_test/flutter_test.dart';
import 'package:solutionltcontrol/services/report/measurement_live_sync_service.dart';

void main() {
  test('measurement sync checksum ignores JSON object key order', () {
    // 修改时间：2026-07-15  修改原因：锁定 Flutter 与 Python 服务端
    // sha256-json-c14n-v1 的跨语言校验值，防止 Flask 重排 JSON 键后再次
    // 导致远程采集拒绝写入本地实时 SQLite。
    final serverInsertionOrder = <Map<String, dynamic>>[
      {
        'stream_id': 9,
        'seq': 1,
        'payload_json': {
          'Value': 1.25,
          'Time': '2026-07-15 01:02:03',
        },
        'crc32': 123,
      },
    ];
    final flaskResponseOrder = <Map<String, dynamic>>[
      {
        'crc32': 123,
        'payload_json': {
          'Time': '2026-07-15 01:02:03',
          'Value': 1.25,
        },
        'seq': 1,
        'stream_id': 9,
      },
    ];

    const expected =
        '632366fdf95596fd30c3b5f6b7985b83badc9400ac313b52ce4004d7d61c3c85';
    expect(measurementRecordsChecksum(serverInsertionOrder), expected);
    expect(measurementRecordsChecksum(flaskResponseOrder), expected);
  });
}
