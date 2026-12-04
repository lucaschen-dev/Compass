part of 'schoolwork_page.dart';

class _TermReportCard extends StatefulWidget {
  const _TermReportCard({super.key, required this.term, required this.courses});

  final String term;
  final List<_ClassAccess> courses;

  @override
  State<_TermReportCard> createState() => _TermReportCardState();
}

class _TermReportCardState extends State<_TermReportCard> {
  late var _release = _watch();
  Future<List<({_ClassAccess course, num? score})>>? _scores;

  Stream<bool> _watch() =>
      widget.courses.first.repo.watchReportCard(widget.term);

  @override
  void didUpdateWidget(covariant _TermReportCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.courses.first.repo.uid != widget.courses.first.repo.uid) {
      _release = _watch();
      _scores = null;
    } else if (oldWidget.courses.length != widget.courses.length ||
        Iterable<int>.generate(widget.courses.length)
            .any((i) => oldWidget.courses[i] != widget.courses[i])) {
      _scores = null;
    }
  }

  Future<List<({_ClassAccess course, num? score})>> _load() => Future.wait([
    for (final course in widget.courses)
      course.repo
          .courseGrade(course.section.id, course.student)
          .then((score) => (course: course, score: score)),
  ]);

  @override
  Widget build(BuildContext context) => StreamBuilder<bool>(
    stream: _release,
    builder: (context, release) {
      if (release.data != true) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: _SummaryCard(
          title: 'Report card · ${widget.term}',
          icon: CupertinoIcons.doc_checkmark,
          body: _SchoolworkLoad(
            future: _scores ??= _load(),
            onRetry: () => setState(() => _scores = _load()),
            loading: const Text('Loading report card…'),
            builder: (results) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final row in results)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(row.course.section.title),
                      trailing: Text(
                        row.score == null
                            ? '—'
                            : '${schoolPoints(row.score!)}%',
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      );
    },
  );
}
