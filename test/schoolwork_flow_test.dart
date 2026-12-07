import 'package:compass_flutter/src/data/schoolwork.dart';
import 'package:compass_flutter/src/school_demo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fixtures/app_session.dart';

void main() {
  testWidgets(
    'student home connects total attendance, submission and teacher feedback',
    (tester) async {
      final previous = SharedPreferencesAsyncPlatform.instance;
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      addTearDown(() => SharedPreferencesAsyncPlatform.instance = previous);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final prefs = SharedPreferencesAsync();
      final school = demoSchools.first;
      await seedSession(prefs, school);
      final office = SchoolworkRepository.demo(
        prefs,
        school.id,
        'alex@${school.id}.example',
      );
      final today = academicDay(DateTime.now());
      await office.markAttendance(
        ['demo-design'],
        today,
        'demo-student',
        AttendanceStatus.present,
      );
      await office.markAttendance(
        ['demo-class'],
        today,
        'demo-student',
        AttendanceStatus.late,
      );
      await boot(tester);
      expect(find.text('My school day'), findsOneWidget);
      expect(find.byTooltip('Preview as'), findsNothing);
      expect(find.text('Manage roster'), findsNothing);
      expect(find.text('Environmental Science'), findsOneWidget);
      await tapVisible(tester, find.widgetWithText(ListTile, 'Attendance'));
      expect(find.text('1'), findsOneWidget);
      expect(find.text('2'), findsNothing);
      expect(find.text('Attendance totals'), findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Environmental Science'),
          matching: find.text('Late'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Studio Design'),
          matching: find.text('Present'),
        ),
        findsOneWidget,
      );
      expect(find.byType(ChoiceChip), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tapVisible(tester, find.text('Environmental Science'));
      expect(find.text('Field notes on Friday'), findsOneWidget);
      expect(find.text('Environmental Science syllabus'), findsOneWidget);
      await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Topics'));
      expect(find.text('Campus habitats'), findsOneWidget);
      expect(find.text('Add topic'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tapVisible(tester, find.widgetWithText(ListTile, 'Assignments'));
      expect(find.text('Due today'), findsOneWidget);
      expect(find.text('Due tomorrow'), findsOneWidget);
      expect(find.text('Three poster sketches'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Find an assignment'),
        'World History',
      );
      await tester.pumpAndSettle();
      expect(find.text('Compare two primary sources'), findsOneWidget);
      expect(find.text('Three poster sketches'), findsNothing);
      await tester.enterText(
        find.widgetWithText(TextField, 'Find an assignment'),
        'Campus biodiversity journal',
      );
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.widgetWithText(ListTile, 'Campus biodiversity journal'),
      );
      await tapVisible(tester, find.text('Submit work'));
      expect(find.widgetWithText(TextButton, 'Upload file'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Your answer'),
        'Three local plants.',
      );
      await tapVisible(tester, find.widgetWithText(FilledButton, 'Submit'));
      expect(find.text('Submitted'), findsOneWidget);
      expect(find.text('Awaiting feedback'), findsOneWidget);

      final teacher = SchoolworkRepository.demo(
        prefs,
        school.id,
        'alex@${school.id}.example',
      ).demoView(SchoolworkRole.teacher);
      final tasks = await teacher.assignments('demo-class');
      final assignment = tasks.firstWhere(
        (task) => task.title == 'Campus biodiversity journal',
      );
      final submission = await teacher.submission(
        'demo-class',
        assignment.id,
        'demo-student',
      );
      expect(submission?.text, 'Three local plants.');
      await teacher.grade(
        'demo-class',
        assignment.id,
        'demo-student',
        submission!.revision,
        95,
        'Clear observations.',
        outOf: 100,
      );
      await boot(tester);
      await tapVisible(tester, find.text('Environmental Science'));
      await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Assignments'));
      await tapVisible(tester, find.text('Campus biodiversity journal'));
      expect(find.text('95 / 100'), findsOneWidget);
      expect(find.text('Clear observations.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'current course grades apply teacher weights, with report cards released separately',
    (tester) async {
      final previous = SharedPreferencesAsyncPlatform.instance;
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      addTearDown(() => SharedPreferencesAsyncPlatform.instance = previous);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final prefs = SharedPreferencesAsync();
      final school = demoSchools.first;
      await seedSession(prefs, school);
      final office = SchoolworkRepository.demo(
        prefs,
        school.id,
        'alex@${school.id}.example',
      );
      final teacher = office.demoView(DemoSchoolworkView.teacher);
      const classId = 'demo-class';
      const student = 'demo-student';
      final due = academicDay(DateTime.now());

      await teacher.saveGradeCategory(
        classId,
        id: 'quizzes',
        name: 'Quiz',
        weight: 40,
      );
      await teacher.saveGradeCategory(
        classId,
        id: 'projects',
        name: 'Field Project',
        weight: 60,
      );
      await teacher.publishAssignment(
        classId,
        assignmentId: 'quiz',
        title: 'Plant identification quiz',
        instructions: 'Complete in class.',
        due: due,
        categoryId: 'quizzes',
        points: 20,
      );
      await teacher.publishAssignment(
        classId,
        assignmentId: 'project',
        title: 'Greenhouse proposal',
        instructions: 'Present your design.',
        due: due,
        categoryId: 'projects',
        points: 80,
      );
      await teacher.grade(
        classId,
        'quiz',
        student,
        AssignmentFeedback.withoutSubmission,
        12,
        '',
        outOf: 20,
      );
      await teacher.grade(
        classId,
        'project',
        student,
        AssignmentFeedback.withoutSubmission,
        76,
        '',
        outOf: 80,
      );

      await boot(tester);
      final course = find.byKey(const ValueKey(classId));
      expect(
        find.descendant(of: course, matching: find.text('81.00%')),
        findsOneWidget,
      );
      expect(find.textContaining('Report card ·'), findsNothing);
      expect(find.textContaining('GPA'), findsNothing);
      await tapVisible(tester, find.text('Environmental Science'));
      await tapVisible(tester, find.text('Grade details'));
      expect(find.text('Current course grade'), findsOneWidget);
      expect(find.text('40% weight · 60.00%'), findsOneWidget);
      expect(find.text('76 / 80'), findsOneWidget);
      await teacher.publishCourseGrade(classId, student, 81);
      await office.publishReportCard('Fall term');
      await boot(tester);
      expect(find.text('Report card · Fall term'), findsOneWidget);
      expect(find.text('81%'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  test(
    'overdue online work stays zero until graded, while offline work waits',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final previous = SharedPreferencesAsyncPlatform.instance;
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      addTearDown(() => SharedPreferencesAsyncPlatform.instance = previous);
      final office = SchoolworkRepository.demo(
        SharedPreferencesAsync(),
        'alderline',
        'deadlines',
      );
      final teacher = office.demoView(DemoSchoolworkView.teacher);
      final student = office.demoView(DemoSchoolworkView.student);
      const cls = 'demo-class';
      final deadline = DateTime.now().subtract(const Duration(hours: 1));
      for (final mode in AssignmentDelivery.values) {
        await teacher.publishAssignment(
          cls,
          assignmentId: mode.name,
          title: mode.label,
          instructions: 'Show your work.',
          due: academicDay(deadline),
          deadline: deadline,
          delivery: mode,
          points: mode == AssignmentDelivery.online ? 20 : 80,
        );
      }

      Future<CourseGradebook> gradebook() =>
          student.watchGradebook(cls, student.uid).first;
      var book = await gradebook();
      expect(book.currentGrade, 0);
      expect(
        book.entries
            .where((entry) => entry.missing)
            .map((entry) => entry.assignment.id),
        ['online'],
      );
      await expectLater(
        student.submit(cls, 'offline', 'My offline work', ''),
        throwsArgumentError,
      );
      await student.submit(cls, 'online', 'First late submission', '');
      final first = (await student.submission(
        cls,
        'online',
        student.uid,
      ))!.firstSubmittedAt;
      await student.submit(cls, 'online', 'Revision of late submission', '');
      final revision = (await student.submission(cls, 'online', student.uid))!;
      expect(first, isNotNull);
      expect(revision.firstSubmittedAt, first);
      expect((await gradebook()).currentGrade, 0);

      await teacher.grade(
        cls,
        'online',
        student.uid,
        revision.revision,
        18,
        '',
        outOf: 20,
      );
      expect((await gradebook()).currentGrade, 90);
      await teacher.grade(
        cls,
        'offline',
        student.uid,
        AssignmentFeedback.withoutSubmission,
        58,
        '',
        outOf: 80,
      );
      book = await gradebook();
      expect(book.currentGrade, 76);
      expect(book.entries.where((entry) => entry.missing), isEmpty);
    },
  );
}
