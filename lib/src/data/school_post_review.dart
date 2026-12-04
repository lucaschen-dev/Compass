import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../campus_photo_media.dart';
import '../community_models.dart';
import 'sync_codec.dart';

enum PostPublication { published, pending, rejected }

class SchoolPostReviewItem {
  const SchoolPostReviewItem(this.post, this.status);

  final CommunityPost post;
  final GallerySubmissionStatus status;
}

abstract interface class SchoolPostReview {
  Stream<bool> watchRequired();
  Stream<List<SchoolPostReviewItem>> watchPending({bool photos = false});
  Stream<List<GallerySubmission>> watchOwn();
  Future<PostPublication> submit(CommunityPost post);
  Future<void> setRequired(bool required);
  Future<void> decide(SchoolPostReviewItem item, {required bool approve});
}

class FirebaseSchoolPostReview implements SchoolPostReview {
  const FirebaseSchoolPostReview({
    required this.firestore,
    required this.auth,
    required this.schoolId,
    required this.uid,
  });

  final FirebaseFirestore firestore;
  final FirebaseAuth auth;
  final String schoolId, uid;

  DocumentReference<Map<String, dynamic>> get _school =>
      firestore.collection('schools').doc(schoolId);
  DocumentReference<Map<String, dynamic>> get _settings =>
      _school.collection('communitySettings').doc('postReview');
  CollectionReference<Map<String, dynamic>> _queue(bool photos) =>
      _school.collection(photos ? 'photoSubmissions' : 'postSubmissions');

  void _requireAccount() {
    if (auth.currentUser?.uid != uid) {
      throw StateError('Sign in again to continue.');
    }
  }

  @override
  Stream<bool> watchRequired() => _settings.snapshots().map(
    (snapshot) => snapshot.data()?['required'] == true,
  );

  @override
  Stream<List<GallerySubmission>> watchOwn() =>
      _queue(false)
          .where('authorId', isEqualTo: uid)
          .orderBy(FieldPath.documentId, descending: true)
          .limit(20)
          .snapshots()
          .map(
            (snapshot) => [
              for (final doc in snapshot.docs)
                if (doc.data() case {
                  'post': {'title': final String title},
                  'status': final String status,
                })
                  for (final value in GallerySubmissionStatus.values)
                    if (value.name == status)
                      GallerySubmission(title: title, status: value),
            ],
          );

  @override
  Stream<List<SchoolPostReviewItem>> watchPending({bool photos = false}) =>
      _queue(photos)
          .where('status', isEqualTo: 'pending')
          .limit(25)
          .snapshots()
          .map(
            (snapshot) => [
              for (final doc in snapshot.docs)
                SchoolPostReviewItem(
                  localPostFromRemote(
                    photos
                        ? doc.data()
                        : Map<String, dynamic>.from(doc.data()['post'] as Map),
                    uid,
                  ),
                  GallerySubmissionStatus.pending,
                ),
            ]..sort((a, b) => a.post.at.compareTo(b.post.at)),
          );

  @override
  Future<PostPublication> submit(CommunityPost post) async {
    _requireAccount();
    final published = _school.collection('posts').doc(post.id);
    final submission = _queue(false).doc(post.id);
    return firestore
        .runTransaction((transaction) async {
          _requireAccount();
          final existing = (await transaction.get(published)).data();
          if (existing != null) {
            if (existing['authorId'] != uid) {
              throw StateError('Create a new draft.');
            }
            return PostPublication.published;
          }
          final prior = (await transaction.get(submission)).data();
          if (prior != null) {
            return prior['status'] == 'pending'
                ? PostPublication.pending
                : PostPublication.rejected;
          }
          final policy = (await transaction.get(_settings)).data();
          final account = (await transaction.get(
            firestore.collection('users').doc(uid),
          )).data();
          final name = account?['name'];
          if (account?['schoolId'] != schoolId || name is! String) {
            throw StateError('Sign in again to post to your school.');
          }
          final data = remotePostJson(post, uid, verifiedAuthorName: name);
          if (policy?['required'] != true) {
            transaction.set(published, data);
            return PostPublication.published;
          }
          transaction.set(submission, {
            'authorId': uid,
            'post': data,
            'status': 'pending',
            'submittedAt': FieldValue.serverTimestamp(),
          });
          return PostPublication.pending;
        })
        .timeout(const Duration(seconds: 18));
  }

  @override
  Future<void> setRequired(bool required) async {
    _requireAccount();
    await _settings
        .set({'required': required, 'updatedAt': FieldValue.serverTimestamp()})
        .timeout(const Duration(seconds: 18));
  }

  @override
  Future<void> decide(
    SchoolPostReviewItem item, {
    required bool approve,
  }) async {
    _requireAccount();
    final photos = item.post.category == PostCategory.gallery;
    final ref = _queue(photos).doc(item.post.id);
    await firestore
        .runTransaction((transaction) async {
          _requireAccount();
          final current = (await transaction.get(ref)).data();
          if (current == null || current['status'] != 'pending') return;
          if (approve) {
            final data = photos
                ? (Map<String, dynamic>.of(current)
                    ..remove('status')
                    ..remove('submittedAt'))
                : Map<String, dynamic>.from(current['post'] as Map);
            if (photos &&
                !(data['photos'] as List).every(
                  (image) => image is String && isSharedGalleryPhoto(image),
                )) {
              throw const FormatException('An attached photo is unreadable.');
            }
            transaction.set(
              _school.collection('posts').doc(item.post.id),
              data,
            );
          }
          transaction.update(ref, {
            'status': approve ? 'approved' : 'rejected',
            'reviewedAt': FieldValue.serverTimestamp(),
            'reviewedBy': uid,
            if (photos) 'photos': FieldValue.delete(),
          });
        })
        .timeout(const Duration(seconds: 18));
  }
}

class DemoSchoolPostReview implements SchoolPostReview {
  DemoSchoolPostReview(this.preferences, this.community, this.key);

  final SharedPreferencesAsync preferences;
  final CommunityController community;
  final String key;
  final _updates = StreamController<void>.broadcast();

  Future<bool> _required() async =>
      await preferences.getBool('$key.required') ?? false;

  Future<List<SchoolPostReviewItem>> _items() async {
    final data = await preferences.getString('$key.submissions');
    if (data == null) return const [];
    return [
      for (final item in jsonDecode(data) as List)
        SchoolPostReviewItem(
          CommunityPost.fromJson(
            Map<String, dynamic>.from(item['post'] as Map),
          ),
          GallerySubmissionStatus.values.byName(item['status'] as String),
        ),
    ];
  }

  Future<void> _save(List<SchoolPostReviewItem> items) async {
    await preferences.setString(
      '$key.submissions',
      jsonEncode([
        for (final item in items)
          {'post': item.post.toJson(), 'status': item.status.name},
      ]),
    );
    if (!_updates.isClosed) _updates.add(null);
  }

  @override
  Stream<bool> watchRequired() async* {
    yield await _required();
    yield* _updates.stream.asyncMap((_) => _required());
  }

  @override
  Stream<List<SchoolPostReviewItem>> watchPending({
    bool photos = false,
  }) async* {
    Future<List<SchoolPostReviewItem>> current() async => (await _items())
        .where(
          (item) =>
              item.status == GallerySubmissionStatus.pending &&
              (item.post.category == PostCategory.gallery) == photos,
        )
        .toList();
    yield await current();
    yield* _updates.stream.asyncMap((_) => current());
  }

  @override
  Stream<List<GallerySubmission>> watchOwn() async* {
    Future<List<GallerySubmission>> current() async => [
      for (final item in await _items())
        GallerySubmission(title: item.post.title, status: item.status),
    ];
    yield await current();
    yield* _updates.stream.asyncMap((_) => current());
  }

  @override
  Future<PostPublication> submit(CommunityPost post) async {
    if (!await _required()) return PostPublication.published;
    final items = await _items();
    await _save([
      SchoolPostReviewItem(post, GallerySubmissionStatus.pending),
      ...items.where((item) => item.post.id != post.id),
    ]);
    return PostPublication.pending;
  }

  @override
  Future<void> setRequired(bool required) async {
    await preferences.setBool('$key.required', required);
    if (!_updates.isClosed) _updates.add(null);
  }

  @override
  Future<void> decide(
    SchoolPostReviewItem item, {
    required bool approve,
  }) async {
    final items = await _items();
    if (!items.any(
      (entry) =>
          entry.post.id == item.post.id &&
          entry.status == GallerySubmissionStatus.pending,
    )) {
      return;
    }
    if (approve) {
      await community.change(
        () => community.posts = [
          item.post,
          ...community.posts.where((post) => post.id != item.post.id),
        ],
      );
    }
    await _save([
      for (final entry in items)
        if (entry.post.id == item.post.id)
          SchoolPostReviewItem(
            entry.post,
            approve
                ? GallerySubmissionStatus.approved
                : GallerySubmissionStatus.rejected,
          )
        else
          entry,
    ]);
  }

  void dispose() => unawaited(_updates.close());
}
