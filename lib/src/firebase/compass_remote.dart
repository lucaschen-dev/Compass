import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../community_models.dart';
import '../data/firestore_repositories.dart';
import '../data/friend_repository.dart';
import '../data/school_chat_repository.dart';
import '../data/school_chat_groups.dart';
import '../data/school_moderation.dart';
import '../data/school_post_categories.dart';
import '../data/school_post_review.dart';
import '../data/school_resources.dart';
import '../data/schoolwork.dart';
import '../data/sync_codec.dart';
import '../data/user_state.dart';
import '../school_demo.dart';
import 'school_chat_push.dart';

const syncOfflineMessage =
    "Saved on this device. Compass couldn't sync that change.";

class CompassRemote {
  CompassRemote({
    required this.uid,
    required this.school,
    required this.gateway,
    required this.readState,
    required this.applyState,
    required this.notice,
  });

  final String uid;
  final DemoSchool school;
  final FirestoreGateway gateway;
  final UserSchoolState Function() readState;
  final Future<void> Function(UserSchoolState state) applyState;
  final ValueNotifier<String?> notice;

  late final FirebaseFriendRepository friends = FirebaseFriendRepository(
    firestore: gateway.firestore,
    auth: gateway.auth,
    schoolId: school.id,
    uid: uid,
  );
  late final SchoolChatRepository chat = FirebaseSchoolChatRepository(
    firestore: gateway.firestore,
    auth: gateway.auth,
    schoolId: school.id,
    uid: uid,
  );
  late final SchoolChatGroups groups = SchoolChatGroups(
    gateway.firestore,
    school.id,
    uid,
  );
  late final SchoolChatPush chatPush = SchoolChatPush(
    gateway.firestore,
    gateway.preferences,
    school.id,
    uid,
  );
  late final Stream<int?> enrolledGrade = gateway.firestore
      .collection('users')
      .doc(uid)
      .snapshots()
      .map((snapshot) {
        final profile = snapshot.data();
        if (profile?['schoolId'] != school.id) return null;
        return profile?['grade'] as int?;
      });

  late final SchoolModeration moderation = FirebaseSchoolModeration(
    firestore: gateway.firestore,
    auth: gateway.auth,
    schoolId: school.id,
    uid: uid,
  );
  late final SchoolResourcesRepository resources = SchoolResourcesRepository(
    firestore: gateway.firestore,
    auth: gateway.auth,
    uid: uid,
    schoolId: school.id,
  );
  late final SchoolPostCategories postCategories = FirebaseSchoolPostCategories(
    firestore: gateway.firestore,
    schoolId: school.id,
    mayManage: resources.canManage,
  );
  late final SchoolPostReview postReview = FirebaseSchoolPostReview(
    firestore: gateway.firestore,
    auth: gateway.auth,
    schoolId: school.id,
    uid: uid,
  );
  late final SchoolworkRepository schoolwork = SchoolworkRepository.firebase(
    firestore: gateway.firestore,
    schoolId: school.id,
    uid: uid,
    canManage: resources.canManage,
  );

  Stream<List<SchoolChatRoom>> watchOfficialChatRooms() => Stream.multi((
    controller,
  ) {
    int? grade;
    var classes = const <SchoolChatRoom>[];
    void publish() => controller.add([
      ...SchoolChatRoom.forStudent(school.name, grade),
      ...classes,
    ]);
    publish();
    final grades = enrolledGrade.listen((value) {
      grade = value;
      publish();
    }, onError: (Object _) {});
    final roster = schoolwork
        .watchClassAccess()
        .asyncMap((_) async {
          final sections = await schoolwork.classes(office: false);
          final memberships = await Future.wait([
            for (final section in sections) schoolwork.membership(section.id),
          ]);
          return [
            for (final (index, section) in sections.indexed)
              if (memberships[index]?.role == ClassRole.student ||
                  memberships[index]?.role == ClassRole.teacher)
                SchoolChatRoom.forClass(section.id, section.title),
          ];
        })
        .listen(
          (rooms) {
            classes = rooms;
            publish();
          },
          onError: (Object _) {
            classes = [];
            publish();
          },
        );
    controller.onCancel = () async {
      await grades.cancel();
      await roster.cancel();
    };
  });

  CommunityController? controller;
  String? _baseline;
  String? _latest;
  String? _lastState;
  bool _suppress = false;
  Timer? _timer;

  String get _postsKey => 'compass.sync.$uid.${school.id}.postsAt';
  String get _seedKey => 'compass.sync.$uid.${school.id}.seededRemote';

  void onCommunityWrite(String encoded) {
    if (_suppress) {
      _baseline = encoded;
      return;
    }
    _latest = encoded;
    schedulePush();
  }

  void schedulePush() {
    if (_suppress) return;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), () {
      unawaited(flush());
    });
  }

  Future<void> hydrate(CommunityController controller) async {
    this.controller = controller;
    controller.moderation = moderation;
    unawaited(friends.refreshProfileListing().catchError((Object _) {}));
    _suppress = true;
    try {
      await gateway.listSchools();
      final state = await gateway.loadState(uid, school.id);
      if (state != null) {
        await applyState(state);
        await controller.replaceLists(
          savedPosts: state.savedPosts.toSet(),
          likedPosts: state.likedPosts.toSet(),
          followedTags: state.followedTags.toSet(),
          clubApplies: state.clubApplies.toSet(),
        );
      }
      final remotePosts = await gateway.fetchPosts(school.id, uid);
      await controller.replaceLists(
        posts: mergePosts(
          local: controller.posts,
          remote: remotePosts,
          uid: uid,
        ),
      );
      _baseline = controller.encode();
      _latest = _baseline;
      _lastState = jsonEncode(readState().toMap());
      _suppress = false;
      await _seedOwned(
        remotePostsEmpty: remotePosts.isEmpty,
        hadState: state != null,
        controller: controller,
      );
      final now = DateTime.now().toIso8601String();
      await gateway.preferences.setString(_postsKey, now);
    } catch (_) {
      _reportOffline();
    } finally {
      _suppress = false;
      _baseline ??= controller.encode();
      _latest ??= _baseline;
      _lastState ??= jsonEncode(readState().toMap());
    }
  }

  Future<void> _seedOwned({
    required bool remotePostsEmpty,
    required bool hadState,
    required CommunityController controller,
  }) async {
    if (await gateway.preferences.getBool(_seedKey) == true) return;
    try {
      if (!hadState) {
        final state = readState();
        await gateway.saveState(uid, school.id, state);
        _lastState = jsonEncode(state.toMap());
      }
      if (remotePostsEmpty) {
        final delta = diffEncoded(
          previousEncoded: null,
          nextEncoded: controller.encode(),
          uid: uid,
        );
        await gateway.applyDelta(
          school.id,
          CommunityDelta(
            upsertPosts: delta.upsertPosts,
            upsertReplies: delta.upsertReplies,
          ),
          uid,
        );
      }
      await gateway.preferences.setBool(_seedKey, true);
      _baseline = controller.encode();
    } catch (_) {
      _reportOffline();
    }
  }

  late final Stream<List<GallerySubmission>> gallerySubmissions = gateway
      .watchGallerySubmissions(school.id, uid);

  Future<void> submitGalleryPost(CommunityPost post) =>
      gateway.submitGalleryPost(school.id, uid, post);

  Future<void> flush() async {
    final current = controller;
    final encoded = _latest ?? current?.encode();
    if (current == null || encoded == null) return;
    final changes = diffEncoded(
      previousEncoded: _baseline,
      nextEncoded: encoded,
      uid: uid,
    );
    // Real direct messages live under a school conversation pair and use the
    // chat repository. Existing local demo threads are never uploaded here.
    final delta = CommunityDelta(
      profile: changes.profile,
      upsertPosts: changes.upsertPosts,
      deletePostIds: changes.deletePostIds,
      upsertReplies: changes.upsertReplies,
      deleteReplies: changes.deleteReplies,
    );
    final state = readState();
    final stateJson = jsonEncode(state.toMap());
    final stateChanged = stateJson != _lastState;
    if (delta.isEmpty && !stateChanged) {
      _baseline = encoded;
      return;
    }
    try {
      if (stateChanged) await gateway.saveState(uid, school.id, state);
      if (!delta.isEmpty) await gateway.applyDelta(school.id, delta, uid);
      _baseline = encoded;
      _lastState = stateJson;
    } catch (_) {
      _reportOffline();
    }
  }

  Future<void> refreshPosts({bool force = false}) async {
    if (controller == null) return;
    if (!force && !await _stale(_postsKey)) return;
    try {
      final remote = await gateway.fetchPosts(school.id, uid);
      final merged = mergePosts(
        local: controller!.posts,
        remote: remote,
        uid: uid,
      );
      _suppress = true;
      await controller!.replaceLists(posts: merged);
      await gateway.preferences.setString(
        _postsKey,
        DateTime.now().toIso8601String(),
      );
    } catch (_) {
      _reportOffline();
    } finally {
      _suppress = false;
      _baseline = controller?.encode();
    }
  }

  Future<void> dispose() async {
    chatPush.dispose();
    _timer?.cancel();
    controller?.moderation = null;
    moderation.dispose();
  }

  Future<bool> _stale(String key) async {
    final raw = await gateway.preferences.getString(key);
    final at = raw == null ? null : DateTime.tryParse(raw);
    if (at == null) return true;
    return DateTime.now().difference(at) > remoteStaleAfter;
  }

  void _reportOffline() {
    notice.value = null;
    notice.value = syncOfflineMessage;
  }
}
