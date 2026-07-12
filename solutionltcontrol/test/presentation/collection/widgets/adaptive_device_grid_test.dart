import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

    test('minimum card width reduces the requested columns', () {
      expect(
        resolveDesktopGridColumns(
          itemCount: 6,
          availableWidth: 799,
          selectedColumns: 3,
        ),
        1,
      );
      expect(
        resolveDesktopGridColumns(
          itemCount: 6,
          availableWidth: 800,
          selectedColumns: 4,
        ),
        2,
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
        496,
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

  testWidgets('selection is persisted and a card can open fullscreen',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdaptiveDeviceGrid<int>(
            items: const [1, 2, 3],
            storageKey: 'test_collection',
            keyOf: (item) => item.toString(),
            cardBuilder: (context, item, index) => Text('Device $item'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('2 col'));
    await tester.pumpAndSettle();
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getInt('desktop_grid_columns_test_collection'), 2);

    await tester.tap(find.byIcon(Icons.open_in_full).first);
    await tester.pumpAndSettle();
    expect(find.text('Device details'), findsOneWidget);
    expect(find.text('Device 1'), findsOneWidget);
  });
}
