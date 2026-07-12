import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solutionltcontrol/presentation/collection/widgets/adaptive_device_grid.dart';

void main() {
  group('desktop device grid columns', () {
    test('automatic mode follows device-count rules', () {
      const expected = <int, int>{
        1: 1,
        2: 2,
        3: 3,
        4: 2,
        5: 3,
        6: 3,
        7: 3,
      };

      for (final entry in expected.entries) {
        expect(
          resolveDesktopGridColumns(
            itemCount: entry.key,
            availableWidth: 1600,
            selectedColumns: 0,
          ),
          entry.value,
          reason: 'item count ${entry.key}',
        );
      }
    });

    test('minimum card width only reduces automatic columns', () {
      expect(
        resolveDesktopGridColumns(
          itemCount: 6,
          availableWidth: 799,
          selectedColumns: 0,
        ),
        1,
      );
      expect(
        resolveDesktopGridColumns(
          itemCount: 6,
          availableWidth: 800,
          selectedColumns: 4,
        ),
        4,
      );
    });

    test('manual selection is independent from item count', () {
      for (final itemCount in [1, 2, 4, 9]) {
        expect(
          resolveDesktopGridColumns(
            itemCount: itemCount,
            availableWidth: 1600,
            selectedColumns: 4,
          ),
          4,
        );
      }
    });

    test('custom rows divide the available viewport height exactly', () {
      expect(
        resolveDesktopGridCardExtent(
          itemCount: 8,
          columns: 2,
          availableHeight: 800,
          selectedRows: 2,
        ),
        386,
      );
      expect(
        resolveDesktopGridCardExtent(
          itemCount: 2,
          columns: 2,
          availableHeight: 800,
          selectedRows: 1,
        ),
        784,
      );
    });

    test('one or two rows use the viewport without growing excessively', () {
      expect(
        resolveDesktopGridCardExtent(
          itemCount: 1,
          columns: 1,
          availableHeight: 900,
        ),
        620,
      );
      expect(
        resolveDesktopGridCardExtent(
          itemCount: 6,
          columns: 3,
          availableHeight: 1080,
        ),
        526,
      );
      expect(
        resolveDesktopGridCardExtent(
          itemCount: 7,
          columns: 3,
          availableHeight: 1080,
        ),
        440,
      );
    });
  });

  testWidgets('main-page selector is removed and fullscreen keeps refreshing',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final devices = ValueNotifier<List<String>>(
      ['one:old', 'two:old', 'three:old'],
    );
    addTearDown(devices.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<List<String>>(
            valueListenable: devices,
            builder: (context, values, _) => AdaptiveDeviceGrid<String>(
              items: values,
              storageKey: 'test_collection',
              keyOf: (item) => item.split(':').first,
              cardBuilder: (context, item, index) => Text('Device $item'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Layout'), findsNothing);
    expect(find.text('Auto'), findsNothing);

    await tester.tap(find.byIcon(Icons.open_in_full).first);
    await tester.pumpAndSettle();
    expect(find.text('Device details'), findsOneWidget);
    expect(find.text('Device one:old'), findsOneWidget);

    devices.value = ['one:new', 'two:new', 'three:new'];
    await tester.pumpAndSettle();
    expect(find.text('Device one:old'), findsNothing);
    expect(find.text('Device one:new'), findsOneWidget);
  });
}
