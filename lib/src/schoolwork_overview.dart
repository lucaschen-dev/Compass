part of 'schoolwork_page.dart';

class _ClassAccess {
  const _ClassAccess(this.repo, this.section);

  final SchoolworkRepository repo;
  final SchoolClass section;
  String get student => repo.uid;

  static Future<_ClassAccess?> load(
    SchoolworkRepository repo,
    SchoolClass section,
  ) async {
    final member = await repo.membership(section.id);
    return member?.role == ClassRole.student
        ? _ClassAccess(repo, section)
        : null;
  }

  Future<void> openAssignment(BuildContext context, SchoolAssignment task) =>
      _open(
        context,
        _SubmissionPage(
          repo: repo,
          section: section,
          task: task,
          student: student,
        ),
      );
}

class _ScheduledAssignment {
  const _ScheduledAssignment(this.course, this.task);

  final _ClassAccess course;
  final SchoolAssignment task;

  Future<_AssignmentState> progress() async {
    final student = course.student;
    final repo = course.repo;
    final classId = course.section.id;
    final work = await repo.submission(classId, task.id, student);
    final grade = await repo.feedback(classId, task.id, student);
    if (grade?.matches(work) == true) return _AssignmentState.graded;
    if (task.missingOnlineWork(work, DateTime.now())) {
      return _AssignmentState.missing;
    }
    return work == null ? _AssignmentState.toDo : _AssignmentState.submitted;
  }
}

enum _AssignmentState {
  toDo('To do'),
  missing('Missing · 0'),
  submitted('Submitted'),
  graded('Graded');

  const _AssignmentState(this.label);
  final String label;
}

enum _DueGroup {
  overdue('Overdue'),
  today('Due today'),
  tomorrow('Due tomorrow'),
  upcoming('Upcoming'),
  earlier('Earlier');

  const _DueGroup(this.label);
  final String label;

  static _DueGroup from(String due, DateTime date, {_AssignmentState? state}) {
    final today = academicDay(date);
    final tomorrow = academicDay(DateTime(date.year, date.month, date.day + 1));
    if (due == today) return _DueGroup.today;
    if (due == tomorrow) return _DueGroup.tomorrow;
    if (due.compareTo(today) > 0) return _DueGroup.upcoming;
    return state == _AssignmentState.toDo || state == _AssignmentState.missing
        ? _DueGroup.overdue
        : _DueGroup.earlier;
  }
}

Future<List<_ScheduledAssignment>> _loadAssignmentSchedule(
  Future<List<_ClassAccess>> access,
) async {
  final groups = await Future.wait([
    for (final course in await access)
      course.repo
          .assignments(course.section.id)
          .then(
            (tasks) => [
              for (final task in tasks) _ScheduledAssignment(course, task),
            ],
          ),
  ]);
  return groups.expand((group) => group).toList()..sort((a, b) {
    final date = a.task.due.compareTo(b.task.due);
    return date == 0 ? a.task.title.compareTo(b.task.title) : date;
  });
}

class _AcademicTabs<T> extends StatelessWidget {
  const _AcademicTabs({
    super.key,
    required this.selected,
    required this.options,
    required this.label,
    required this.onSelect,
  });

  final T selected;
  final List<T> options;
  final String Function(T) label;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final compact =
        options.length > 3 && MediaQuery.sizeOf(context).width < 480;
    return Wrap(
      spacing: compact ? 4 : 7,
      runSpacing: 4,
      children: [
        for (final option in options)
          ChoiceChip(
            label: Text(label(option)),
            selected: selected == option,
            onSelected: (_) => onSelect(option),
            showCheckmark: false,
            side: BorderSide.none,
            backgroundColor: colors.surfaceContainerLow,
            selectedColor: colors.primary.withValues(alpha: .14),
            padding: compact ? EdgeInsets.zero : null,
            labelPadding: compact
                ? const EdgeInsets.symmetric(horizontal: 8)
                : null,
            labelStyle: TextStyle(
              fontSize: compact ? 12 : null,
              color: selected == option ? colors.primary : colors.onSurface,
              fontWeight: selected == option
                  ? FontWeight.w600
                  : FontWeight.w400,
            ),
          ),
      ],
    );
  }
}

class _AcademicPanel extends StatelessWidget {
  const _AcademicPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.icon,
    required this.body,
  });

  final String title;
  final IconData icon;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _AcademicPanel(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: theme.colorScheme.primary, size: 19),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 14),
            body,
          ],
        ),
      ),
    );
  }
}

class _AssignmentCenter extends StatefulWidget {
  const _AssignmentCenter({required this.courses, required this.imported});

  final Future<List<_ClassAccess>> courses;
  final Iterable<CalendarAssignment> imported;

  @override
  State<_AssignmentCenter> createState() => _AssignmentCenterState();
}

class _AssignmentCenterState extends State<_AssignmentCenter> {
  String _query = '';
  bool _byClass = false;
  late var _assignments = _fetch();

  Future<List<({_ScheduledAssignment item, _AssignmentState progress})>>
  _fetch() async {
    final items = await _loadAssignmentSchedule(widget.courses);
    return Future.wait([
      for (final item in items)
        item.progress().then((state) => (item: item, progress: state)),
    ]);
  }

  @override
  void didUpdateWidget(covariant _AssignmentCenter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.courses != widget.courses) _assignments = _fetch();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          decoration: compassSearchDecoration(context, 'Find an assignment'),
          onChanged: (query) =>
              setState(() => _query = query.trim().toLowerCase()),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Due date')),
              ButtonSegment(value: true, label: Text('Class')),
            ],
            selected: {_byClass},
            onSelectionChanged: (selection) =>
                setState(() => _byClass = selection.single),
          ),
        ),
        const SizedBox(height: 18),
        _SchoolworkLoad(
          future: _assignments,
          onRetry: () => setState(() => _assignments = _fetch()),
          loading: const Text('Loading assignments…'),
          builder: (items) {
            final records =
                <
                    ({
                      String title,
                      String course,
                      String due,
                      _AssignmentState? progress,
                      VoidCallback open,
                    })
                  >[
                    for (final record in items)
                      (
                        title: record.item.task.title,
                        course: record.item.course.section.title,
                        due: record.item.task.due,
                        progress: record.progress,
                        open: () async {
                          await record.item.course.openAssignment(
                            context,
                            record.item.task,
                          );
                          if (mounted) setState(() => _assignments = _fetch());
                        },
                      ),
                    for (final item in widget.imported)
                      (
                        title: item.title,
                        course: item.course,
                        due: academicDay(item.due),
                        progress: null,
                        open: () => _open(
                          context,
                          Scaffold(
                            appBar: AppBar(title: const Text('Assignment')),
                            body: CampusPageColumn(
                              title: item.title,
                              children: [
                                Text(item.course),
                                const SizedBox(height: 8),
                                Text(
                                  'Due ${_formatSchoolDate(context, academicDay(item.due))}',
                                ),
                                if (item.description.isNotEmpty) ...[
                                  const SizedBox(height: 16),
                                  Text(item.description),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                  ]
                  ..sort((a, b) {
                    final dates = a.due.compareTo(b.due);
                    return dates == 0 ? a.title.compareTo(b.title) : dates;
                  });
            final groups = <String, List<Widget>>{};
            final now = DateTime.now();
            for (final record in records) {
              if (!'${record.title} ${record.course}'.toLowerCase().contains(
                _query,
              )) {
                continue;
              }
              final group = _byClass
                  ? record.course
                  : _DueGroup.from(
                      record.due,
                      now,
                      state: record.progress,
                    ).label;
              (groups[group] ??= []).add(
                _AssignmentRow(
                  title: record.title,
                  subtitle:
                      '${record.course} · ${_formatSchoolDate(context, record.due)}',
                  status: record.progress?.label,
                  onOpen: record.open,
                ),
              );
            }
            final headings = _byClass
                ? (groups.keys.toList()..sort())
                : _DueGroup.values.map((group) => group.label);
            if (groups.isEmpty) {
              return Text(
                _query.isEmpty
                    ? 'No assignments yet.'
                    : 'No matching assignments.',
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final group in headings)
                  if (groups[group] case final rows?) ...[
                    Text(group, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    _AcademicPanel(child: Column(children: rows)),
                    const SizedBox(height: 18),
                  ],
              ],
            );
          },
        ),
      ],
    );
  }
}

String _formatSchoolDate(BuildContext context, String value) {
  final date = DateTime.tryParse(value);
  return date == null
      ? value
      : MaterialLocalizations.of(context).formatShortDate(date);
}

class _AssignmentRow extends StatelessWidget {
  const _AssignmentRow({
    required this.title,
    required this.subtitle,
    required this.onOpen,
    this.status,
  });

  final String title, subtitle;
  final String? status;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ListTile(
      leading: Icon(CupertinoIcons.doc_text, color: colors.primary, size: 18),
      title: Text(title),
      subtitle: Text(subtitle),
      onTap: onOpen,
      trailing: status == null
          ? const Icon(CupertinoIcons.chevron_right, size: 15)
          : Text(
              status!,
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.primary,
              ),
            ),
    );
  }
}
