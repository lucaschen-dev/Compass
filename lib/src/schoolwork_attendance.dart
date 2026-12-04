part of 'schoolwork_page.dart';

class _SchoolAttendance extends StatefulWidget {
  const _SchoolAttendance({required this.repository});

  final SchoolworkRepository? repository;

  @override
  State<_SchoolAttendance> createState() => _SchoolAttendanceState();
}

class _SchoolAttendanceState extends State<_SchoolAttendance> {
  Future<Map<String, AttendanceMark>> _load() =>
      widget.repository?.attendanceSummary() ?? Future.value(const {});
  late var _totals = _load();

  @override
  Widget build(BuildContext context) => _SchoolworkLoad(
    future: _totals,
    onRetry: () => setState(() => _totals = _load()),
    loading: const Center(child: CircularProgressIndicator()),
    builder: (days) {
      if (days.isEmpty) return const Text('No attendance recorded.');
      final totals = <AttendanceStatus, int>{};
      for (final mark in days.values) {
        totals.update(mark.status, (count) => count + 1, ifAbsent: () => 1);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Attendance totals',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          for (final status in AttendanceStatus.values) ...[
            if (status != AttendanceStatus.values.first)
              const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(status.label),
              trailing: Text(
                '${totals[status] ?? 0}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ],
        ],
      );
    },
  );
}
