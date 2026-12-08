import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../chat_message_rules.dart';
import 'school_moderation.dart';

const schoolChatMessageLimit = 4000;
const schoolChatMessagePageSize = 50;
const schoolChatPhotoLimit = 262144;
const _typingLifetime = Duration(seconds: 6);

typedef SchoolChatTyper = ({String uid, String name});

class SchoolChatRoom {
  const SchoolChatRoom(this.id, this.name, {this.ownerId});

  final String id, name;
  final String? ownerId;

  static List<SchoolChatRoom> forStudent(String schoolName, int? grade) => [
    SchoolChatRoom('campus:school', schoolName),
    if (grade != null && grade >= 9 && grade <= 12)
      SchoolChatRoom('campus:grade-$grade', 'Grade $grade'),
  ];

  static List<SchoolChatRoom> forSchool(String schoolName) => [
    SchoolChatRoom('campus:school', schoolName),
    for (var grade = 9; grade <= 12; grade++)
      SchoolChatRoom('campus:grade-$grade', 'Grade $grade'),
  ];

  static SchoolChatRoom forClass(String classId, String title) =>
      SchoolChatRoom('campus:class-$classId', title);

  static String? roomId(String conversationId) =>
      conversationId.startsWith('campus:')
      ? conversationId.substring('campus:'.length)
      : null;
}

class SchoolChatMessage {
  const SchoolChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    required this.createdAt,
    this.replyTo,
    this.senderName,
    this.photo,
    this.unsent = false,
    this.reactions = const {},
    this.editHistory = const [],
  });

  final String id, senderId, text;
  final DateTime createdAt;
  final String? replyTo, photo, senderName;
  final bool unsent;
  final Map<String, String> reactions;
  final List<String> editHistory;

  bool canEdit(String uid, DateTime now) =>
      senderId == uid &&
      !unsent &&
      text.isNotEmpty &&
      editHistory.length < chatEditLimit &&
      withinChatWindow(createdAt, now, chatEditWindow);

  bool canUnsend(String uid, DateTime now) =>
      senderId == uid &&
      !unsent &&
      withinChatWindow(createdAt, now, chatUndoWindow);
}

class SchoolChatActionException implements Exception {
  const SchoolChatActionException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class SchoolChatRepository {
  String get uid;

  String createMessageId();

  Stream<List<SchoolChatMessage>> watchMessages(String friendUid);
  Stream<SchoolChatMessage?> watchLatestMessage(String friendUid);
  Stream<List<SchoolChatTyper>> watchTyping(String friendUid);
  Future<void> setTyping(String friendUid, bool typing);

  Future<List<SchoolChatMessage>> loadOlderMessages(
    String friendUid,
    SchoolChatMessage before,
  );

  Future<void> sendMessage(
    String friendUid, {
    required String messageId,
    required String text,
    String? replyTo,
    String? photo,
  });

  Future<SchoolChatMessage?> getMessage(String friendUid, String messageId);
  Future<void> editMessage(String friendUid, String messageId, String text);
  Future<void> unsendMessage(String friendUid, String messageId);
  Future<void> setReaction(
    String friendUid,
    String messageId,
    String? reaction,
  );
}

class FirebaseSchoolChatRepository implements SchoolChatRepository {
  const FirebaseSchoolChatRepository({
    required this.firestore,
    required this.auth,
    required this.schoolId,
    required this.uid,
  });

  final FirebaseFirestore firestore;
  final FirebaseAuth auth;
  final String schoolId;

  @override
  final String uid;

  static final _validUid = RegExp(r'^[A-Za-z0-9_-]{1,128}$');
  static final _validMessageId = RegExp(r'^[A-Za-z0-9]{20}$');

  CollectionReference<Map<String, dynamic>> get _friendRequests => firestore
      .collection('schools')
      .doc(schoolId)
      .collection('friendRequests');

  void _requireAccount() {
    if (auth.currentUser?.uid != uid) {
      throw const SchoolChatActionException('Sign in again to open chat.');
    }
  }

  CollectionReference<Map<String, dynamic>> _messages(String friendUid) {
    if (SchoolChatRoom.roomId(friendUid) case final room?) {
      return _friendRequests.parent!
          .collection('groupChats')
          .doc(room)
          .collection('messages');
    }
    if (uid == friendUid || !_validUid.hasMatch(friendUid)) {
      throw const SchoolChatActionException('Choose an accepted friend.');
    }
    final participants = [uid, friendUid]..sort();
    return _friendRequests.doc(participants.join(':')).collection('messages');
  }

  Query<Map<String, dynamic>> _history(String friendUid) =>
      _messages(friendUid)
          .orderBy('createdAt', descending: true)
          .orderBy(FieldPath.documentId, descending: true);

  CollectionReference<Map<String, dynamic>> _typing(String friendUid) =>
      _messages(friendUid).parent!.collection('typing');

  @override
  Stream<List<SchoolChatTyper>> watchTyping(String friendUid) => Stream.multi((
    events,
  ) {
    _requireAccount();
    Timer? expiration;
    var current = <({SchoolChatTyper person, DateTime expires})>[];
    void publish() {
      expiration?.cancel();
      final now = DateTime.now();
      current = current.where((entry) => entry.expires.isAfter(now)).toList();
      events.add([for (final entry in current) entry.person]);
      if (current.isNotEmpty) {
        expiration = Timer(current.last.expires.difference(now), publish);
      }
    }

    final subscription = _typing(friendUid)
        .orderBy('updatedAt', descending: true)
        .limit(12)
        .snapshots()
        .listen(
          (snapshot) {
            current = [
              for (final doc in snapshot.docs)
                if (doc.data()
                    case {
                      'name': final String name,
                      'updatedAt': final Timestamp time,
                    }
                    when doc.id != uid)
                  (
                    person: (uid: doc.id, name: name),
                    expires: time.toDate().add(_typingLifetime),
                  ),
            ];
            publish();
          },
          onError: (Object _) {
            current = [];
            publish();
          },
          onDone: () {
            expiration?.cancel();
            events.close();
          },
        );
    events.onCancel = () async {
      expiration?.cancel();
      await subscription.cancel();
    };
  });

  @override
  Future<void> setTyping(String friendUid, bool typing) async {
    _requireAccount();
    final doc = _typing(friendUid).doc(uid);
    if (!typing) {
      await doc.delete();
      return;
    }
    final profile = await firestore.collection('users').doc(uid).get();
    final name = profile.data()?['name'];
    if (name is! String || profile.data()?['schoolId'] != schoolId) return;
    _requireAccount();
    await doc.set({'name': name, 'updatedAt': FieldValue.serverTimestamp()});
  }

  List<SchoolChatMessage> _readPage(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    _requireAccount();
    return [for (final doc in snapshot.docs.reversed) ?_readMessage(doc)];
  }

  SchoolChatMessage? _readMessage(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    if (data case {
      'senderId': final String senderId,
      'text': final String text,
      'createdAt': final Timestamp createdAt,
    }) {
      final photo = data['photo'];
      return SchoolChatMessage(
        id: doc.id,
        senderId: senderId,
        senderName: data['senderName'] as String?,
        text: text,
        createdAt: createdAt.toDate(),
        replyTo: data['replyTo'] as String?,
        photo: photo is Blob ? base64Encode(photo.bytes) : null,
        unsent: data['unsentAt'] is Timestamp,
        reactions: Map<String, String>.from(data['reactions'] as Map? ?? {}),
        editHistory: List<String>.from(data['editHistory'] as List? ?? []),
      );
    }
    return null;
  }

  @override
  String createMessageId() => _friendRequests.doc().id;

  @override
  Stream<List<SchoolChatMessage>> watchMessages(String friendUid) async* {
    _requireAccount();
    yield* _history(friendUid)
        .limit(schoolChatMessagePageSize)
        .snapshots()
        .map(_readPage);
  }

  @override
  Stream<SchoolChatMessage?> watchLatestMessage(String friendUid) async* {
    _requireAccount();
    yield* _history(friendUid)
        .limit(1)
        .snapshots()
        .map((snapshot) => _readPage(snapshot).firstOrNull);
  }

  @override
  Future<List<SchoolChatMessage>> loadOlderMessages(
    String friendUid,
    SchoolChatMessage before,
  ) async {
    _requireAccount();
    final page = await _history(friendUid)
        .startAfter([Timestamp.fromDate(before.createdAt), before.id])
        .limit(schoolChatMessagePageSize)
        .get(const GetOptions(source: Source.server));
    return _readPage(page);
  }

  @override
  Future<void> sendMessage(
    String friendUid, {
    required String messageId,
    required String text,
    String? replyTo,
    String? photo,
  }) async {
    _requireAccount();
    final body = _checkedText(text, allowEmpty: photo != null);
    Blob? attachment;
    if (photo != null) {
      final bytes = base64Decode(photo);
      if (bytes.isEmpty || bytes.length > schoolChatPhotoLimit) {
        throw const SchoolChatActionException('Choose a smaller photo.');
      }
      attachment = Blob(bytes);
    }
    if (!_validMessageId.hasMatch(messageId)) {
      throw const SchoolChatActionException(
        'Start a new message and try again.',
      );
    }

    final ref = _messages(friendUid).doc('$uid:$messageId');
    final group = SchoolChatRoom.roomId(friendUid) != null;
    // Users can retry when the acknowledgement is lost. Read the same document
    // first so the retry cannot overwrite a delivered message or add a duplicate.
    try {
      await firestore.runTransaction((transaction) async {
        _requireAccount();
        final sent = (await transaction.get(ref)).data();
        if (sent != null) {
          final existingPhoto = sent['photo'];
          if (sent['senderId'] == uid &&
              sent['text'] == body &&
              sent['replyTo'] == replyTo &&
              (existingPhoto is Blob
                      ? base64Encode(existingPhoto.bytes)
                      : null) ==
                  photo) {
            return;
          }
          throw const SchoolChatActionException(
            'This message was already sent. Start a new message.',
          );
        }
        String? senderName;
        if (group) {
          final profile = await transaction.get(
            firestore.collection('users').doc(uid),
          );
          senderName = profile.data()?['name'] as String?;
        }
        transaction.set(ref, {
          'senderId': uid,
          if (group) 'senderName': senderName,
          'text': body,
          'createdAt': FieldValue.serverTimestamp(),
          'replyTo': ?replyTo,
          'photo': ?attachment,
        });
      });
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw SchoolChatActionException(
          group
              ? 'Messaging is unavailable in this group.'
              : 'Messaging is unavailable with this person.',
        );
      }
      rethrow;
    }
  }

  String _checkedText(String text, {bool allowEmpty = false}) {
    final body = text.trim();
    if ((!allowEmpty && body.isEmpty) || body.length > schoolChatMessageLimit) {
      throw const SchoolChatActionException(
        'Enter a message with up to $schoolChatMessageLimit characters.',
      );
    }
    if (body.isNotEmpty && !communityTextAllowed(body)) {
      throw const SchoolChatActionException(communityTextWarning);
    }
    return body;
  }

  @override
  Future<SchoolChatMessage?> getMessage(
    String friendUid,
    String messageId,
  ) async {
    _requireAccount();
    final doc = await _messages(friendUid)
        .doc(messageId)
        .get(const GetOptions(source: Source.server));
    _requireAccount();
    return _readMessage(doc);
  }

  @override
  Future<void> editMessage(String friendUid, String messageId, String text) {
    final body = _checkedText(text);
    return _changeMessage(friendUid, messageId, (message) {
      if (!message.canEdit(uid, DateTime.now())) {
        throw const SchoolChatActionException(
          'This message can no longer be edited.',
        );
      }
      if (message.text == body) return {};
      return {
        'text': body,
        'editHistory': [...message.editHistory, message.text],
        'editedAt': FieldValue.serverTimestamp(),
      };
    });
  }

  @override
  Future<void> unsendMessage(String friendUid, String messageId) =>
      _changeMessage(friendUid, messageId, (message) {
        if (!message.canUnsend(uid, DateTime.now())) {
          throw const SchoolChatActionException(
            'You can undo send for two minutes.',
          );
        }
        return {
          'text': '',
          'unsentAt': FieldValue.serverTimestamp(),
          'editHistory': FieldValue.delete(),
          'editedAt': FieldValue.delete(),
          'photo': FieldValue.delete(),
          'reactions': FieldValue.delete(),
        };
      });

  @override
  Future<void> setReaction(
    String friendUid,
    String messageId,
    String? reaction,
  ) => _changeMessage(friendUid, messageId, (message) {
    if (message.unsent ||
        (reaction != null && !chatReactions.containsKey(reaction))) {
      throw const SchoolChatActionException(
        'This message cannot be reacted to.',
      );
    }
    final updated = {...message.reactions};
    if (reaction == null) {
      updated.remove(uid);
    } else {
      updated[uid] = reaction;
    }
    return {'reactions': updated};
  });

  Future<void> _changeMessage(
    String friendUid,
    String messageId,
    Map<String, Object?> Function(SchoolChatMessage) update,
  ) async {
    _requireAccount();
    final ref = _messages(friendUid).doc(messageId);
    try {
      await firestore.runTransaction<void>((transaction) async {
        _requireAccount();
        final message = _readMessage(await transaction.get(ref));
        if (message == null) {
          throw const SchoolChatActionException('This message is unavailable.');
        }
        final changes = update(message);
        if (changes.isNotEmpty) transaction.update(ref, changes);
      });
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw const SchoolChatActionException(
          'This action is no longer available.',
        );
      }
      rethrow;
    }
  }
}
