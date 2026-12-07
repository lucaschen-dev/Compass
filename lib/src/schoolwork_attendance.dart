part of 'schoolwork_page.dart';

class _SchoolAttendance extends StatefulWidget {
  const _SchoolAttendance({required this.repository});

  final SchoolworkRepository? repository;

  @override
  State<_SchoolAttendance> createState() => _SchoolAttendanceState();
}

class _SchoolAttendanceState extends State<_SchoolAttendance> {
  Future<List<AttendanceDay>> _load() =>
      widget.repository?.attendanceSummary() ?? Future.value(const []);
  late var _days = _load();

  @override
  Widget build(BuildContext context) => _SchoolworkLoad(
    future: _days,
    onRetry: () => setState(() => _days = _load()),
    builder: (days) {
      if (days.isEmpty) {
        return const ContentColumn(children: [Text('No attendance recorded.')]);
      }
      final theme = Theme.of(context);
      final totals = <AttendanceStatus, int>{};
      for (final day in days) {
        totals.update(
          day.dailyMark.status,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
      }
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 32),
            itemCount: days.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) return _summary(theme, totals);
              return _historyDay(context, days[index - 1]);
            },
          ),
        ),
      );
    },
  );

  Widget _summary(ThemeData theme, Map<AttendanceStatus, int> totals) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Attendance totals', style: theme.textTheme.headlineSmall),
      const SizedBox(height: 12),
      for (final status in AttendanceStatus.values) ...[
        if (status != AttendanceStatus.values.first) const Divider(height: 1),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(status.label),
          trailing: Text(
            '${totals[status] ?? 0}',
            style: theme.textTheme.titleLarge,
          ),
        ),
      ],
      const SizedBox(height: 24),
      Text('History', style: theme.textTheme.titleLarge),
    ],
  );

  Widget _historyDay(BuildContext context, AttendanceDay day) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _formatSchoolDate(context, day.date),
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          for (final record in day.marks)
            ListTile(
              contentPadding: EdgeInsets.zero,
              minTileHeight: 44,
              title: Text(record.courseTitle ?? 'Class unavailable'),
              trailing: Text(
                record.mark.status.label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          const Divider(height: 1),
        ],
      ),
    );
  }
}
