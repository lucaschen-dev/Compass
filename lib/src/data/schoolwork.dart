import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'schoolwork_gradebook.dart';

enum ClassRole {
  teacher('Teacher'),
  student('Student'),
  guardian('Parent / guardian');

  const ClassRole(this.label);
  final String label;
}

enum AttendanceStatus {
  present('Present'),
  late('Late'),
  absent('Absent'),
  excused('Excused');

  const AttendanceStatus(this.label);
  final String label;
}

class AttendanceMark {
  const AttendanceMark(this.status, this.updatedAt);

  final AttendanceStatus status;
  final DateTime? updatedAt;

  bool follows(AttendanceMark previous) {
    final date = updatedAt;
    final other = previous.updatedAt;
    if (date != null && other != null) {
      final order = date.compareTo(other);
      if (order != 0) return order > 0;
    } else if (date != other) {
      return date != null;
    }
    int rank(AttendanceStatus status) => switch (status) {
      AttendanceStatus.absent => 3,
      AttendanceStatus.late => 2,
      AttendanceStatus.excused => 1,
      AttendanceStatus.present => 0,
    };
    return rank(status) > rank(previous.status);
  }
}

typedef CourseAttendanceMark = ({String? courseTitle, AttendanceMark mark});

class AttendanceDay {
  const AttendanceDay(this.date, this.marks);

  final String date;
  final List<CourseAttendanceMark> marks;

  AttendanceMark get dailyMark => marks
      .map((entry) => entry.mark)
      .reduce((earlier, mark) => mark.follows(earlier) ? mark : earlier);
}

enum SchoolworkRole {
  office('School office'),
  teacher('Teacher'),
  student('Student'),
  guardian('Parent');

  const SchoolworkRole(this.label);
  final String label;
}

// Demo personas use the same roles and scope as a signed-in school workspace.
typedef DemoSchoolworkView = SchoolworkRole;

String academicDay(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

class SchoolClass {
  const SchoolClass(this.id, this.title, this.term);
  final String id, title, term;
}

class ClassMember {
  const ClassMember(this.uid, this.name, this.role, {this.studentUid});
  final String uid, name;
  final ClassRole role;
  final String? studentUid;
}

enum AssignmentDelivery {
  online('Online submission'),
  offline('Hand in offline');

  const AssignmentDelivery(this.label);
  final String label;
}

class SchoolAssignment {
  const SchoolAssignment(
    this.id,
    this.title,
    this.instructions,
    this.due, {
    this.categoryId,
    this.points = 100,
    this.delivery = AssignmentDelivery.online,
    this.explicitDeadline,
  });
  final String id, title, instructions, due;
  final String? categoryId;
  final int points;
  final AssignmentDelivery delivery;
  final DateTime? explicitDeadline;

  DateTime? get deadline {
    if (explicitDeadline != null) return explicitDeadline;
    final date = DateTime.tryParse(due);
    return date == null ? null : DateTime(date.year, date.month, date.day + 1);
  }

  bool missingOnlineWork(AssignmentSubmission? submission, DateTime now) {
    final dueAt = deadline;
    if (delivery != AssignmentDelivery.online ||
        dueAt == null ||
        now.isBefore(dueAt)) {
      return false;
    }
    final received = submission?.firstSubmittedAt;
    return submission == null || (received != null && received.isAfter(dueAt));
  }
}

enum ClassMaterialKind {
  announcement('Announcement'),
  syllabus('Syllabus'),
  topic('Topic');

  const ClassMaterialKind(this.label);
  final String label;
}

class ClassMaterial {
  const ClassMaterial(this.id, this.kind, this.title, this.text, this.link);

  final String id, title, text, link;
  final ClassMaterialKind kind;
}

class AssignmentSubmission {
  const AssignmentSubmission(
    this.text,
    this.link,
    this.revision, {
    this.firstSubmittedAt,
    this.attachment,
  });
  final String text, link, revision;
  final DateTime? firstSubmittedAt;
  final AssignmentAttachment? attachment;
}

const assignmentChunkBytes = 768 * 1024;
const assignmentFileLimit = 4 * assignmentChunkBytes;

class AssignmentAttachment {
  const AssignmentAttachment(this.id, this.name, this.size);

  final String id, name;
  final int size;

  static AssignmentAttachment? fromData(Object? data) => switch (data) {
    {'id': final String id, 'name': final String name, 'size': final int size}
        when size > 0 && size <= assignmentFileLimit =>
      AssignmentAttachment(id, name, size),
    _ => null,
  };
}

class AssignmentFeedback {
  const AssignmentFeedback(
    this.score,
    this.feedback,
    this.revision, {
    this.outOf = 100,
  });
  static const withoutSubmission = 'offline';

  final num score;
  final int outOf;
  final String feedback, revision;

  bool matches(AssignmentSubmission? submission) =>
      revision == withoutSubmission || revision == submission?.revision;
}

class SchoolworkRepository {
  const SchoolworkRepository._(this._store, this.uid, this.canManage);

  factory SchoolworkRepository.firebase({
    required FirebaseFirestore firestore,
    required String schoolId,
    required String uid,
    required Future<bool> Function() canManage,
  }) => SchoolworkRepository._(
    _FirestoreSchoolwork(firestore, schoolId),
    uid,
    canManage,
  );

  factory SchoolworkRepository.demo(
    SharedPreferencesAsync prefs,
    String schoolId,
    String account,
  ) => SchoolworkRepository._(
    _DemoSchoolwork(prefs, 'compass.schoolwork.$schoolId.$account'),
    'demo-office',
    () async => true,
  );

  final _SchoolworkStore _store;
  final String uid;
  final Future<bool> Function() canManage;

  bool get isDemo => _store is _DemoSchoolwork;

  SchoolworkRepository demoView(SchoolworkRole view) => SchoolworkRepository._(
    _store,
    'demo-${view.name}',
    () async => view == SchoolworkRole.office,
  );

  static String _section(String classId) => 'classSections/$classId';
  static String _member(String classId, String uid) =>
      '${_section(classId)}/members/$uid';
  static String _access(String uid) => 'academicAccess/$uid/classes';
  static String _attendance(String classId, String day) =>
      '${_section(classId)}/attendance/$day/records';
  static String _assignments(String classId) =>
      '${_section(classId)}/assignments';
  static String _materials(String classId) => '${_section(classId)}/materials';
  static String _grade(String classId, String studentUid) =>
      '${_section(classId)}/courseGrades/$studentUid';

  String _reportCard(String term) =>
      'reportCardTerms/term-${term.replaceAll('%', '%25').replaceAll('/', '%2F')}';

  Stream<bool> watchReportCard(String term) =>
      _store.watch(_reportCard(term)).map((doc) => doc != null);

  Future<void> publishReportCard(String term) async {
    if (!await canManage()) {
      throw StateError('Only the school office can publish report cards.');
    }
    await _store.write({
      _reportCard(term): {'term': term},
    });
  }

  Future<num?> courseGrade(String classId, String studentUid) async =>
      _score(await _store.read(_grade(classId, studentUid)));

  num? _score(_SchoolworkDocument? doc) {
    final score = doc?.data['score'];
    return score is num && score >= 0 && score <= 100 ? score : null;
  }

  Stream<num?> watchCourseGrade(String classId, String studentUid) =>
      _store.watch(_grade(classId, studentUid)).map(_score);

  Future<void> publishCourseGrade(
    String classId,
    String studentUid,
    num score,
  ) async {
    if (!score.isFinite || score < 0 || score > 100) {
      throw ArgumentError('Enter a grade between 0 and 100.');
    }
    if (isDemo) {
      final member = await membership(classId);
      final student = await _store.read(_member(classId, studentUid));
      final section = await _store.read(_section(classId));
      final term = section?.data['term'] as String?;
      if (term != null &&
          !await canManage() &&
          await _store.read(_reportCard(term)) != null) {
        throw StateError('This report card has already been published.');
      }

      if (!(await canManage()) && member?.role != ClassRole.teacher ||
          student?.data['role'] != ClassRole.student.name) {
        throw StateError('You cannot grade this student.');
      }
    }
    await _store.write({
      _grade(classId, studentUid): {'score': score, 'gradedBy': uid},
    });
  }

  Stream<void> watchClassAccess() =>
      _store.watchCollection(_access(uid)).map((_) {});

  Future<List<SchoolClass>> classes({required bool office}) async {
    final items = office
        ? await _store.list('classSections')
        : (await Future.wait([
            for (final item in await _store.list(_access(uid)))
              _readAssignedClass(item.id),
          ])).whereType<_SchoolworkDocument>().toList();
    return items
        .map(
          (entry) => SchoolClass(
            entry.id,
            entry.data['title'] as String,
            entry.data['term'] as String,
          ),
        )
        .toList()
      ..sort((a, b) => a.title.compareTo(b.title));
  }

  Future<_SchoolworkDocument?> _readAssignedClass(String id) async {
    try {
      return await _store.read(_section(id));
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') return null;
      rethrow;
    }
  }

  Future<void> createClass(String title, String term, {String? subject}) =>
      _store.write({
        _section(_store.newId()): {
          'title': title,
          'term': term,
          if (subject case final label? when label.trim().isNotEmpty)
            'subject': label.trim(),
        },
      });

  ClassMember _parseMember(_SchoolworkDocument doc) => ClassMember(
    doc.id,
    doc.data['name'] as String,
    ClassRole.values.byName(doc.data['role'] as String),
    studentUid: doc.data['studentUid'] as String?,
  );

  Future<ClassMember?> membership(String classId) async {
    final entry = await _store.read(_member(classId, uid));
    return entry == null ? null : _parseMember(entry);
  }

  Future<ClassMember?> linkedStudent(String classId, String studentUid) async {
    try {
      final entry = await _store.read(_member(classId, studentUid));
      return entry?.data['role'] == ClassRole.student.name
          ? _parseMember(entry!)
          : null;
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') return null;
      rethrow;
    }
  }

  Future<List<ClassMember>> roster(String classId) async =>
      (await _store.list('${_section(classId)}/members'))
          .map(_parseMember)
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));

  Future<void> enroll(String classId, ClassMember member) async {
    final section = member.role == ClassRole.teacher
        ? (await _store.read(_section(classId)))?.data
        : null;
    final subject = section?['subject'] ?? section?['title'];
    await _store.write({
      _member(classId, member.uid): {
        'name': member.name,
        'role': member.role.name,
        'studentUid': member.studentUid,
      },
      '${_access(member.uid)}/$classId': {'classId': classId},
      'facultyAssignments/$classId:${member.uid}':
          member.role == ClassRole.teacher
          ? {
              'classId': classId,
              'uid': member.uid,
              if (subject is String) 'subject': subject,
            }
          : null,
    });
  }

  Future<void> removeMember(String classId, String memberUid) => _store.write({
    _member(classId, memberUid): null,
    '${_access(memberUid)}/$classId': null,
    'facultyAssignments/$classId:$memberUid': null,
  });

  Future<Map<String, AttendanceMark>> attendance(
    String classId,
    String day, {
    String? studentUid,
  }) async {
    final path = _attendance(classId, day);
    final records = studentUid == null
        ? await _store.list(path)
        : [?await _store.read('$path/$studentUid')];
    return {
      for (final record in records) record.id: _attendanceMark(record.data),
    };
  }

  AttendanceMark _attendanceMark(Map<String, dynamic> data) => AttendanceMark(
    AttendanceStatus.values.byName(data['status'] as String),
    switch (data['updatedAt']) {
      Timestamp timestamp => timestamp.toDate(),
      String timestamp => DateTime.tryParse(timestamp),
      _ => null,
    },
  );

  Future<List<AttendanceDay>> attendanceSummary() async {
    final records = await _store.attendanceFor(uid);
    final titles = Map.fromEntries(
      await Future.wait([
        for (final classId in records.map((record) => record.classId).toSet())
          _readAssignedClass(classId).then(
            (section) => MapEntry(classId, section?.data['title'] as String?),
          ),
      ]),
    );
    final days = <String, List<CourseAttendanceMark>>{};
    for (final record in records) {
      (days[record.day] ??= []).add((
        courseTitle: titles[record.classId],
        mark: _attendanceMark(record.data),
      ));
    }
    return [
      for (final day in days.entries)
        AttendanceDay(
          day.key,
          day.value..sort(
            (a, b) => (a.courseTitle ?? '').compareTo(b.courseTitle ?? ''),
          ),
        ),
    ]..sort((a, b) => b.date.compareTo(a.date));
  }

  Future<void> markAttendance(
    Iterable<String> classIds,
    String day,
    String studentUid,
    AttendanceStatus status,
  ) => _store.write({
    for (final classId in classIds)
      '${_attendance(classId, day)}/$studentUid': {
        'status': status.name,
        'markedBy': uid,
        if (_store case _FirestoreSchoolwork(:final schoolId))
          'attendanceScope': '$schoolId:$studentUid',
      },
  });

  static String _assignment(String classId, String taskId) =>
      '${_assignments(classId)}/$taskId';

  static String _work(String classId, String taskId, String studentUid) =>
      '${_assignment(classId, taskId)}/submissions/$studentUid';

  static String _feedback(String classId, String taskId, String studentUid) =>
      '${_assignment(classId, taskId)}/feedback/$studentUid';

  List<SchoolAssignment> _parseAssignments(List<_SchoolworkDocument> entries) =>
      entries
          .map(
            (entry) => SchoolAssignment(
              entry.id,
              entry.data['title'] as String,
              entry.data['instructions'] as String,
              entry.data['due'] as String,
              categoryId: entry.data['categoryId'] as String?,
              points: entry.data['points'] as int? ?? 100,
              delivery:
                  entry.data['delivery'] == AssignmentDelivery.offline.name
                  ? AssignmentDelivery.offline
                  : AssignmentDelivery.online,
              explicitDeadline: switch (entry.data['dueAtMillis']) {
                final int millis => DateTime.fromMillisecondsSinceEpoch(
                  millis,
                  isUtc: true,
                ),
                _ => null,
              },
            ),
          )
          .toList()
        ..sort((a, b) => a.due.compareTo(b.due));

  Future<List<SchoolAssignment>> assignments(String classId) async =>
      _parseAssignments(await _store.list(_assignments(classId)));

  Future<void> publishAssignment(
    String classId, {
    required String title,
    required String instructions,
    required String due,
    String? assignmentId,
    String? categoryId,
    int points = 100,
    AssignmentDelivery delivery = AssignmentDelivery.online,
    DateTime? deadline,
  }) async {
    if (points < 1 || points > 10000) {
      throw ArgumentError('Enter a point value between 1 and 10,000.');
    }
    await _store.write({
      _assignment(classId, assignmentId ?? _store.newId()): {
        'title': title,
        'instructions': instructions,
        'due': due,
        'categoryId': ?categoryId,
        'points': points,
        'delivery': delivery.name,
        if (deadline != null) 'dueAtMillis': deadline.millisecondsSinceEpoch,
      },
    });
  }

  Future<List<ClassMaterial>> materials(String classId) async =>
      (await _store.list(_materials(classId)))
          .map(
            (entry) => ClassMaterial(
              entry.id,
              ClassMaterialKind.values.byName(entry.data['kind'] as String),
              entry.data['title'] as String,
              entry.data['text'] as String,
              entry.data['link'] as String,
            ),
          )
          .toList()
        ..sort((a, b) => a.title.compareTo(b.title));

  Future<void> publishMaterial(
    String classId, {
    required ClassMaterialKind kind,
    required String title,
    required String text,
    required String link,
    String? materialId,
  }) => _store.write({
    '${_materials(classId)}/${materialId ?? _store.newId()}': {
      'kind': kind.name,
      'title': title,
      'text': text,
      'link': link,
    },
  });

  AssignmentSubmission? _parseSubmission(_SchoolworkDocument? doc) {
    final data = doc?.data;
    return data == null
        ? null
        : AssignmentSubmission(
            data['text'] as String,
            data['link'] as String,
            data['revision'] as String,
            attachment: AssignmentAttachment.fromData(data['attachment']),
            firstSubmittedAt: switch (data['firstSubmittedAt'] ??
                data['updatedAt']) {
              final Timestamp value => value.toDate(),
              final String value => DateTime.tryParse(value),
              _ => null,
            },
          );
  }

  AssignmentFeedback? _parseFeedback(_SchoolworkDocument? doc) {
    final data = doc?.data;
    return data == null
        ? null
        : AssignmentFeedback(
            data['score'] as num,
            data['feedback'] as String,
            data['revision'] as String,
            outOf: data['outOf'] as int? ?? 100,
          );
  }

  Future<AssignmentSubmission?> submission(
    String classId,
    String taskId,
    String studentUid,
  ) async =>
      _parseSubmission(await _store.read(_work(classId, taskId, studentUid)));

  Future<AssignmentFeedback?> feedback(
    String classId,
    String taskId,
    String studentUid,
  ) async =>
      _parseFeedback(await _store.read(_feedback(classId, taskId, studentUid)));

  Future<void> submit(
    String classId,
    String taskId,
    String text,
    String link, {
    String? fileName,
    Uint8List? file,
    bool keepAttachment = true,
  }) async {
    final task = await _store.read(_assignment(classId, taskId));
    if (task?.data['delivery'] == AssignmentDelivery.offline.name) {
      throw ArgumentError('Hand in this assignment offline.');
    }
    final path = _work(classId, taskId, uid);
    final revision = _store.newId();
    final name = fileName?.trim();
    if (file != null &&
        (file.isEmpty ||
            file.length > assignmentFileLimit ||
            name == null ||
            name.isEmpty ||
            name.length > 160 ||
            RegExp(r'[/\\\x00-\x1f]').hasMatch(name))) {
      throw ArgumentError('Choose a file up to 3 MB with a valid name.');
    }
    await _store.submitWork(
      path,
      {
        'text': text,
        'link': link,
        'revision': revision,
        if (file != null)
          'attachment': {'id': revision, 'name': name, 'size': file.length},
      },
      file: file,
      keepAttachment: keepAttachment,
    );
  }

  Future<Uint8List> downloadAttachment(
    String classId,
    String taskId,
    String studentUid,
    AssignmentAttachment file,
  ) async {
    final path = _work(classId, taskId, studentUid);
    final chunks = await Future.wait([
      for (int offset = 0; offset < file.size; offset += assignmentChunkBytes)
        _store.read(
          '$path/assignmentFiles/${file.id}-${offset ~/ assignmentChunkBytes}',
        ),
    ]);
    final result = BytesBuilder(copy: false);
    for (final chunk in chunks) {
      final data = chunk?.data['bytes'];
      if (data is Blob) {
        result.add(data.bytes);
      } else if (data is String && isDemo) {
        result.add(base64Decode(data));
      } else {
        throw StateError('This attachment is unavailable.');
      }
    }
    if (result.length != file.size) {
      throw StateError('The attachment is incomplete.');
    }
    return result.takeBytes();
  }

  Future<void> grade(
    String classId,
    String taskId,
    String studentUid,
    String revision,
    num score,
    String feedback, {
    int outOf = 100,
  }) => _store.write({
    _feedback(classId, taskId, studentUid): {
      'score': score,
      'outOf': outOf,
      'feedback': feedback,
      'revision': revision,
      'gradedBy': uid,
    },
  });
}

class _SchoolworkDocument {
  const _SchoolworkDocument(this.id, this.data);
  final String id;
  final Map<String, dynamic> data;
}

typedef _AttendanceDocument = ({
  String day,
  String classId,
  Map<String, dynamic> data,
});

abstract interface class _SchoolworkStore {
  String newId();
  Future<_SchoolworkDocument?> read(String path);
  Stream<_SchoolworkDocument?> watch(String path);
  Stream<List<_SchoolworkDocument>> watchCollection(String path);
  Future<List<_SchoolworkDocument>> list(String path);
  Future<void> write(Map<String, Map<String, dynamic>?> values);
  Future<List<_AttendanceDocument>> attendanceFor(String uid);
  Future<void> submitWork(
    String path,
    Map<String, dynamic> data, {
    Uint8List? file,
    required bool keepAttachment,
  });
}

class _FirestoreSchoolwork implements _SchoolworkStore {
  const _FirestoreSchoolwork(this.firestore, this.schoolId);
  final FirebaseFirestore firestore;
  final String schoolId;

  @override
  String newId() =>
      firestore.collection('schools/$schoolId/classSections').doc().id;

  @override
  Future<_SchoolworkDocument?> read(String path) async {
    final doc = await firestore.doc('schools/$schoolId/$path').get();
    final data = doc.data();
    return data == null ? null : _SchoolworkDocument(doc.id, data);
  }

  @override
  Stream<_SchoolworkDocument?> watch(String path) =>
      firestore.doc('schools/$schoolId/$path').snapshots().map((doc) {
        final data = doc.data();
        return data == null ? null : _SchoolworkDocument(doc.id, data);
      });

  @override
  Stream<List<_SchoolworkDocument>> watchCollection(String path) => firestore
      .collection('schools/$schoolId/$path')
      .snapshots()
      .map(
        (snapshot) => [
          for (final doc in snapshot.docs)
            _SchoolworkDocument(doc.id, doc.data()),
        ],
      );

  @override
  Future<List<_SchoolworkDocument>> list(String path) async {
    final result = await firestore.collection('schools/$schoolId/$path').get();
    return [
      for (final doc in result.docs) _SchoolworkDocument(doc.id, doc.data()),
    ];
  }

  @override
  Future<void> write(Map<String, Map<String, dynamic>?> values) async {
    final batch = firestore.batch();
    for (final entry in values.entries) {
      final ref = firestore.doc('schools/$schoolId/${entry.key}');
      final data = entry.value;
      if (data == null) {
        batch.delete(ref);
      } else {
        batch.set(ref, {...data, 'updatedAt': FieldValue.serverTimestamp()});
      }
    }
    await batch.commit();
  }

  @override
  Future<List<_AttendanceDocument>> attendanceFor(String uid) async {
    final result = await firestore
        .collectionGroup('records')
        .where('attendanceScope', isEqualTo: '$schoolId:$uid')
        .get();
    return [
      for (final doc in result.docs)
        if (doc.reference.path.split('/')
            case [
              'schools',
              final school,
              'classSections',
              final classId,
              'attendance',
              final day,
              'records',
              final student,
            ]
            when school == schoolId && student == uid)
          (day: day, classId: classId, data: doc.data()),
    ];
  }

  @override
  Future<void> submitWork(
    String path,
    Map<String, dynamic> data, {
    Uint8List? file,
    required bool keepAttachment,
  }) => firestore.runTransaction((transaction) async {
    final ref = firestore.doc('schools/$schoolId/$path');
    final existing = (await transaction.get(ref)).data();
    final prior = AssignmentAttachment.fromData(existing?['attachment']);
    final retain = keepAttachment && file == null && prior != null;
    transaction.set(ref, {
      ...data,
      if (retain) 'attachment': existing!['attachment'],
      'firstSubmittedAt':
          existing?['firstSubmittedAt'] ??
          existing?['updatedAt'] ??
          FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    final parts = ref.collection('assignmentFiles');
    if (file != null) {
      for (
        int offset = 0;
        offset < file.length;
        offset += assignmentChunkBytes
      ) {
        final end = min(offset + assignmentChunkBytes, file.length);
        transaction.set(
          parts.doc('${data['revision']}-${offset ~/ assignmentChunkBytes}'),
          {'bytes': Blob(Uint8List.sublistView(file, offset, end))},
        );
      }
    }
    if (!retain && prior != null) {
      for (
        int offset = 0;
        offset < prior.size;
        offset += assignmentChunkBytes
      ) {
        transaction.delete(
          parts.doc('${prior.id}-${offset ~/ assignmentChunkBytes}'),
        );
      }
    }
  });
}

class _DemoSchoolwork implements _SchoolworkStore {
  _DemoSchoolwork(this.prefs, this.key);
  final SharedPreferencesAsync prefs;
  final String key;
  Future<void> _saving = Future.value();
  late final _values = _load();
  final _random = Random.secure();
  final _changes = StreamController<Set<String>>.broadcast();

  Future<Map<String, dynamic>> _load() async {
    final saved = await prefs.getString(key);
    final values = saved == null
        ? _firstClass()
        : jsonDecode(saved) as Map<String, dynamic>;
    if (values['_materialsPreview'] != true) {
      for (final entry in _workspaceSamples(DateTime.now()).entries) {
        values.putIfAbsent(entry.key, () => entry.value);
      }
      values['_materialsPreview'] = true;
    }
    if (values['_gradebookPreview'] != true) {
      _addSampleGradebook(values);
      values['_gradebookPreview'] = true;
    }
    return values;
  }

  void _addSampleGradebook(Map<String, dynamic> values) {
    const design = 'classSections/demo-design';
    const sketches = '$design/assignments/demo-sketches';
    final task = values[sketches];
    if (task == null || task['points'] != null) return;
    values['$design/gradeCategories/projects'] = {
      'name': 'Projects',
      'weight': 70,
    };
    values['$design/gradeCategories/studio'] = {
      'name': 'Studio exercises',
      'weight': 30,
    };
    values[sketches] = {
      ...Map<String, dynamic>.from(task as Map),
      'points': 30,
      'categoryId': 'projects',
    };
    if (values['$sketches/submissions/demo-student'] == null) {
      values.putIfAbsent(
        '$sketches/feedback/demo-student',
        () => {
          'score': 27.5,
          'outOf': 30,
          'feedback': 'Strong visual hierarchy across the three sketches.',
          'gradedBy': 'demo-teacher',
          'revision': AssignmentFeedback.withoutSubmission,
        },
      );
    }
  }

  Map<String, dynamic> _firstClass() {
    return {
      'classSections/demo-class': {
        'title': 'Environmental Science',
        'term': 'Fall term',
      },
      'classSections/demo-class/members/demo-teacher': {
        'name': 'Taylor Morgan',
        'role': 'teacher',
      },
      'classSections/demo-class/members/demo-student': {
        'name': 'Sam Rivera',
        'role': 'student',
      },
      'classSections/demo-class/members/demo-peer': {
        'name': 'Avery Park',
        'role': 'student',
      },
      'classSections/demo-class/members/demo-guardian': {
        'name': 'Parent of Sam Rivera',
        'role': 'guardian',
        'studentUid': 'demo-student',
      },
      for (final person in [
        'demo-teacher',
        'demo-student',
        'demo-peer',
        'demo-guardian',
      ])
        'academicAccess/$person/classes/demo-class': {'classId': 'demo-class'},
      'classSections/demo-class/assignments/demo-task': {
        'title': 'Campus biodiversity journal',
        'instructions':
            'Describe three plants or animals you observed near campus.',
        'due': academicDay(DateTime.now().add(const Duration(days: 5))),
      },
    };
  }

  Map<String, dynamic> _workspaceSamples(DateTime today) {
    String day(int offset) =>
        academicDay(DateTime(today.year, today.month, today.day + offset));
    const students = {
      'demo-teacher': {'name': 'Taylor Morgan', 'role': 'teacher'},
      'demo-student': {'name': 'Sam Rivera', 'role': 'student'},
      'demo-guardian': {
        'name': 'Parent of Sam Rivera',
        'role': 'guardian',
        'studentUid': 'demo-student',
      },
    };
    const classes = {
      'demo-design': 'Studio Design',
      'demo-history': 'World History',
    };
    return {
      for (final entry in classes.entries) ...{
        'classSections/${entry.key}': {
          'title': entry.value,
          'term': 'Fall term',
        },
        for (final member in students.entries) ...{
          'classSections/${entry.key}/members/${member.key}': member.value,
          'academicAccess/${member.key}/classes/${entry.key}': {
            'classId': entry.key,
          },
        },
      },
      for (final entry in {
        'welcome': (
          kind: 'announcement',
          title: 'Field notes on Friday',
          text: 'Bring your notebook to the courtyard. We will compare observations before starting the biodiversity journal.',
        ),
        'syllabus': (
          kind: 'syllabus',
          title: 'Environmental Science syllabus',
          text: 'We study campus ecosystems through field observations, short reflections and a final habitat project.',
        ),
        'habitats': (
          kind: 'topic',
          title: 'Campus habitats',
          text: 'Compare the plants and animals found in shaded and sunny areas of campus.',
        ),
        'field-notes': (
          kind: 'topic',
          title: 'Field observation',
          text: 'Record the time, location and conditions before describing each observation.',
        ),
        'ecosystems': (
          kind: 'topic',
          title: 'Ecosystem interactions',
          text: 'Use a food web to show how organisms depend on one another.',
        ),
      }.entries)
        'classSections/demo-class/materials/${entry.key}': {
          'kind': entry.value.kind,
          'title': entry.value.title,
          'text': entry.value.text,
          'link': '',
        },
      'classSections/demo-design/assignments/demo-sketches': {
        'title': 'Three poster sketches',
        'instructions': 'Share three thumbnail sketches and explain which layout you would develop.',
        'due': day(0),
      },
      'classSections/demo-history/assignments/demo-sources': {
        'title': 'Compare two primary sources',
        'instructions': 'Describe where the sources agree and explain one difference in perspective.',
        'due': day(1),
      },
      'classSections/demo-design/attendance/${day(0)}/records/demo-student': {
        'status': 'present',
      },
    };
  }

  @override
  String newId() =>
      List.generate(20, (_) => _random.nextInt(36).toRadixString(36)).join();

  @override
  Future<_SchoolworkDocument?> read(String path) async {
    final data = (await _values)[path];
    return data == null
        ? null
        : _SchoolworkDocument(
            path.split('/').last,
            Map<String, dynamic>.from(data as Map),
          );
  }

  Stream<void> _watchChanges(bool Function(String path) matches) =>
      Stream<void>.multi((sink) {
        sink.add(null);
        final subscription = _changes.stream
            .where((paths) => paths.any(matches))
            .listen((_) => sink.add(null));
        sink.onCancel = subscription.cancel;
      });

  @override
  Stream<_SchoolworkDocument?> watch(String path) =>
      _watchChanges((changed) => changed == path).asyncMap((_) => read(path));

  @override
  Stream<List<_SchoolworkDocument>> watchCollection(String path) =>
      _watchChanges(
        (changed) =>
            changed.startsWith('$path/') &&
            !changed.substring(path.length + 1).contains('/'),
      ).asyncMap((_) => list(path));

  @override
  Future<List<_SchoolworkDocument>> list(String path) async => [
    for (final entry in (await _values).entries)
      if (entry.key.startsWith('$path/') &&
          !entry.key.substring(path.length + 1).contains('/'))
        _SchoolworkDocument(
          entry.key.split('/').last,
          Map<String, dynamic>.from(entry.value as Map),
        ),
  ];

  @override
  Future<void> write(Map<String, Map<String, dynamic>?> values) =>
      _save(values);

  @override
  Future<List<_AttendanceDocument>> attendanceFor(String uid) async => [
    for (final entry in (await _values).entries)
      if (entry.key.split('/')
          case [
            'classSections',
            final classId,
            'attendance',
            final day,
            'records',
            final student,
          ]
          when student == uid)
        (
          day: day,
          classId: classId,
          data: Map<String, dynamic>.from(entry.value as Map),
        ),
  ];

  @override
  Future<void> submitWork(
    String path,
    Map<String, dynamic> data, {
    Uint8List? file,
    required bool keepAttachment,
  }) => _save(
    {path: data},
    submissionPath: path,
    file: file,
    keepAttachment: keepAttachment,
  );

  Future<void> _save(
    Map<String, Map<String, dynamic>?> values, {
    String? submissionPath,
    Uint8List? file,
    bool keepAttachment = true,
  }) {
    final write = _saving.then((_) async {
      final stored = await _values;
      final next = Map<String, dynamic>.of(stored);
      final timestamp = DateTime.now().toUtc().toIso8601String();
      for (final entry in values.entries) {
        if (entry.value == null) {
          next.remove(entry.key);
        } else {
          final previous = stored[entry.key] as Map?;
          if (entry.key == submissionPath) {
            final prior = AssignmentAttachment.fromData(
              previous?['attachment'],
            );
            final retain = keepAttachment && file == null && prior != null;
            final parts = '${entry.key}/assignmentFiles';
            if (!retain && prior != null) {
              for (
                int offset = 0;
                offset < prior.size;
                offset += assignmentChunkBytes
              ) {
                next.remove(
                  '$parts/${prior.id}-${offset ~/ assignmentChunkBytes}',
                );
              }
            }
            if (retain) entry.value!['attachment'] = previous!['attachment'];
            if (file != null) {
              for (
                int offset = 0;
                offset < file.length;
                offset += assignmentChunkBytes
              ) {
                next['$parts/${entry.value!['revision']}-${offset ~/ assignmentChunkBytes}'] =
                    {
                      'bytes': base64Encode(
                        Uint8List.sublistView(
                          file,
                          offset,
                          min(offset + assignmentChunkBytes, file.length),
                        ),
                      ),
                    };
              }
            }
          }
          next[entry.key] = {
            ...entry.value!,
            if (entry.key == submissionPath)
              'firstSubmittedAt':
                  previous?['firstSubmittedAt'] ??
                  previous?['updatedAt'] ??
                  timestamp,
            'updatedAt': timestamp,
          };
        }
      }
      await prefs.setString(key, jsonEncode(next));
      stored
        ..clear()
        ..addAll(next);
      _changes.add(values.keys.toSet());
    });
    _saving = write.then<void>((_) {}, onError: (Object _) {});
    return write;
  }
}
