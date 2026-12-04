import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

enum ResourceCategory {
  handbook('Handbook'),
  academics('Academics'),
  campus('Campus life'),
  safety('Safety'),
  other('Other');

  const ResourceCategory(this.label);
  final String label;
}

Uri? schoolResourceLink(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      !uri.hasAuthority ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      value.trim().length > 2048) {
    return null;
  }
  return uri;
}

class SchoolResource {
  const SchoolResource({
    required this.id,
    required this.title,
    required this.summary,
    required this.category,
    required this.link,
  });

  final String? id;
  final String title, summary;
  final ResourceCategory category;
  final Uri link;

  static SchoolResource? fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    final title = data['title'];
    final summary = data['summary'];
    final url = data['url'];
    if (title is! String || summary is! String || url is! String) return null;
    final link = schoolResourceLink(url);
    if (link == null) return null;
    return SchoolResource(
      id: doc.id,
      title: title,
      summary: summary,
      category:
          ResourceCategory.values
              .where((value) => value.name == data['category'])
              .firstOrNull ??
          ResourceCategory.other,
      link: link,
    );
  }
}

class SchoolResourcesRepository {
  const SchoolResourcesRepository({
    required this.firestore,
    required this.auth,
    required this.uid,
    required this.schoolId,
  });

  final FirebaseFirestore firestore;
  final FirebaseAuth auth;
  final String uid, schoolId;

  CollectionReference<Map<String, dynamic>> get _resources =>
      firestore.collection('schools').doc(schoolId).collection('resources');

  Stream<List<SchoolResource>> watch() => _resources
      .orderBy('title')
      .snapshots()
      .map(
        (snapshot) => snapshot.docs
            .map(SchoolResource.fromDocument)
            .whereType<SchoolResource>()
            .toList(),
      );

  Future<bool> canManage() async {
    final user = auth.currentUser;
    if (user?.uid != uid || user?.email == null) return false;
    try {
      final data =
          (await firestore
                  .collection('schoolAdministration')
                  .doc(schoolId)
                  .get(const GetOptions(source: Source.server)))
              .data();
      final emails = data?['adminEmails'];
      return emails is List &&
          emails.contains(user!.email!.trim().toLowerCase());
    } on FirebaseException {
      return false;
    }
  }

  Future<void> save(SchoolResource resource) =>
      _resources.doc(resource.id).set({
        'title': resource.title,
        'summary': resource.summary,
        'category': resource.category.name,
        'url': resource.link.toString(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

  Future<void> remove(String id) => _resources.doc(id).delete();
}
