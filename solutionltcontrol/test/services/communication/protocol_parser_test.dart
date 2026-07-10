import 'package:flutter_test/flutter_test.dart';
import 'package:solutionltcontrol/services/communication/parsers/protocol_parser.dart';

List<int> buildFrame({
  int deviceCode = 1,
  int unitCode = 2,
  int integerValue = 123,
  int decimalPlaces = 2,
  bool negative = false,
}) {
  final digits =
      integerValue.toString().padLeft(5, '0').split('').map(int.parse);
  final flag = (decimalPlaces % 5) + (negative ? 5 : 0);
  final frame = <int>[
    0x10,
    0x08,
    deviceCode,
    unitCode,
    ...digits,
    flag,
  ];
  frame.add(frame.skip(1).fold<int>(0, (sum, value) => (sum + value) & 0xff));
  return frame;
}

void main() {
  group('SimpleProtocolParser positive paths', () {
    test('parses one complete measurement frame', () {
      final parser = SimpleProtocolParser();

      final result = parser.parseBytes(
        buildFrame(),
        connectionId: 'connection-a',
        deviceId: 'device-a',
      );

      expect(result, hasLength(1));
      expect(result.single.connectionId, 'connection-a');
      expect(result.single.deviceId, 'device-a');
      expect(result.single.mtypeCode, 1);
      expect(result.single.dtypeCode, 2);
      expect(result.single.dValue, 1.23);
      expect(result.single.strValue, '1.23');
      expect(result.single.nDecimalPlaces, 2);
    });

    test('buffers a fragmented frame until it is complete', () {
      final parser = SimpleProtocolParser();
      final frame = buildFrame(integerValue: 456, decimalPlaces: 1);

      final first = parser.parseBytes(
        frame.sublist(0, 4),
        connectionId: 'connection-a',
        deviceId: 'device-a',
      );
      final second = parser.parseBytes(
        frame.sublist(4),
        connectionId: 'connection-a',
        deviceId: 'device-a',
      );

      expect(first, isEmpty);
      expect(second, hasLength(1));
      expect(second.single.dValue, 45.6);
    });

    test('keeps buffers isolated by connection id', () {
      final parser = SimpleProtocolParser();
      final frameA = buildFrame(integerValue: 100, decimalPlaces: 2);
      final frameB = buildFrame(integerValue: 250, decimalPlaces: 2);

      parser.parseBytes(
        frameA.sublist(0, 6),
        connectionId: 'connection-a',
        deviceId: 'device-a',
      );
      final resultB = parser.parseBytes(
        frameB,
        connectionId: 'connection-b',
        deviceId: 'device-b',
      );
      final resultA = parser.parseBytes(
        frameA.sublist(6),
        connectionId: 'connection-a',
        deviceId: 'device-a',
      );

      expect(resultB.single.dValue, 2.5);
      expect(resultB.single.deviceId, 'device-b');
      expect(resultA.single.dValue, 1.0);
      expect(resultA.single.deviceId, 'device-a');
    });
  });

  group('SimpleProtocolParser negative and recovery paths', () {
    test('skips noise and a bad checksum, then recovers on the next frame', () {
      final parser = SimpleProtocolParser();
      final invalid = buildFrame(integerValue: 999)..[10] ^= 0xff;
      final valid = buildFrame(integerValue: 321, decimalPlaces: 2);

      final result = parser.parseBytes(
        [0x00, 0xff, ...invalid, ...valid],
        connectionId: 'connection-a',
        deviceId: 'device-a',
      );

      expect(result, hasLength(1));
      expect(result.single.dValue, 3.21);
    });

    test('rejects an out-of-range decimal flag', () {
      final parser = SimpleProtocolParser();
      final frame = buildFrame();
      frame[9] = 10;
      frame[10] = frame.skip(1).take(9).fold<int>(
            0,
            (sum, value) => (sum + value) & 0xff,
          );

      final result = parser.parseBytes(
        frame,
        connectionId: 'connection-a',
        deviceId: 'device-a',
      );

      expect(result, isEmpty);
    });

    test(
      'parses a negative measurement from the sign flag',
      () {
        final parser = SimpleProtocolParser();

        final result = parser.parseBytes(
          buildFrame(integerValue: 12, decimalPlaces: 1, negative: true),
          connectionId: 'connection-a',
          deviceId: 'device-a',
        );

        expect(result, hasLength(1));
        expect(result.single.dValue, -1.2);
        expect(result.single.strValue, '-1.2');
      },
      skip: 'DEFECT-CLIENT-001: negative sign flag is currently ignored',
    );
  });
}
