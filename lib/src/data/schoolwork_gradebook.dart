part of 'schoolwork.dart';

class CourseGradeCategory {
  const CourseGradeCategory(this.id, this.name, this.weight);

  final String id, name;
  final num weight;
}

class CourseGradeEntry {
  const CourseGradeEntry(
    this.assignment,
    this.feedback, {
    this.missing = false,
  });

  final SchoolAssignment assignment;
  final AssignmentFeedback? feedback;
  final bool missing;
}

class CourseGradebook {
  CourseGradebook(this.categories, this.entries);

  final List<CourseGradeCategory> categories;
  final List<CourseGradeEntry> entries;

  num get totalWeight =>
      categories.fold<num>(0, (total, category) => total + category.weight);

  bool get weightsReady =>
      categories.isEmpty || (totalWeight - 100).abs() < .0001;

  double? categoryAverage(String id) =>
      _average(entries.where((entry) => entry.assignment.categoryId == id));

  double? get currentGrade {
    if (!weightsReady) return null;
    if (categories.isEmpty) return _average(entries);
    num weightedScore = 0, gradedWeight = 0;
    for (final category in categories) {
      final average = categoryAverage(category.id);
      if (average != null && category.weight > 0) {
        weightedScore += category.weight * average;
        gradedWeight += category.weight;
      }
    }
    return gradedWeight == 0 ? null : weightedScore / gradedWeight;
  }

  static double? _average(Iterable<CourseGradeEntry> entries) {
    num earned = 0;
    var possible = 0;
    for (final entry in entries) {
      if (entry.feedback case final grade?) {
        earned += grade.score / grade.outOf * entry.assignment.points;
        possible += entry.assignment.points;
      } else if (entry.missing) {
        possible += entry.assignment.points;
      }
    }
    return possible == 0 ? null : (earned / possible) * 100;
  }
}

String schoolPoints(num value) => value % 1 == 0
    ? value.toInt().toString()
    : value.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');

extension SchoolworkGradebook on SchoolworkRepository {
  String _gradeCategories(String classId) =>
      '${SchoolworkRepository._section(classId)}/gradeCategories';

  List<CourseGradeCategory> _parseCategories(List<_SchoolworkDocument> docs) =>
      docs
          .map(
            (doc) => CourseGradeCategory(
              doc.id,
              doc.data['name'] as String,
              doc.data['weight'] as num,
            ),
          )
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));

  Future<List<CourseGradeCategory>> gradeCategories(String classId) async =>
      _parseCategories(await _store.list(_gradeCategories(classId)));

  Stream<List<CourseGradeCategory>> watchGradeCategories(String classId) =>
      _store.watchCollection(_gradeCategories(classId)).map(_parseCategories);

  Future<void> saveGradeCategory(
    String classId, {
    required String name,
    required num weight,
    String? id,
  }) async {
    final label = name.trim();
    if (label.isEmpty || label.length > 50) {
      throw ArgumentError('Enter a category name of up to 50 characters.');
    }
    if (!weight.isFinite || weight < 0 || weight > 100) {
      throw ArgumentError('Enter a weight between 0 and 100%.');
    }
    if (isDemo &&
        !await canManage() &&
        (await membership(classId))?.role != ClassRole.teacher) {
      throw StateError(
        'Only this class’s teacher can edit its grade categories.',
      );
    }
    await _store.write({
      '${_gradeCategories(classId)}/${id ?? _store.newId()}': {
        'name': label,
        'weight': weight,
      },
    });
  }

  Stream<CourseGradebook> watchGradebook(String classId, String studentUid) =>
      Stream.multi((events) {
        List<SchoolAssignment>? tasks;
        List<CourseGradeCategory>? categories;
        final work = <String, _RecordedAssignment>{};
        final watches = <String, StreamSubscription<_RecordedAssignment>>{};
        Timer? nextDeadline;
        var closed = false;

        void publish() {
          final current = tasks;
          if (closed ||
              current == null ||
              categories == null ||
              current.any((task) => !work.containsKey(task.id))) {
            return;
          }
          nextDeadline?.cancel();
          final now = DateTime.now();
          final entries = <CourseGradeEntry>[];
          DateTime? soonest;
          for (final task in current) {
            final record = work[task.id]!;
            final grade = record.feedback;
            final missing =
                grade == null && task.missingOnlineWork(record.submission, now);
            entries.add(CourseGradeEntry(task, grade, missing: missing));
            final deadline = task.deadline;
            if (grade == null &&
                task.delivery == AssignmentDelivery.online &&
                deadline != null &&
                deadline.isAfter(now) &&
                (soonest == null || deadline.isBefore(soonest))) {
              soonest = deadline;
            }
          }
          events.add(CourseGradebook(categories!, entries));
          if (soonest != null) {
            nextDeadline = Timer(soonest.difference(now), publish);
          }
        }

        final categorySubscription = watchGradeCategories(classId)
            .listen((list) {
              categories = list;
              publish();
            }, onError: events.addError);
        final taskSubscription = _store
            .watchCollection(SchoolworkRepository._assignments(classId))
            .map(_parseAssignments)
            .listen((list) {
              tasks = list;
              final removed = watches.keys.toSet().difference({
                for (final task in list) task.id,
              });
              for (final id in removed) {
                unawaited(watches.remove(id)!.cancel());
                work.remove(id);
              }
              for (final task in list) {
                watches.putIfAbsent(
                  task.id,
                  () => _watchRecordedWork(classId, task.id, studentUid).listen(
                    (entry) {
                      work[task.id] = entry;
                      publish();
                    },
                    onError: events.addError,
                  ),
                );
              }
              publish();
            }, onError: events.addError);
        events.onCancel = () async {
          closed = true;
          nextDeadline?.cancel();
          await taskSubscription.cancel();
          await categorySubscription.cancel();
          await Future.wait(
            watches.values.map((subscription) => subscription.cancel()),
          );
        };
      });

  Stream<_RecordedAssignment> _watchRecordedWork(
    String classId,
    String taskId,
    String studentUid,
  ) => Stream.multi((events) {
    AssignmentFeedback? grade;
    AssignmentSubmission? work;
    var loadedWork = false, loadedGrade = false;
    void publish() {
      if (loadedWork && loadedGrade) {
        events.add((
          submission: work,
          feedback: grade?.matches(work) == true ? grade : null,
        ));
      }
    }

    final gradeStream = _store
        .watch(SchoolworkRepository._feedback(classId, taskId, studentUid))
        .map(_parseFeedback)
        .listen((value) {
          grade = value;
          loadedGrade = true;
          publish();
        }, onError: events.addError);
    final workStream = _store
        .watch(SchoolworkRepository._work(classId, taskId, studentUid))
        .map(_parseSubmission)
        .listen((value) {
          work = value;
          loadedWork = true;
          publish();
        }, onError: events.addError);
    events.onCancel = () async {
      await Future.wait([gradeStream.cancel(), workStream.cancel()]);
    };
  });
}

typedef _RecordedAssignment = ({
  AssignmentSubmission? submission,
  AssignmentFeedback? feedback,
});
