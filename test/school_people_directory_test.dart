import 'dart:async';

import 'package:compass_flutter/src/data/friend_repository.dart';
import 'package:compass_flutter/src/preview_theme.dart';
import 'package:compass_flutter/src/school_people_directory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const teacher = SchoolDirectoryMember(
    uid: 'jordan',
    name: 'Jordan Lee',
    isFaculty: true,
    subjects: ['Science'],
  );
  const classmate = SchoolDirectoryMember(
    uid: 'morgan',
    name: 'Morgan Chen',
    grade: 11,
  );

  Future<void> showPeople(
    WidgetTester tester,
    _FriendFixture repository, {
    void Function(BuildContext, String, String)? onOpenChat,
  }) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(repository.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: localCompassTheme(Brightness.light),
        home: SchoolPeopleDirectory(
          schoolName: 'Alderline',
          repository: repository,
          onOpenChat: onOpenChat,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Faculty and Student are searchable and start a direct chat', (
    tester,
  ) async {
    final repo = _FriendFixture([teacher, classmate]);
    (String, String)? openedChat;
    await showPeople(
      tester,
      repo,
      onOpenChat: (_, uid, name) => openedChat = (uid, name),
    );
    expect(find.text(classmate.name), findsOneWidget);
    expect(find.text('Grade 11'), findsOneWidget);
    expect(find.text(teacher.name), findsNothing);

    await tester.tap(find.text('Faculty'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'science');
    await tester.pumpAndSettle();
    expect(find.text(teacher.name), findsOneWidget);
    expect(find.text('Science'), findsOneWidget);
    expect(find.text(classmate.name), findsNothing);
    await tester.tap(find.byTooltip('Message Jordan Lee'));
    await tester.pumpAndSettle();
    expect(repo.started, [teacher.uid]);
    expect(openedChat, (teacher.uid, teacher.name));
    expect(find.text('Requests'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Contact visibility can be enabled and disabled', (tester) async {
    final repo = _FriendFixture([]);
    await showPeople(tester, repo);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      false,
    );
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      true,
    );
    expect(find.text('My Name'), findsNothing);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      false,
    );

    expect(tester.takeException(), isNull);
  });
}

class _FriendFixture implements FriendRepository {
  _FriendFixture(this._members);

  List<SchoolDirectoryMember> _members;
  final _membersStream =
      StreamController<List<SchoolDirectoryMember>>.broadcast();
  final started = <String>[];

  @override
  String get uid => 'me';

  @override
  String get myCode => uid;

  @override
  Stream<List<SchoolDirectoryMember>> watchDirectory() async* {
    yield _members;
    yield* _membersStream.stream;
  }

  @override
  Future<void> publishProfile() async {
    _members = [
      ..._members,
      const SchoolDirectoryMember(uid: 'me', name: 'My Name'),
    ];
    _membersStream.add(_members);
  }

  @override
  Future<void> hideProfile() async {
    _members = _members.where((member) => member.uid != uid).toList();
    _membersStream.add(_members);
  }

  @override
  Future<void> startConversation(String otherUid) async =>
      started.add(otherUid);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  Future<void> close() => _membersStream.close();
}
