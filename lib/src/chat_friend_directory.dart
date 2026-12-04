import 'package:material_ui/material_ui.dart';

import 'app_ui.dart';
import 'community_models.dart';
import 'data/friend_repository.dart';
import 'school_people_directory.dart';

Future<void> openDemoContactDirectory(
  BuildContext context, {
  required CommunityController community,
  required Future<void> Function(SchoolDirectoryMember) onMessage,
}) {
  final school = community.school;
  final faculty = switch (school.id) {
    'alderline' => const [
      SchoolDirectoryMember(
        uid: 'alderline-taylor-morgan',
        name: 'Taylor Morgan',
        isFaculty: true,
      ),
      SchoolDirectoryMember(
        uid: 'alderline-morgan-lee',
        name: 'Morgan Lee',
        isFaculty: true,
      ),
    ],
    _ => const [
      SchoolDirectoryMember(
        uid: 'cedarbrook-jamie-patel',
        name: 'Jamie Patel',
        isFaculty: true,
      ),
      SchoolDirectoryMember(
        uid: 'cedarbrook-drew-park',
        name: 'Drew Park',
        isFaculty: true,
      ),
    ],
  };
  final contacts = [
    ...faculty,
    for (final peer in school.classmates)
      SchoolDirectoryMember(uid: peer.id, name: peer.name),
  ]..sort((a, b) => a.name.compareTo(b.name));
  final directory = Stream.value(contacts);
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (routeContext) => ContactPage(
        schoolName: shortSchoolName(school),
        directory: directory,
        isBlocked: (uid) => isBlockedClassmate(community, uid),
        onMessage: (contact) async {
          Navigator.pop(routeContext);
          if (context.mounted) await onMessage(contact);
        },
      ),
    ),
  );
}

bool isBlockedClassmate(CommunityController community, String personId) =>
    community.threads.any(
      (thread) =>
          !thread.group && thread.left && thread.members.contains(personId),
    );
