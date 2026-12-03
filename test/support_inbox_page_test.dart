import 'dart:async';

import 'package:compass_flutter/src/compass_admin_page.dart';
import 'package:compass_flutter/src/data/school_registry.dart';
import 'package:compass_flutter/src/data/support_requests.dart';
import 'package:compass_flutter/src/preview_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _UnusedSchoolRegistration implements SchoolRegistrationRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final (width, brightness) in [
    (390.0, Brightness.light),
    (1440.0, Brightness.dark),
  ]) {
    testWidgets('admin inbox shows earlier and incoming messages at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final inbox = StreamController<List<SupportMessage>>();
      addTearDown(inbox.close);
      final earlier = SupportMessage(
        id: 'previous',
        subject: 'School sign-in help',
        body: 'First line of a previously submitted message.\nSecond line.',
        createdAt: DateTime(2026, 12, 1, 17),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: localCompassTheme(brightness),
          home: CompassAdminPage(
            repository: _UnusedSchoolRegistration(),
            canReviewApplications: true,
            schools: const [],
            watchSupportMessages: () => inbox.stream,
          ),
        ),
      );
      expect(find.text('School applications'), findsOneWidget);
      await tester.tap(find.text('Support inbox'));
      await tester.pump();
      inbox.add([earlier]);
      await tester.pumpAndSettle();
      expect(find.text('School sign-in help'), findsOneWidget);
      inbox.add([
        const SupportMessage(
          id: 'latest',
          subject: 'A new question',
          body: 'Another example message.',
        ),
        earlier,
      ]);
      await tester.pumpAndSettle();
      final latestY = tester.getCenter(find.text('A new question')).dy;
      expect(
        latestY,
        lessThan(tester.getCenter(find.text(earlier.subject)).dy),
      );
      await tester.tap(find.text(earlier.subject));
      await tester.pumpAndSettle();
      expect(find.text('Support message'), findsOneWidget);
      expect(
        tester.widget<SelectableText>(find.byType(SelectableText)).data,
        earlier.body,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('application-only reviewer does not have a support inbox', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CompassAdminPage(
          repository: _UnusedSchoolRegistration(),
          canReviewApplications: true,
          schools: const [],
        ),
      ),
    );
    expect(find.text('School applications'), findsOneWidget);
    expect(find.text('Support inbox'), findsNothing);
  });
}
