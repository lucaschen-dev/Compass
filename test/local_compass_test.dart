import 'package:compass_flutter/main.dart' as app;
import 'package:compass_flutter/src/local_accounts.dart';
import 'package:compass_flutter/src/school_demo.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fixtures/app_session.dart';

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );
  testWidgets('old selected-school data cannot bypass the new login gate', (
    tester,
  ) async {
    final p = SharedPreferencesAsync();
    await p.setString('compass.preview.selectedSchool', 'alderline');
    await app.runCompass(demoBuild: true, startInDemo: true);
    await tester.pumpAndSettle();
    expect(find.text('Find Your School'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('campus-bottom-navigation')),
      findsNothing,
    );
    await tapVisible(tester, find.text('Find Your School'));
    expect(
      tester.getTopLeft(find.text('Alderline')).dy,
      lessThan(tester.getTopLeft(find.text('Cedarbrook')).dy),
    );
    await tester.enterText(find.byType(TextField), 'cedar');
    await tester.pump();
    expect(find.text('Alderline'), findsNothing);
    expect(find.text('Cedarbrook'), findsOneWidget);
    await tapVisible(tester, find.text('Cedarbrook'));
    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.text('@cedarbrook.example'), findsOneWidget);
    expect(find.text('Forgot password'), findsOneWidget);
    expect(find.text('First login'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Search schools'), findsOneWidget);
    expect(find.text('Find Your School'), findsNothing);
    expect(find.text('Alderline'), findsNothing);
    await tapVisible(tester, find.text('Cedarbrook'));
    await tapVisible(tester, find.text('First login'));
    await tester.enterText(find.byType(TextField), 'demo');
    await tapVisible(tester, find.text('Set up a local demo account'));
    expect(find.text('Set a demo password'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('campus-bottom-navigation')),
      findsNothing,
    );
  });

  testWidgets('completing login goes directly to the selected campus', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prefs = SharedPreferencesAsync();
    final school = demoSchools.first;
    final accounts = LocalAccounts(prefs, school, null);
    await tester.runAsync(
      () => accounts.create(
        username: 'test-login',
        password: 'Compass-test-2026',
        name: 'Campus Tester',
        grade: 11,
      ),
    );
    await boot(tester);
    await tapVisible(tester, find.text('Find Your School'));
    await tapVisible(tester, find.text('Alderline'));
    await tester.enterText(find.byType(TextField).first, 'test-login');
    await tester.enterText(find.byType(TextField).last, 'Compass-test-2026');
    final login = find.widgetWithText(FilledButton, 'Log in');
    await tester.ensureVisible(login);
    await tester.runAsync(() async {
      await tester.tap(login);
      final deadline = DateTime.now().add(const Duration(seconds: 8));
      while (await prefs.getString('compass.preview.selectedSchool') !=
              school.id &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();
    expect(find.text('Environmental Science'), findsOneWidget);
    expect(find.text('Find Your School'), findsNothing);
    expect(find.text('Search schools'), findsNothing);
    expect(
      Navigator.of(tester.element(find.text('Environmental Science'))).canPop(),
      isFalse,
    );
    expect(await prefs.getString('compass.preview.selectedSchool'), school.id);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('resource reading progress and school sessions survive restart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final p = SharedPreferencesAsync();
    await seedSession(p, demoSchools.last, selected: false);
    await seedSession(p, demoSchools.first);
    await boot(tester);
    final nav = find.byKey(const ValueKey('campus-bottom-navigation'));
    for (final label in ['Academics', 'Community', 'Resources']) {
      expect(
        find.descendant(of: nav, matching: find.text(label)),
        findsOneWidget,
      );
    }
    expect(find.descendant(of: nav, matching: find.text('Chat')), findsNothing);
    expect(find.byTooltip('Open chat'), findsOneWidget);
    expect(find.text('Environmental Science'), findsOneWidget);
    await destination(tester, 'Community');
    expect(find.text('Anyone up for a match?'), findsOneWidget);
    await destination(tester, 'Resources');
    expect(find.text('Faculty & classrooms'), findsNothing);
    expect(find.text('School calendar'), findsNothing);
    expect(find.text('Grade'), findsOneWidget);
    await tapVisible(tester, find.text('Dress code'));
    await tapVisible(tester, find.text('Mark as read').first);
    expect(
      await p.getBool(
        'compass.preview.alderline.culture.read.alderline-science-lab-attire',
      ),
      isTrue,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await switchSchool(tester, 'Cedarbrook');
    expect(await p.getString('compass.preview.selectedSchool'), 'cedarbrook');
    await boot(tester);
    expect(find.byTooltip('Open chat'), findsOneWidget);
    expect(find.text('Switch school'), findsNothing);
    expect(
      await p.getBool('compass.preview.cedarbrook.culture.read.lab-dress'),
      isNull,
    );
    expect(tester.takeException(), isNull);
  });
}
