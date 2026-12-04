import 'package:compass_flutter/main.dart' as app;
import 'package:compass_flutter/src/app_ui.dart';
import 'package:compass_flutter/src/school_demo.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fixtures/app_session.dart';

void main() {
  for (final brightness in Brightness.values) {
    for (final width in [390.0, 1440.0]) {
      testWidgets(
        'school mark reaches the chat launcher: ${brightness.name} $width',
        (tester) async {
          final original = SharedPreferencesAsyncPlatform.instance;
          SharedPreferencesAsyncPlatform.instance =
              InMemorySharedPreferencesAsync.empty();
          addTearDown(() => SharedPreferencesAsyncPlatform.instance = original);
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final prefs = SharedPreferencesAsync();
          await seedSession(prefs, demoSchools.first);
          await prefs.setString('compass.preview.theme', brightness.name);
          await tester.pumpWidget(const SizedBox.shrink());
          await app.runCompass(demoBuild: true, startInDemo: true);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 1850));
          final arriving = find.byKey(const ValueKey('arriving-school-mark'));
          final resting = find.byKey(const ValueKey('chat-school-mark'));
          final before = tester.getCenter(arriving);
          await tester.pumpAndSettle();
          final after = tester.getCenter(resting);
          expect((before - after).distance, lessThan(1));
          expect(find.byTooltip('Open chat'), findsOneWidget);
          expect(tester.widget<SchoolMark>(resting).circular, isTrue);
          final circle = find.descendant(
            of: resting,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is DecoratedBox &&
                  widget.decoration is BoxDecoration &&
                  (widget.decoration as BoxDecoration).shape == BoxShape.circle,
            ),
          );
          expect(tester.getRect(circle), tester.getRect(resting));
          expect(
            tester.getRect(circle),
            tester.getRect(find.byType(FloatingActionButton)),
          );
          expect(arriving, findsNothing);
          expect(find.byType(AppBar), findsNothing);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
    testWidgets(
      'wide selected navigation covers both icon and label: ${brightness.name}',
      (tester) async {
        final original = SharedPreferencesAsyncPlatform.instance;
        SharedPreferencesAsyncPlatform.instance =
            InMemorySharedPreferencesAsync.empty();
        addTearDown(() => SharedPreferencesAsyncPlatform.instance = original);
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final prefs = SharedPreferencesAsync();
        await seedSession(prefs, demoSchools.first);
        await prefs.setString('compass.preview.theme', brightness.name);
        await boot(tester);
        Finder labelInNavigation(String label) => find.descendant(
          of: find.byKey(const ValueKey('desktop-navigation')),
          matching: find.text(label),
        );
        Finder row(String label) => find
            .ancestor(
              of: labelInNavigation(label),
              matching: find.byType(Material),
            )
            .first;
        final selection = row('Academics');
        final bounds = tester.getRect(selection);
        final icon = find.descendant(
          of: selection,
          matching: find.byType(Icon),
        );
        final label = tester.getRect(labelInNavigation('Academics'));
        expect(
          tester.widget<Material>(selection).color,
          isNot(tester.widget<Material>(row('Resources')).color),
        );
        expect(bounds.left, lessThan(tester.getRect(icon).left));
        expect(bounds.right, greaterThan(label.right + 8));
        expect(bounds.height, greaterThanOrEqualTo(40));
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
