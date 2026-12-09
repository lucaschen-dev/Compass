import 'dart:convert';

import 'package:compass_flutter/src/data/school_registry.dart';
import 'package:compass_flutter/src/existing_account_sign_in.dart';
import 'package:compass_flutter/src/firebase/firebase_accounts.dart';
import 'package:compass_flutter/src/local_accounts.dart';
import 'package:compass_flutter/src/preview_theme.dart';
import 'package:compass_flutter/src/school_registration_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

final _logo = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGOQTV0MAAHIASYg/ATKAAAAAElFTkSuQmCC',
);

Future<void> _enter(WidgetTester tester, String label, String text) async {
  final field = _field(label);
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, text);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.pumpAndSettle();
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test('Apple platforms use Compass credentials for native sign-in', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
      debugDefaultTargetPlatformOverride = platform;
      expect(allowsGoogleSignIn, kIsWeb);
    }
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(allowsGoogleSignIn, isTrue);
  });

  testWidgets('password account creation waits for email verification', (
    tester,
  ) async {
    var verified = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: TextButton(
                onPressed: () => openExistingAccountSignIn(
                  context,
                  onPassword: (_, _) async {},
                  onCreate: (email, _) async =>
                      throw EmailVerificationRequired(email, sent: true),
                  onVerify: () async {
                    verified = true;
                  },
                ),
                child: const Text('Open sign-in'),
              ),
            );
          },
        ),
      ),
    );
    await _tap(tester, find.text('Open sign-in'));
    expect(find.text('Continue with Google'), findsNothing);
    await _tap(tester, find.text('Create Compass account'));
    await _enter(tester, 'Email address', 'office@harbor.edu');
    await _enter(tester, 'Password', 'example account password');
    await _tap(tester, find.text('Create account'));
    expect(
      find.text('Verification email sent to office@harbor.edu.'),
      findsOne,
    );
    expect(verified, isFalse);
    await _tap(tester, find.text('I verified my email'));
    expect(verified, isTrue);
    expect(find.text('Open sign-in'), findsOne);
  });

  testWidgets(
    'an existing applicant account can sign in without reentering email',
    (tester) async {
      var signedIn = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async =>
                    signedIn = await openExistingAccountSignIn(
                      context,
                      emailToVerify: 'office@harbor.edu',
                      onCreate: (_, _) async =>
                          throw const ExistingEmailAccount(),
                      onPassword: (email, password) async {
                        expect(email, 'office@harbor.edu');
                        expect(password, 'existing compass password');
                      },
                    ),
                child: const Text('Submit application'),
              ),
            ),
          ),
        ),
      );
      await _tap(tester, find.text('Submit application'));
      await _enter(tester, 'Choose a Compass password', 'new compass password');
      await _tap(tester, find.text('Send verification email'));
      expect(find.text(const ExistingEmailAccount().message), findsOne);
      expect(find.text('office@harbor.edu'), findsOne);
      await _enter(tester, 'Password', 'existing compass password');
      await _tap(tester, find.text('Sign in'));
      expect(signedIn, isTrue);
    },
  );

  testWidgets('an unverified applicant can resume from the verification step', (
    tester,
  ) async {
    var verified = false;
    await tester.pumpWidget(
      MaterialApp(
        home: ExistingAccountSignIn(
          onPassword: (_, _) async => fail('The account already signed in'),
          pendingVerification: const EmailVerificationRequired(
            'office@harbor.edu',
            sent: false,
          ),
          onVerify: () async => verified = true,
        ),
      ),
    );
    expect(_field('Password'), findsNothing);
    await _tap(tester, find.text('I verified my email'));
    expect(verified, isTrue);
  });

  for (final brightness in Brightness.values) {
    for (final width in [390.0, 1120.0]) {
      testWidgets(
        'school application validates the draft before verification (${brightness.name}, ${width.toInt()}px)',
        (tester) async {
          tester.view.physicalSize = Size(width, 700);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final drafts = <SchoolApplicationDraft>[];
          final verificationEmails = <String?>[];
          var verified = false;
          await tester.pumpWidget(
            MaterialApp(
              theme: localCompassTheme(brightness),
              home: SchoolRegistrationPage(
                loadApplication: () async => null,
                submit: (draft) async => drafts.add(draft),
                verifyApplicant: (email) async {
                  verificationEmails.add(email);
                  return verified;
                },
                pickLogo: () async => _logo,
                pickCatalogue: () async => (
                  name: 'Harbor Courses.pdf',
                  bytes: Uint8List.fromList('%PDF-1.7'.codeUnits),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('School name'), findsOne);
          expect(verificationEmails, isEmpty);
          expect(_field('School contact name'), findsNothing);
          expect(_field('City or region'), findsNothing);
          expect(_field('School email domain'), findsNothing);

          await _enter(tester, 'School name', '  Harbor Academy  ');
          await _enter(tester, 'Your full name', 'Casey Morgan');
          await _tap(tester, find.text('Use a different school contact'));
          await _enter(tester, 'School contact name', 'Jordan Counsel');
          await _enter(tester, 'School contact email', 'not a school email');
          await _enter(tester, 'Your email', 'Casey@personal.example');
          await _tap(tester, find.text('Optional details'));
          await _enter(tester, 'School color', '164a73');
          await _enter(tester, 'Your role at the school', 'Dean');
          await _tap(tester, find.text('Submit for review'));

          expect(drafts, isEmpty);
          expect(verificationEmails, isEmpty);
          expect(find.text('Enter a valid school email.'), findsOne);
          await _enter(tester, 'School contact email', 'Office@HARBOR.EDU');
          await _tap(tester, find.text('Submit for review'));

          expect(drafts, isEmpty);
          expect(verificationEmails, isEmpty);
          expect(
            find.textContaining('Confirm that your school uses WebCal.'),
            findsOne,
          );
          expect(find.textContaining('Attach a school logo.'), findsOne);
          expect(
            find.textContaining('Attach a course catalogue PDF.'),
            findsOne,
          );

          await _tap(
            tester,
            find.text('Our school uses WebCal for scheduling'),
          );
          for (final label in ['School logo', 'Course catalogue PDF']) {
            await _tap(
              tester,
              find.descendant(
                of: find.widgetWithText(ListTile, label),
                matching: find.text('Choose'),
              ),
            );
            if (label == 'School logo') {
              expect(find.text('School logo requirements'), findsOne);
              expect(find.textContaining('equal width and height'), findsOne);
              expect(find.textContaining('20 MB'), findsWidgets);
              await _tap(tester, find.text('Choose image'));
            }
          }
          await _tap(tester, find.text('Submit for review'));
          expect(verificationEmails, ['casey@personal.example']);
          expect(drafts, isEmpty);
          expect(find.text('School name'), findsOne);
          expect(find.text('Black-and-white logo attached'), findsOne);
          expect(find.text('Harbor Courses.pdf'), findsOne);

          verified = true;
          await _tap(tester, find.text('Submit for review'));

          expect(verificationEmails, [
            'casey@personal.example',
            'casey@personal.example',
          ]);
          expect(drafts.single.schoolName, 'Harbor Academy');
          expect(drafts.single.emailDomain, 'harbor.edu');
          expect(drafts.single.contactEmail, 'office@harbor.edu');
          expect(drafts.single.contactName, 'Jordan Counsel');
          expect(drafts.single.color, '#164A73');
          expect(drafts.single.applicantRole, 'Dean');
          expect(drafts.single.webcalConfirmed, isTrue);
          expect(drafts.single.logoBytes, _logo);
          expect(drafts.single.catalogueName, 'Harbor Courses.pdf');
          expect(find.text('Application submitted'), findsOne);
          expect(find.textContaining('after approval'), findsOne);
          expect(find.text('School name'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('existing application displays its review status', (
    tester,
  ) async {
    final app = SchoolRegistrationPage(
      loadApplication: () async => const SchoolApplication(
        draft: SchoolApplicationDraft(
          schoolName: 'Harbor Academy',
          applicantName: 'Casey Morgan',
          applicantRole: 'Dean',
          contactEmail: 'office@harbor.edu',
          emailDomain: 'harbor.edu',
        ),
        applicantEmail: 'casey@harbor.edu',
        status: SchoolApplicationStatus.approved,
      ),
      submit: (_) async =>
          throw StateError('Existing application submitted again'),
    );
    await tester.pumpWidget(MaterialApp(home: app));
    await tester.pumpAndSettle();

    expect(find.text('Application approved'), findsOne);
    expect(find.text('Harbor Academy'), findsOne);
    expect(find.text('Submit for review'), findsNothing);
  });

  for (final google in [false, true]) {
    testWidgets(
      'existing account sign-in returns success (${google ? 'Google' : 'password'})',
      (tester) async {
        bool? result;
        (String, String)? credentials;
        var googleCalls = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async =>
                      result = await openExistingAccountSignIn(
                        context,
                        onPassword: (email, password) async =>
                            credentials = (email, password),
                        onGoogle: () async => googleCalls++,
                      ),
                  child: const Text('Open sign-in'),
                ),
              ),
            ),
          ),
        );
        await _tap(tester, find.text('Open sign-in'));

        if (google) {
          await _tap(tester, find.text('Continue with Google'));
          expect(googleCalls, 1);
          expect(credentials, isNull);
        } else {
          await _enter(tester, 'Email address', 'casey@harbor.edu');
          await _enter(tester, 'Password', 'test password ');
          await _tap(tester, find.widgetWithText(FilledButton, 'Sign in'));
          expect(credentials, ('casey@harbor.edu', 'test password '));
          expect(googleCalls, 0);
        }
        expect(result, isTrue);
      },
    );
  }
}
