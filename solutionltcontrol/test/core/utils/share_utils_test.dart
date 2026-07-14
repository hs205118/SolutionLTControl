import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';
import 'package:solutionltcontrol/core/utils/share_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('dev.fluttercommunity.plus/share');

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets('file sharing does not wait for a target app result',
      (tester) async {
    MethodCall? capturedCall;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      capturedCall = call;
      return null;
    });

    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (builderContext) {
            context = builderContext;
            return const SizedBox();
          },
        ),
      ),
    );

    await ShareUtils.shareXFiles(
      context,
      [XFile('/tmp/report.docx')],
      subject: 'report',
      text: 'one report',
    );

    expect(capturedCall?.method, 'shareFiles');
    expect(
        capturedCall?.arguments, containsPair('paths', ['/tmp/report.docx']));
    expect(
      capturedCall?.arguments,
      containsPair(
        'mimeTypes',
        [
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
        ],
      ),
    );
  });
}
