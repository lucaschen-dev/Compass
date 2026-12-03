import 'package:cloud_firestore/cloud_firestore.dart';

class SupportMessage {
  const SupportMessage({
    required this.id,
    required this.subject,
    required this.body,
    this.createdAt,
  });

  final String id;
  final String subject;
  final String body;
  final DateTime? createdAt;
}

class FirebaseSupportRequests {
  const FirebaseSupportRequests(this.firestore);

  final FirebaseFirestore firestore;

  CollectionReference<Map<String, dynamic>> get _messages =>
      firestore.collection('supportRequests');

  Future<void> submit(String subject, String body) async {
    final request = _messages.doc();
    // Wait for a server commit so a failed offline send keeps the draft editable.
    await firestore.runTransaction<void>(
      (transaction) async => transaction.set(request, {
        'subject': subject,
        'body': body,
        'createdAt': FieldValue.serverTimestamp(),
      }),
      timeout: const Duration(seconds: 20),
      maxAttempts: 1,
    );
  }

  Stream<List<SupportMessage>> watchInbox() => _messages
      .orderBy('createdAt', descending: true)
      .snapshots(includeMetadataChanges: true)
      .where((snapshot) => !snapshot.metadata.isFromCache)
      .map(
        (snapshot) => [
          for (final doc in snapshot.docs)
            SupportMessage(
              id: doc.id,
              subject: doc.get('subject') as String,
              body: doc.get('body') as String,
              createdAt: (doc.get('createdAt') as Timestamp?)?.toDate(),
            ),
        ],
      );
}
