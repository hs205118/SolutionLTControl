import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solutionltcontrol/presentation/common/widgets/text_editing_controller_host.dart';

void main() {
  testWidgets('keeps dialog controller alive through the exit animation',
      (tester) async {
    String? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              result = await showDialog<String>(
                context: context,
                builder: (context) => TextEditingControllerHost(
                  initialText: 'initial',
                  builder: (context, controller) => AlertDialog(
                    content: TextField(controller: controller),
                    actions: [
                      TextButton(
                        onPressed: () =>
                            Navigator.pop(context, controller.text),
                        child: const Text('confirm'),
                      ),
                    ],
                  ),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'updated');
    await tester.tap(find.text('confirm'));

    // The dialog Future completes before its reverse animation finishes.
    await tester.pump();
    expect(result, 'updated');
    expect(tester.takeException(), isNull);

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('nested hosts return both values before dialog disposal',
      (tester) async {
    ({String name, String hardwareId})? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              result = await showDialog<({String name, String hardwareId})>(
                context: context,
                builder: (context) => TextEditingControllerHost(
                  builder: (context, nameController) =>
                      TextEditingControllerHost(
                    builder: (context, hardwareController) => AlertDialog(
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextField(controller: nameController),
                          TextField(controller: hardwareController),
                        ],
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(
                            context,
                            (
                              name: nameController.text,
                              hardwareId: hardwareController.text,
                            ),
                          ),
                          child: const Text('confirm both'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
            child: const Text('open nested'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open nested'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'device');
    await tester.enterText(find.byType(TextField).at(1), 'hardware');
    await tester.tap(find.text('confirm both'));
    await tester.pump();

    expect(result, (name: 'device', hardwareId: 'hardware'));
    expect(tester.takeException(), isNull);

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
