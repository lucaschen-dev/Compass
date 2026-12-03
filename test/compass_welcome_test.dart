import 'package:compass_flutter/src/app_ui.dart';
import 'package:compass_flutter/src/compass_backdrop.dart';
import 'package:compass_flutter/src/compass_welcome.dart';
import 'package:compass_flutter/src/preview_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'welcome has one school action at compact size in $brightness',
      (tester) async {
        tester.view.physicalSize = const Size(320, 200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var selected = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: localCompassTheme(brightness),
            home: CompassWelcome(onFindSchool: () => selected = true),
          ),
        );
        expect(
          tester.getSize(find.byType(CompassBackdrop)),
          const Size(320, 200),
        );
        expect(find.text('Register'), findsNothing);
        expect(find.text('Sign in'), findsNothing);
        await tester.tap(find.widgetWithText(FilledButton, 'Find Your School'));
        expect(selected, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('admin login is centered below school search', (tester) async {
    var openedAdminLogin = false;
    await tester.pumpWidget(
      MaterialApp(
        home: CompassWelcome(
          onFindSchool: () {},
          onAdminLogin: () => openedAdminLogin = true,
        ),
      ),
    );
    final school = tester.getCenter(find.text('Find Your School'));
    final admin = find.widgetWithText(TextButton, 'Admin Login');
    final adminCenter = tester.getCenter(admin);
    expect(adminCenter.dx, closeTo(school.dx, 0.5));
    expect(adminCenter.dy, greaterThan(school.dy));
    await tester.tap(admin);
    expect(openedAdminLogin, isTrue);
  });

  testWidgets('internal mode requires a continuous ten-second window', (
    tester,
  ) async {
    var activations = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: CompassWelcome(
          onFindSchool: () {},
          onActivateDemo: () => activations++,
        ),
      ),
    );
    final mark = tester.getCenter(find.byType(CompassWordmark));
    final interrupted = await tester.startGesture(mark);
    await tester.pump(const Duration(seconds: 9));
    await interrupted.up();
    await tester.pump(const Duration(seconds: 2));
    expect(activations, 0);

    final held = await tester.startGesture(mark);
    await tester.pump(const Duration(milliseconds: 9999));
    expect(activations, 0);
    await tester.pump(const Duration(milliseconds: 1));
    expect(activations, 1);
    await held.up();
  });
}
