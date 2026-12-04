part of 'schoolwork_page.dart';

class _CurrentCourseGrade extends StatefulWidget {
  const _CurrentCourseGrade({required this.access});

  final _ClassAccess access;

  @override
  State<_CurrentCourseGrade> createState() => _CurrentCourseGradeState();
}

class _CurrentCourseGradeState extends State<_CurrentCourseGrade> {
  late final _gradebook = widget.access.repo.watchGradebook(
    widget.access.section.id,
    widget.access.student,
  );

  @override
  Widget build(BuildContext context) => StreamBuilder<CourseGradebook>(
    stream: _gradebook,
    builder: (context, snapshot) {
      final grade = snapshot.data?.currentGrade;
      return grade == null
          ? const SizedBox.shrink()
          : Text(
              '${grade.toStringAsFixed(2)}%',
              key: const ValueKey('current-course-score'),
              style: Theme.of(context).textTheme.titleMedium,
            );
    },
  );
}

class _CourseGradeDetails extends StatefulWidget {
  const _CourseGradeDetails({required this.access});

  final _ClassAccess access;

  @override
  State<_CourseGradeDetails> createState() => _CourseGradeDetailsState();
}

class _CourseGradeDetailsState extends State<_CourseGradeDetails> {
  late var _gradebook = _watch();

  Stream<CourseGradebook> _watch() => widget.access.repo.watchGradebook(
    widget.access.section.id,
    widget.access.student,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Grade details')),
    body: ContentColumn(
      maxWidth: 760,
      children: [
        Text(
          widget.access.section.title,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 14),
        StreamBuilder<CourseGradebook>(
          stream: _gradebook,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return TextButton(
                onPressed: () => setState(() => _gradebook = _watch()),
                child: const Text('Retry loading grades'),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final book = snapshot.requireData;
            final grade = book.currentGrade;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SummaryCard(
                  title: 'Current course grade',
                  icon: CupertinoIcons.chart_bar,
                  body: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        grade == null ? '—' : '${grade.toStringAsFixed(2)}%',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      Text(
                        !book.weightsReady
                            ? 'A weighted grade appears once category weights total 100%.'
                            : grade == null
                            ? 'No graded work to calculate yet.'
                            : book.categories.isEmpty
                            ? 'Based on total points for graded work.'
                            : 'Weights are applied across categories with grades.',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                for (final category in book.categories)
                  _CategoryGradeSection(
                    title: category.name,
                    detail:
                        '${schoolPoints(category.weight)}% weight'
                        ' · ${book.categoryAverage(category.id)?.toStringAsFixed(2) ?? '—'}'
                        '${book.categoryAverage(category.id) == null ? '' : '%'}',
                    entries: book.entries.where(
                      (entry) => entry.assignment.categoryId == category.id,
                    ),
                  ),
                if (book.categories.isEmpty ||
                    book.entries.any(
                      (entry) => entry.assignment.categoryId == null,
                    ))
                  _CategoryGradeSection(
                    title: book.categories.isEmpty
                        ? 'Assignments'
                        : 'Uncategorized',
                    entries: book.entries.where(
                      (entry) => entry.assignment.categoryId == null,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

class _CategoryGradeSection extends StatelessWidget {
  const _CategoryGradeSection({
    required this.title,
    required this.entries,
    this.detail,
  });

  final String title;
  final String? detail;
  final Iterable<CourseGradeEntry> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: _AcademicPanel(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              if (detail case final subtitle?)
                Text(subtitle, style: theme.textTheme.bodySmall),
              if (entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('No assignments in this category.'),
                ),
              for (final entry in entries)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(entry.assignment.title),
                  trailing: Text(
                    entry.feedback == null
                        ? (entry.missing
                              ? 'Missing · 0 / ${entry.assignment.points}'
                              : '— / ${entry.assignment.points}')
                        : '${schoolPoints(entry.feedback!.score)} / ${entry.feedback!.outOf}',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
