import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'school_chat_repository.dart';

typedef ChatPreference = ({bool pinned, bool muted});

class SchoolChatGroups {
  const SchoolChatGroups(this.firestore, this.schoolId, this.uid);

  final FirebaseFirestore firestore;
  final String schoolId, uid;

  CollectionReference<Map<String, dynamic>> get _groups =>
      firestore.collection('schools/$schoolId/groupChats');
  CollectionReference<Map<String, dynamic>> get _preferences =>
      firestore.collection('users/$uid/schools/$schoolId/chatPreferences');

  Stream<List<SchoolChatRoom>> watchRooms(
    List<SchoolChatRoom> official, {
    bool administration = false,
  }) {
    final local = {for (final room in official) room.id: room};
    var custom = const <SchoolChatRoom>[];
    final subscriptions = <StreamSubscription<dynamic>>[];
    late final StreamController<List<SchoolChatRoom>> stream;
    void update() => stream.add([...local.values, ...custom]);
    stream = StreamController<List<SchoolChatRoom>>(
      onListen: () {
        update();
        for (final room in official) {
          subscriptions.add(
            _groups.doc(SchoolChatRoom.roomId(room.id)!).snapshots().listen((
              snapshot,
            ) {
              final title = snapshot.data()?['name'];
              local[room.id] = SchoolChatRoom(
                room.id,
                title is String && title.isNotEmpty ? title : room.name,
              );
              update();
            }, onError: (_) {}),
          );
        }
        if (!administration) {
          subscriptions.add(
            _groups
                .where('participants', arrayContains: uid)
                .snapshots()
                .listen((snapshot) {
                  custom = [
                    for (final doc in snapshot.docs)
                      if (doc.data() case {
                        'name': final String name,
                        'ownerId': final String owner,
                      })
                        SchoolChatRoom(
                          'campus:${doc.id}',
                          name,
                          ownerId: owner,
                        ),
                  ];
                  update();
                }, onError: stream.addError),
          );
        }
      },
      onCancel: () async {
        for (final sub in subscriptions) {
          await sub.cancel();
        }
      },
    );
    return stream.stream;
  }

  Stream<Map<String, ChatPreference>> watchPreferences() =>
      _preferences.snapshots().map(
        (snapshot) => {
          for (final doc in snapshot.docs)
            doc.id: (
              pinned: doc.data()['pinned'] == true,
              muted: doc.data()['muted'] == true,
            ),
        },
      );

  Future<void> setPreference(String id, {bool? pinned, bool? muted}) =>
      _preferences.doc(id).set({
        'pinned': ?pinned,
        'muted': ?muted,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

  Future<SchoolChatRoom> create(String name, Set<String> members) async {
    final ref = _groups.doc();
    final id = 'custom-${ref.id}';
    await _groups.doc(id).set({
      'name': name,
      'ownerId': uid,
      'participants': {uid, ...members}.toList(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return SchoolChatRoom('campus:$id', name, ownerId: uid);
  }

  Future<void> rename(SchoolChatRoom room, String name) =>
      _groups.doc(SchoolChatRoom.roomId(room.id)!).set({
        'name': name,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
}
