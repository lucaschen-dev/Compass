import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

const schoolRegistrationDefaultColor = '#244A73';
const schoolLogoMaxBytes = 256 * 1024;
const schoolCatalogueMaxBytes = 20 * 1024 * 1024;
const _catalogueChunkBytes = 512 * 1024;
const _catalogueChunksPerBatch = 6;

final _schoolDomain = RegExp(
  r'^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$',
);
final _contactAddress = RegExp(r'^[^\s@<>]+@[a-zA-Z0-9.-]+$');
final _schoolHexColor = RegExp(r'^#[A-Fa-f0-9]{6}$');

class RegisteredSchool {
  const RegisteredSchool({
    required this.id,
    required this.name,
    required this.emailDomain,
    this.location = '',
    this.color = schoolRegistrationDefaultColor,
    this.allowGoogleSignIn = false,
    this.isReviewSchool = false,
    this.logoBytes,
  });

  final String id;
  final String name;
  final String emailDomain;
  final String location;
  final String color;
  final bool allowGoogleSignIn;
  final bool isReviewSchool;
  final Uint8List? logoBytes;

  static RegisteredSchool? _parse(String id, Map<String, dynamic>? data) {
    if (data == null ||
        (data['status'] != 'approved' && data['status'] != 'review')) {
      return null;
    }
    final name = data['name'];
    final domain = data['emailDomain'];
    if (name is! String ||
        name.trim().isEmpty ||
        domain is! String ||
        domain.length > 253 ||
        !_schoolDomain.hasMatch(domain)) {
      return null;
    }
    final location = data['location'];
    final color = data['color'];
    return RegisteredSchool(
      id: id,
      name: name,
      emailDomain: domain,
      location: location is String ? location : '',
      color: color is String && _schoolHexColor.hasMatch(color)
          ? color
          : schoolRegistrationDefaultColor,
      allowGoogleSignIn: data['allowGoogleSignIn'] == true,
      isReviewSchool: data['status'] == 'review',
      logoBytes: _blobBytes(data['logo']),
    );
  }
}

abstract interface class SchoolRegistry {
  Future<List<RegisteredSchool>> listApprovedSchools();
  Future<RegisteredSchool?> getApprovedSchool(String id);
}

class FirebaseSchoolRegistry implements SchoolRegistry {
  const FirebaseSchoolRegistry({required this.firestore});

  final FirebaseFirestore firestore;

  CollectionReference<Map<String, dynamic>> get _schools =>
      firestore.collection('schoolRegistry');

  @override
  Future<List<RegisteredSchool>> listApprovedSchools() async {
    final snapshot = await _schools
        .where('status', isEqualTo: 'approved')
        .get();
    final schools = <RegisteredSchool>[
      for (final doc in snapshot.docs)
        ?RegisteredSchool._parse(doc.id, doc.data()),
    ];
    schools.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return schools;
  }

  @override
  Future<RegisteredSchool?> getApprovedSchool(String id) async {
    try {
      final doc = await _schools.doc(id).get();
      return RegisteredSchool._parse(doc.id, doc.data());
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') return null;
      rethrow;
    }
  }
}

Uint8List? _blobBytes(Object? value) =>
    value is Blob ? Uint8List.fromList(value.bytes) : null;

bool _hasPrefix(Uint8List? bytes, List<int> prefix) {
  if (bytes == null || bytes.length < prefix.length) return false;
  for (var index = 0; index < prefix.length; index++) {
    if (bytes[index] != prefix[index]) return false;
  }
  return true;
}

bool isSchoolCataloguePdf(Uint8List? bytes) =>
    _hasPrefix(bytes, const [37, 80, 68, 70, 45]); // %PDF-

String? schoolLogoMimeType(Uint8List? bytes) {
  if (_hasPrefix(bytes, const [137, 80, 78, 71, 13, 10, 26, 10])) {
    return 'image/png';
  }
  if (_hasPrefix(bytes, const [255, 216, 255])) return 'image/jpeg';
  return null;
}

enum SchoolApplicationStatus { pending, approved, rejected }

class SchoolApplicationDraft {
  const SchoolApplicationDraft({
    required this.schoolName,
    required this.applicantName,
    this.applicantRole = '',
    required this.contactEmail,
    required this.emailDomain,
    this.location = '',
    this.color = schoolRegistrationDefaultColor,
    this.contactName = '',
    this.webcalConfirmed = false,
    this.logoBytes,
    this.logoMimeType = '',
    this.catalogueBytes,
    this.catalogueName = '',
  });

  final String schoolName;
  final String applicantName;
  final String applicantRole;
  final String contactEmail;
  final String emailDomain;
  final String location;
  final String color;

  final String contactName;
  final bool webcalConfirmed;
  final Uint8List? logoBytes;
  final String logoMimeType;
  final Uint8List? catalogueBytes;
  final String catalogueName;

  Map<String, Object> _checkedData() {
    final name = schoolName.trim();
    final representative = applicantName.trim();
    final role = applicantRole.trim();
    final teacher = contactName.trim();
    final contact = contactEmail.trim().toLowerCase();
    final domain = emailDomain.trim().toLowerCase();
    final place = location.trim();
    final accent = color.trim().toUpperCase();

    if (name.length < 2 ||
        name.length > 120 ||
        representative.length < 2 ||
        representative.length > 80 ||
        teacher.length < 2 ||
        teacher.length > 80 ||
        role.length > 80 ||
        place.length > 120) {
      throw const SchoolRegistrationException(
        'Check the school name, your name, and the school contact name.',
      );
    }
    if (domain.length > 253 || !_schoolDomain.hasMatch(domain)) {
      throw const SchoolRegistrationException(
        'Enter the school email domain, such as school.edu.',
      );
    }
    if (contact.length > 254 ||
        !_contactAddress.hasMatch(contact) ||
        contact.split('@').last.toLowerCase() != domain) {
      throw const SchoolRegistrationException(
        'Enter a contact email at the school email domain.',
      );
    }
    if (!_schoolHexColor.hasMatch(accent)) {
      throw const SchoolRegistrationException('Enter a valid school color.');
    }

    if (!webcalConfirmed) {
      throw const SchoolRegistrationException(
        'Confirm that your school uses WebCal.',
      );
    }
    final logo = logoBytes;
    final mimeType = schoolLogoMimeType(logo);
    if (logo == null ||
        logo.length > schoolLogoMaxBytes ||
        mimeType == null ||
        (logoMimeType.isNotEmpty && logoMimeType != mimeType)) {
      throw const SchoolRegistrationException(
        'Choose the school logo again so Compass can resize it.',
      );
    }
    final catalogue = catalogueBytes;
    final filename = catalogueName.trim();
    if (catalogue == null ||
        catalogue.length > schoolCatalogueMaxBytes ||
        !isSchoolCataloguePdf(catalogue) ||
        filename.length < 5 ||
        filename.length > 180 ||
        !filename.toLowerCase().endsWith('.pdf') ||
        filename.codeUnits.any(
          (character) => const [47, 92, 10, 13].contains(character),
        )) {
      throw const SchoolRegistrationException(
        'Choose a valid course catalogue PDF up to 20 MB.',
      );
    }

    return {
      'schoolName': name,
      'applicantName': representative,
      'applicantRole': role,
      'contactName': teacher,
      'contactEmail': contact,
      'emailDomain': domain,
      'location': place,
      'color': accent,
      'webcalConfirmed': true,
      'logo': Blob(logo),
      'logoMimeType': mimeType,
      'catalogueName': filename,
      'catalogueBytesCount': catalogue.length,
    };
  }
}

class SchoolApplication {
  const SchoolApplication({
    this.id = '',
    required this.draft,
    required this.applicantEmail,
    required this.status,
    this.submittedAt,
    this.catalogueBytesCount = 0,
  });

  final String id;
  final SchoolApplicationDraft draft;
  final String applicantEmail;
  final SchoolApplicationStatus status;
  final DateTime? submittedAt;
  final int catalogueBytesCount;

  bool get hasRequiredAttachments =>
      schoolLogoMimeType(draft.logoBytes) != null &&
      catalogueBytesCount >= 5 &&
      catalogueBytesCount <= schoolCatalogueMaxBytes;

  factory SchoolApplication._fromData(String id, Map<String, dynamic> data) {
    final submittedAt = data['submittedAt'];
    return SchoolApplication(
      id: id,
      draft: SchoolApplicationDraft(
        schoolName: data['schoolName'] as String,
        applicantName: data['applicantName'] as String,
        applicantRole: data['applicantRole'] as String? ?? '',
        contactName: data['contactName'] as String? ?? '',
        contactEmail: data['contactEmail'] as String,
        emailDomain: data['emailDomain'] as String,
        location: data['location'] as String? ?? '',
        color: data['color'] as String? ?? schoolRegistrationDefaultColor,
        webcalConfirmed: data['webcalConfirmed'] == true,
        logoBytes: _blobBytes(data['logo']),
        logoMimeType: data['logoMimeType'] as String? ?? '',
        catalogueName: data['catalogueName'] as String? ?? '',
      ),
      applicantEmail: data['applicantEmail'] as String,
      status: switch (data['status']) {
        'approved' => SchoolApplicationStatus.approved,
        'rejected' => SchoolApplicationStatus.rejected,
        _ => SchoolApplicationStatus.pending,
      },
      submittedAt: submittedAt is Timestamp ? submittedAt.toDate() : null,
      catalogueBytesCount: data['catalogueBytesCount'] as int? ?? 0,
    );
  }
}

class SchoolApplicationAttachments {
  const SchoolApplicationAttachments({
    this.logoBytes,
    this.catalogueBytes,
    this.logoMimeType = '',
    this.catalogueName = '',
  });

  final Uint8List? logoBytes;
  final Uint8List? catalogueBytes;
  final String logoMimeType;
  final String catalogueName;
}

class SchoolAdminSettings {
  const SchoolAdminSettings({
    required this.allowGoogleSignIn,
    required this.adminEmails,
  });

  final bool allowGoogleSignIn;
  final List<String> adminEmails;
}

class SchoolRegistrationException implements Exception {
  const SchoolRegistrationException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class SchoolRegistrationRepository {
  Future<SchoolApplication?> loadMyApplication();
  Future<void> submitApplication(SchoolApplicationDraft draft);
  Future<bool> canReviewApplications();
  Future<List<SchoolApplication>> listApplications();
  Future<SchoolApplicationAttachments> loadAttachments(
    SchoolApplication application,
  );
  Future<void> approveApplication(
    SchoolApplication application, {
    required List<String> adminEmails,
    bool allowGoogleSignIn = false,
  });
  Future<void> rejectApplication(SchoolApplication application);
  Future<SchoolAdminSettings?> loadSchoolAdminSettings(String schoolId);
  Future<void> updateSchoolSignIn(
    String schoolId, {
    required bool allowGoogleSignIn,
  });
}

class FirebaseSchoolRegistrationRepository
    implements SchoolRegistrationRepository {
  const FirebaseSchoolRegistrationRepository({
    required this.firestore,
    required this.auth,
  });

  final FirebaseFirestore firestore;
  final FirebaseAuth auth;

  CollectionReference<Map<String, dynamic>> get _applications =>
      firestore.collection('schoolApplications');

  DocumentReference<Map<String, dynamic>> _application(String uid) =>
      _applications.doc(uid);

  DocumentReference<Map<String, dynamic>> _school(String schoolId) =>
      firestore.collection('schoolRegistry').doc(schoolId);

  DocumentReference<Map<String, dynamic>> _schoolAdministration(
    String schoolId,
  ) => firestore.collection('schoolAdministration').doc(schoolId);

  User _currentUser() {
    final user = auth.currentUser;
    if (user == null) {
      throw const SchoolRegistrationException('Sign in to register a school.');
    }
    return user;
  }

  @override
  Future<SchoolApplication?> loadMyApplication() async {
    final user = _currentUser();
    final doc = await _application(user.uid).get();
    final data = doc.data();
    return data == null ? null : SchoolApplication._fromData(doc.id, data);
  }

  @override
  Future<void> submitApplication(SchoolApplicationDraft draft) async {
    final user = _currentUser();
    final email = user.email;
    final token = await user.getIdTokenResult();
    final fields = draft._checkedData();
    if (email == null ||
        !user.emailVerified ||
        !['password', 'google.com'].contains(token.signInProvider) ||
        auth.currentUser?.uid != user.uid) {
      throw const SchoolRegistrationException(
        'Verify your email before submitting a school application.',
      );
    }

    final reference = _application(user.uid);
    final pdf = draft.catalogueBytes!;
    final upload = reference.collection('upload').doc('catalogue');
    final parts = reference.collection('catalogueChunks');
    final uploadId = parts.doc().id;
    final chunkCount =
        (pdf.length + _catalogueChunkBytes - 1) ~/ _catalogueChunkBytes;
    try {
      // Keep incomplete uploads out of the review queue. A retry starts a new
      // upload and replaces its numbered chunks without creating another application.
      await firestore.runTransaction((transaction) async {
        if ((await transaction.get(reference)).exists) _alreadyApplied();
        transaction.set(upload, {
          'uploadId': uploadId,
          'catalogueBytesCount': pdf.length,
          'chunkCount': chunkCount,
          'uploadedChunks': 0,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });
      for (
        var first = 0;
        first < chunkCount;
        first += _catalogueChunksPerBatch
      ) {
        final last = math.min(first + _catalogueChunksPerBatch, chunkCount);
        final batch = firestore.batch();
        batch.update(upload, {
          'uploadId': uploadId,
          'uploadedChunks': last,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        for (var index = first; index < last; index++) {
          final offset = index * _catalogueChunkBytes;
          batch.set(parts.doc('$index'), {
            'index': index,
            'bytes': Blob(
              Uint8List.sublistView(
                pdf,
                offset,
                math.min(offset + _catalogueChunkBytes, pdf.length),
              ),
            ),
            'uploadedAt': FieldValue.serverTimestamp(),
          });
        }
        await batch.commit();
      }
      await reference.set({
        ...fields,
        'applicantEmail': email,
        'status': 'pending',
        'submittedAt': FieldValue.serverTimestamp(),
        'catalogueUploadId': uploadId,
      });
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        if ((await reference.get()).exists) _alreadyApplied();
        throw const SchoolRegistrationException(
          'Could not finish uploading. Try again from this form.',
        );
      }
      rethrow;
    }
  }

  Never _alreadyApplied() => throw const SchoolRegistrationException(
    'This account already has a school registration application.',
  );

  @override
  Future<bool> canReviewApplications() async =>
      (await platformAdminAccess()).canReview;

  Future<({bool canReview, bool canReadSupport})> platformAdminAccess() async {
    const noAccess = (canReview: false, canReadSupport: false);
    final user = auth.currentUser;
    final email = user?.email?.trim().toLowerCase();
    if (user == null || email == null || !user.emailVerified) return noAccess;
    final grant = await firestore
        .collection('platformAdmins')
        .doc(user.uid)
        .get(const GetOptions(source: Source.server));
    final permissions = grant.data();
    if (auth.currentUser?.uid != user.uid || permissions?['email'] != email) {
      return noAccess;
    }
    return (
      canReview: true,
      canReadSupport: permissions?['canReadSupport'] == true,
    );
  }

  Future<List<RegisteredSchool>> listAdminSchools() async {
    final user = auth.currentUser;
    final email = user?.email?.trim().toLowerCase();
    if (user == null || email == null || !user.emailVerified) return [];
    final provider = (await user.getIdTokenResult()).signInProvider;
    if (!['password', 'google.com'].contains(provider)) return [];
    final snapshot = await firestore
        .collection('schoolRegistry')
        .where('status', isEqualTo: 'approved')
        .where('emailDomain', isEqualTo: email.split('@').last)
        .get(const GetOptions(source: Source.server));
    final schools = [
      for (final doc in snapshot.docs)
        ?RegisteredSchool._parse(doc.id, doc.data()),
    ];
    final settings = await Future.wait(
      schools.map((school) => loadSchoolAdminSettings(school.id)),
    );
    if (auth.currentUser?.uid != user.uid) return [];
    return [
      for (final (index, school) in schools.indexed)
        if (settings[index]?.adminEmails.contains(email) == true &&
            (provider != 'google.com' ||
                settings[index]?.allowGoogleSignIn == true))
          school,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  @override
  Future<List<SchoolApplication>> listApplications() async {
    final snapshot = await _applications
        .orderBy('submittedAt', descending: true)
        .get();
    return [
      for (final doc in snapshot.docs)
        SchoolApplication._fromData(doc.id, doc.data()),
    ];
  }

  @override
  Future<SchoolApplicationAttachments> loadAttachments(
    SchoolApplication application,
  ) async {
    final draft = application.draft;
    final count = application.catalogueBytesCount;
    Uint8List? pdf;
    if (count > 0) {
      if (count > schoolCatalogueMaxBytes) {
        throw const SchoolRegistrationException(
          'The catalogue PDF is too large.',
        );
      }
      final expectedChunks =
          (count + _catalogueChunkBytes - 1) ~/ _catalogueChunkBytes;
      final snapshot = await _application(application.id)
          .collection('catalogueChunks')
          .orderBy('index')
          .limit(expectedChunks)
          .get();
      if (snapshot.docs.length != expectedChunks) {
        throw const SchoolRegistrationException(
          'The catalogue PDF upload is incomplete.',
        );
      }
      pdf = Uint8List(count);
      for (final (index, doc) in snapshot.docs.indexed) {
        final data = doc.data();
        final part = _blobBytes(data['bytes']);
        final offset = index * _catalogueChunkBytes;
        if (doc.id != '$index' ||
            data['index'] != index ||
            part == null ||
            part.length != math.min(_catalogueChunkBytes, count - offset)) {
          throw const SchoolRegistrationException(
            'The catalogue PDF upload is incomplete.',
          );
        }
        pdf.setAll(offset, part);
      }
      if (!isSchoolCataloguePdf(pdf)) {
        throw const SchoolRegistrationException(
          'The catalogue file is not a PDF.',
        );
      }
    }
    return SchoolApplicationAttachments(
      catalogueBytes: pdf,
      catalogueName: draft.catalogueName,
      logoBytes: draft.logoBytes,
      logoMimeType: draft.logoMimeType,
    );
  }

  @override
  Future<void> approveApplication(
    SchoolApplication application, {
    required List<String> adminEmails,
    bool allowGoogleSignIn = false,
  }) async {
    final reviewer = _currentUser();
    if (application.status != SchoolApplicationStatus.pending ||
        !application.hasRequiredAttachments ||
        !application.draft.webcalConfirmed) {
      throw const SchoolRegistrationException(
        'The school must confirm WebCal and provide a logo and catalogue PDF before approval.',
      );
    }
    await loadAttachments(application);
    final domain = application.draft.emailDomain;
    final admins = adminEmails
        .map((email) => email.trim().toLowerCase())
        .toList();
    if (admins.isEmpty ||
        admins.length > 3 ||
        admins.toSet().length != admins.length ||
        !admins.every(
          (email) =>
              email.length <= 254 &&
              _contactAddress.hasMatch(email) &&
              email.split('@').last == domain,
        )) {
      throw const SchoolRegistrationException(
        'Enter one to three different administrator emails at the school domain.',
      );
    }

    // A reservation makes the domain unique for app approvals. This query also
    // catches schools published before reservations were introduced.
    final earlier = await firestore
        .collection('schoolRegistry')
        .where('status', isEqualTo: 'approved')
        .where('emailDomain', isEqualTo: domain)
        .limit(1)
        .get(const GetOptions(source: Source.server));
    if (earlier.docs.isNotEmpty) _alreadyRegistered();

    final reservation = firestore.collection('schoolDomains').doc(domain);
    final namePart = application.draft.schoolName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final prefix = namePart.isEmpty ? 'school' : namePart;
    final suffix = firestore
        .collection('schoolRegistry')
        .doc()
        .id
        .toLowerCase();
    final school = _school(
      '${prefix.substring(0, math.min(56, prefix.length))}-$suffix',
    );
    final applicationRef = _application(application.id);
    await firestore.runTransaction((transaction) async {
      final newest = (await transaction.get(applicationRef)).data();
      if (newest == null || newest['status'] != 'pending') {
        throw const SchoolRegistrationException(
          'This application has already been reviewed.',
        );
      }
      if ((await transaction.get(reservation)).exists) _alreadyRegistered();
      transaction.set(reservation, {
        'schoolId': school.id,
        'applicationId': application.id,
      });
      transaction.set(school, {
        'name': newest['schoolName'],
        'emailDomain': newest['emailDomain'],
        'location': newest['location'],
        'color': newest['color'],
        'status': 'approved',
        'allowGoogleSignIn': allowGoogleSignIn,
        'logo': newest['logo'],
        'logoMimeType': newest['logoMimeType'],
      });
      transaction.set(_schoolAdministration(school.id), {
        'emailDomain': domain,
        'adminEmails': admins,
      });
      transaction.update(applicationRef, {
        'status': 'approved',
        'schoolId': school.id,
        'reviewedAt': FieldValue.serverTimestamp(),
        'reviewedBy': reviewer.uid,
      });
    });
  }

  Never _alreadyRegistered() {
    throw const SchoolRegistrationException(
      'That email domain is already registered to a Compass school.',
    );
  }

  @override
  Future<void> rejectApplication(SchoolApplication application) async {
    final reviewer = _currentUser();
    final reference = _application(application.id);
    await firestore.runTransaction((transaction) async {
      final newest = (await transaction.get(reference)).data();
      if (newest == null || newest['status'] != 'pending') {
        throw const SchoolRegistrationException(
          'This application has already been reviewed.',
        );
      }
      transaction.update(reference, {
        'status': 'rejected',
        'reviewedAt': FieldValue.serverTimestamp(),
        'reviewedBy': reviewer.uid,
      });
    });
  }

  @override
  Future<SchoolAdminSettings?> loadSchoolAdminSettings(String schoolId) async {
    try {
      final admin = (await _schoolAdministration(
        schoolId,
      ).get(const GetOptions(source: Source.server))).data();
      if (admin == null) return null;
      final school = (await _school(schoolId).get()).data();
      return SchoolAdminSettings(
        allowGoogleSignIn: school?['allowGoogleSignIn'] == true,
        adminEmails: List<String>.from(admin['adminEmails'] as List),
      );
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') return null;
      rethrow;
    }
  }

  @override
  Future<void> updateSchoolSignIn(
    String schoolId, {
    required bool allowGoogleSignIn,
  }) => _school(schoolId).update({'allowGoogleSignIn': allowGoogleSignIn});
}
