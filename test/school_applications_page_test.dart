import 'dart:convert';

import 'package:compass_flutter/src/data/school_registry.dart';
import 'package:compass_flutter/src/preview_theme.dart';
import 'package:compass_flutter/src/school_applications_page.dart';
import 'package:compass_flutter/src/school_sign_in_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _SchoolRegistration implements SchoolRegistrationRepository {
  bool canReview = true;
  bool? allowsGoogle;
  var status = SchoolApplicationStatus.pending;
  List<String>? approvedAdminEmails;
  var listCalls = 0;

  SchoolApplication get application => SchoolApplication(
    id: 'applicant-uid',
    draft: SchoolApplicationDraft(
      schoolName: 'Harbor Academy',
      applicantName: 'Casey Morgan',
      contactName: 'Jordan Counsel',
      contactEmail: 'office@harbor.edu',
      emailDomain: 'harbor.edu',
      webcalConfirmed: true,
      logoBytes: base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGOQTV0MAAHIASYg/ATKAAAAAElFTkSuQmCC',
      ),
      catalogueName: 'Harbor Courses.pdf',
    ),
    applicantEmail: 'casey@harbor.edu',
    status: status,
    catalogueBytesCount: 1200,
  );

  @override
  Future<SchoolApplication?> loadMyApplication() async => application;

  @override
  Future<void> submitApplication(SchoolApplicationDraft draft) async {}

  @override
  Future<bool> canReviewApplications() async => canReview;

  @override
  Future<List<SchoolApplication>> listApplications() async {
    listCalls++;
    return [application];
  }

  @override
  Future<SchoolApplicationAttachments> loadAttachments(
    SchoolApplication application,
  ) async => const SchoolApplicationAttachments();

  @override
  Future<void> approveApplication(
    SchoolApplication application, {
    required List<String> adminEmails,
    bool allowGoogleSignIn = false,
  }) async {
    approvedAdminEmails = adminEmails;
    status = SchoolApplicationStatus.approved;
  }

  @override
  Future<void> rejectApplication(SchoolApplication application) async {
    status = SchoolApplicationStatus.rejected;
  }

  @override
  Future<SchoolAdminSettings?> loadSchoolAdminSettings(String schoolId) async =>
      allowsGoogle == null
      ? null
      : SchoolAdminSettings(
          allowGoogleSignIn: allowsGoogle!,
          adminEmails: const ['office@harbor.edu'],
        );

  @override
  Future<void> updateSchoolSignIn(
    String schoolId, {
    required bool allowGoogleSignIn,
  }) async {
    allowsGoogle = allowGoogleSignIn;
  }
}

Future<void> _tap(WidgetTester tester, String label) async {
  final text = find.text(label);
  await tester.ensureVisible(text);
  await tester.pumpAndSettle();
  await tester.tap(text);
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

void main() {
  for (final brightness in Brightness.values) {
    for (final width in [390.0, 1120.0]) {
      testWidgets(
        'platform reviewer approves a school with distinct school emails (${brightness.name}, ${width.toInt()}px)',
        (tester) async {
          tester.view.physicalSize = Size(width, 700);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final repository = _SchoolRegistration();
          await tester.pumpWidget(
            MaterialApp(
              theme: localCompassTheme(brightness),
              home: SchoolApplicationsPage(repository: repository),
            ),
          );
          await tester.pumpAndSettle();
          await _tap(tester, 'Harbor Academy');
          expect(find.text('Harbor Courses.pdf'), findsOneWidget);
          final field = _field('Second email (optional)');
          await tester.ensureVisible(field);
          await tester.enterText(field, 'OFFICE@HARBOR.EDU');
          await _tap(tester, 'Approve school');
          expect(repository.approvedAdminEmails, isNull);
          expect(find.textContaining('must have a different email'), findsOne);
          await tester.ensureVisible(field);
          await tester.enterText(field, 'teacher@harbor.edu');
          await _tap(tester, 'Approve school');
          expect(repository.approvedAdminEmails, [
            'office@harbor.edu',
            'teacher@harbor.edu',
          ]);
          expect(find.text('No pending applications.'), findsOneWidget);
          await _tap(tester, 'Approved');
          expect(find.text('Harbor Academy'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('platform reviewer can decline after confirmation', (
    tester,
  ) async {
    final repository = _SchoolRegistration();
    await tester.pumpWidget(
      MaterialApp(home: SchoolApplicationsPage(repository: repository)),
    );
    await tester.pumpAndSettle();
    await _tap(tester, 'Harbor Academy');
    await _tap(tester, 'Decline application');
    expect(repository.status, SchoolApplicationStatus.pending);
    await _tap(tester, 'Decline');
    expect(repository.status, SchoolApplicationStatus.rejected);
    expect(find.text('No pending applications.'), findsOneWidget);
    await _tap(tester, 'Declined');
    expect(find.text('Harbor Academy'), findsOneWidget);
  });

  testWidgets('regular members cannot read application details', (
    tester,
  ) async {
    final repository = _SchoolRegistration()..canReview = false;
    await tester.pumpWidget(
      MaterialApp(home: SchoolApplicationsPage(repository: repository)),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Applications are available to Compass administrators.'),
      findsOne,
    );
    expect(find.text('Harbor Academy'), findsNothing);
    expect(repository.listCalls, 0);
  });

  for (final brightness in Brightness.values) {
    for (final width in [390.0, 1120.0]) {
      testWidgets(
        'school sign-in setting only appears for school administrators (${brightness.name}, ${width.toInt()}px)',
        (tester) async {
          tester.view.physicalSize = Size(width, 700);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final ordinaryMember = _SchoolRegistration();
          final schoolAdmin = _SchoolRegistration()..allowsGoogle = false;

          Widget settings(_SchoolRegistration repository, Key key) =>
              MaterialApp(
                theme: localCompassTheme(brightness),
                home: Scaffold(
                  body: SchoolSignInSettings(
                    key: key,
                    repository: repository,
                    schoolId: 'harbor',
                  ),
                ),
              );
          await tester.pumpWidget(
            settings(ordinaryMember, const ValueKey('member')),
          );
          await tester.pumpAndSettle();
          expect(find.text('Allow school Google sign-in'), findsNothing);

          await tester.pumpWidget(
            settings(schoolAdmin, const ValueKey('admin')),
          );
          await tester.pumpAndSettle();
          await _tap(tester, 'Allow school Google sign-in');
          expect(schoolAdmin.allowsGoogle, isTrue);
          expect(
            tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
            isTrue,
          );
        },
      );
    }
  }
}
