import 'package:cloud_firestore/cloud_firestore.dart';

const anonymousPostAuthor = 'anonymous';

CollectionReference<Map<String, dynamic>> schoolPostAuthors(
  DocumentReference<Map<String, dynamic>> school,
) => school.collection('anonymousPostAuthors');

void writeSchoolPost(
  DocumentReference<Map<String, dynamic>> post,
  Map<String, dynamic> original,
  void Function(
    DocumentReference<Map<String, dynamic>> ref,
    Map<String, dynamic> data, [
    SetOptions? options,
  ])
  set, {
  bool merge = false,
}) {
  final data = Map<String, dynamic>.of(original);
  if (data['anonymous'] == true) {
    set(schoolPostAuthors(post.parent.parent!).doc(post.id), {
      'uid': data['authorId'],
      if (data['authorName'] case final String name) 'name': name,
    });
    data['authorId'] = anonymousPostAuthor;
    data.remove('authorName');
    if (merge) data['authorName'] = FieldValue.delete();
  }
  set(post, data, merge ? SetOptions(merge: true) : null);
}

Future<void> removeSchoolPost(
  FirebaseFirestore firestore,
  DocumentReference<Map<String, dynamic>> post,
) async {
  final existing = (await post.get()).data();
  if (existing == null) return;
  final author = schoolPostAuthors(post.parent.parent!).doc(post.id);
  final hasPrivateAuthor = (await author.get()).exists;
  final replies = (await post.collection('replies').get()).docs;
  for (var start = 0; start < replies.length; start += 400) {
    final batch = firestore.batch();
    for (final reply in replies.skip(start).take(400)) {
      batch.delete(reply.reference);
    }
    await batch.commit();
  }
  final batch = firestore.batch()..delete(post);
  if (hasPrivateAuthor) batch.delete(author);
  await batch.commit();
}
