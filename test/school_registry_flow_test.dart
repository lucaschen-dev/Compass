import 'package:compass_flutter/main.dart';
import 'package:compass_flutter/src/app_ui.dart'
    show CompassWordmark, SchoolMark;
import 'package:compass_flutter/src/data/school_registry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Size, TextField;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );

  testWidgets(
    'school discovery shows approved schools and hides archived schools',
    (tester) async {
      await tester.pumpWidget(
        CompassApp(
          preferences: SharedPreferencesAsync(),
          saved: const {},
          schoolRegistry: const _TestRegistry([
            RegisteredSchool(
              id: 'alderline',
              name: 'Alderline',
              emailDomain: 'alderline.example',
            ),
            RegisteredSchool(
              id: 'harbor',
              name: 'Harbor High School',
              emailDomain: 'harbor.edu',
            ),
          ]),
        ),
      );
      expect(find.text('Register'), findsNothing);
      expect(find.text('Sign in'), findsNothing);
      await tester.tap(find.text('Find Your School'));
      await tester.pumpAndSettle();
      expect(find.text('Review applications'), findsNothing);
      expect(find.text('Harbor High School'), findsOneWidget);
      expect(find.text('Alderline'), findsNothing);
      expect(find.text('Cedarbrook'), findsNothing);
      expect(find.text('Register'), findsOneWidget);
      expect(
        find.text('Contact your school admin to register your school.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Harbor High School'));
      await tester.pumpAndSettle();
      final welcome = find.text('Welcome Back');
      expect(welcome, findsOneWidget);
      expect(find.byType(SchoolMark), findsNothing);
      expect(find.text('×'), findsOneWidget);
      final markRect = tester.getRect(find.byType(CompassWordmark));
      final nameCenter = tester.getCenter(find.text('Harbor High School'));
      expect(nameCenter.dx, greaterThan(markRect.right));
      expect(nameCenter.dy, inInclusiveRange(markRect.top, markRect.bottom));
      expect(tester.getCenter(welcome).dx, closeTo(400, 0.5));
      expect(find.text('@harbor.edu'), findsOneWidget);
    },
  );

  testWidgets('the empty approved catalog never falls back to demo schools', (
    tester,
  ) async {
    await tester.pumpWidget(
      CompassApp(
        preferences: SharedPreferencesAsync(),
        saved: const {
          'compass.preview.selectedSchool': 'alderline',
          'compass.preview.alderline.session': 'alex@alderline.example',
        },
        schoolRegistry: const _TestRegistry([]),
      ),
    );
    await tester.tap(find.text('Find Your School'));
    await tester.pumpAndSettle();
    expect(
      find.text('Student sign-in opens after your school is approved.'),
      findsOneWidget,
    );
    expect(find.text('Alderline'), findsNothing);
    expect(find.text('Cedarbrook'), findsNothing);
  });

  for (final theme in ['light', 'dark']) {
    for (final width in [390.0, 1120.0]) {
      testWidgets(
        'school registration footer is centered at $width in $theme',
        (tester) async {
          tester.view.physicalSize = Size(width, 760);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            CompassApp(
              preferences: SharedPreferencesAsync(),
              saved: {'compass.preview.theme': theme},
              schoolRegistry: const _TestRegistry([]),
            ),
          );
          await tester.tap(find.text('Find Your School'));
          await tester.pumpAndSettle();

          final centerX = tester.getCenter(find.byType(TextField)).dx;
          final hint = find.text(
            'Contact your school admin to register your school.',
          );
          final register = find.text('Register');
          expect(tester.getCenter(hint).dx, closeTo(centerX, 0.5));
          expect(tester.getCenter(register).dx, closeTo(centerX, 0.5));
          expect(
            tester.getTopLeft(register).dy,
            greaterThan(tester.getBottomLeft(hint).dy),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

class _TestRegistry implements SchoolRegistry {
  const _TestRegistry(this.schools);

  final List<RegisteredSchool> schools;

  @override
  Future<List<RegisteredSchool>> listApprovedSchools() async => schools;

  @override
  Future<RegisteredSchool?> getApprovedSchool(String id) async =>
      schools.where((school) => school.id == id).firstOrNull;
}
