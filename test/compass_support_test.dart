import 'package:compass_flutter/src/compass_support.dart';
import 'package:compass_flutter/src/preview_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final (width, brightness) in [
    (390.0, Brightness.light),
    (1440.0, Brightness.dark),
  ]) {
    testWidgets('support keeps a failed draft and can resend at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final submissions = <(String, String)>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: localCompassTheme(brightness),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showCompassSupport(
                  context,
                  onSend: (subject, body) async {
                    submissions.add((subject, body));
                    if (submissions.length == 1) throw StateError('Offline');
                  },
                ),
                child: const Text('Support'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Support'));
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      final send = find.descendant(of: sheet, matching: find.text('Send'));
      final subject = find.widgetWithText(TextFormField, 'Subject');
      final message = find.widgetWithText(TextFormField, 'Message');
      expect(sheet, findsOneWidget);
      expect(tester.getCenter(send).dx, greaterThan(width / 2));
      expect(
        tester.getCenter(send).dy,
        lessThan(tester.getTopLeft(subject).dy),
      );
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(submissions, isEmpty);
      expect(find.text('Enter a subject.'), findsOneWidget);
      await tester.enterText(subject, ' Login help ');
      await tester.enterText(message, ' My example message. ');
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(
        find.text('Could not send your message. Try again.'),
        findsOneWidget,
      );
      expect(find.text(' My example message. '), findsOneWidget);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(submissions, const [
        ('Login help', 'My example message.'),
        ('Login help', 'My example message.'),
      ]);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Support message sent.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
