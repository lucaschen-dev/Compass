import 'dart:async';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_ui.dart';
import 'data/school_resources.dart';
import 'data/schoolwork.dart';
import 'school_calendar_data.dart';

part 'schoolwork_attendance.dart';
part 'schoolwork_class.dart';
part 'schoolwork_overview.dart';
part 'schoolwork_report_cards.dart';
part 'schoolwork_gradebook.dart';

class AcademicsPage extends StatefulWidget {
  const AcademicsPage({super.key, required this.repository, this.calendar});

  final SchoolworkRepository? repository;
  final ImportedSchoolCalendar? calendar;

  @override
  State<AcademicsPage> createState() => _AcademicsPageState();
}

class _AcademicsPageState extends State<AcademicsPage> {
  late var _courses = _loadCourses();
  late var _schedule = _loadAssignmentSchedule(_courses);
  StreamSubscription<void>? _access;

  @override
  void initState() {
    super.initState();
    _observe();
  }

  @override
  void didUpdateWidget(covariant AcademicsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository == widget.repository) return;
    _observe();
    _reload();
  }

  void _observe() {
    unawaited(_access?.cancel());
    final repo = widget.repository;
    _access = repo == null || repo.isDemo
        ? null
        : repo
              .watchClassAccess()
              .skip(1)
              .listen(
                (_) => setState(_reload),
                onError: (Object _) => setState(_reload),
              );
  }

  @override
  void dispose() {
    unawaited(_access?.cancel());
    super.dispose();
  }

  void _reload() {
    _courses = _loadCourses();
    _schedule = _loadAssignmentSchedule(_courses);
  }

  Future<List<_ClassAccess>> _loadCourses() async {
    final repo = widget.repository;
    if (repo == null) return const [];
    final courses = await repo.classes(office: false);
    return (await Future.wait([
      for (final course in courses) _ClassAccess.load(repo, course),
    ])).whereType<_ClassAccess>().toList();
  }

  Future<void> _openAssignments() => _open(
    context,
    Scaffold(
      appBar: AppBar(title: const Text('Assignments')),
      body: ContentColumn(
        children: [
          _AssignmentCenter(
            courses: _courses,
            imported: widget.calendar?.assignments ?? const [],
          ),
        ],
      ),
    ),
  );

  Future<void> _openAttendance() => _open(
    context,
    Scaffold(
      appBar: AppBar(title: const Text('Attendance')),
      body: _SchoolAttendance(repository: widget.repository),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = academicDay(DateTime.now());
    final now = DateTime.now();
    final tomorrow = academicDay(DateTime(now.year, now.month, now.day + 1));
    return CampusPageColumn(
      title: 'Student',
      contentWidth: 772,
      bottomPadding: 86,
      children: [
        FutureBuilder<List<_ScheduledAssignment>>(
          future: _schedule,
          builder: (context, snapshot) {
            final assignments = snapshot.data;
            final imported =
                widget.calendar?.assignments ?? const <CalendarAssignment>[];
            final dueDates = [
              for (final item in assignments ?? const <_ScheduledAssignment>[])
                item.task.due,
              for (final item in imported) academicDay(item.due),
            ];
            final dueToday = dueDates.where((due) => due == today).length;
            final dueTomorrow = dueDates.where((due) => due == tomorrow).length;
            return _StudentSchoolRow(
              title: 'Assignments',
              subtitle: assignments == null && imported.isEmpty
                  ? null
                  : '$dueToday due today · $dueTomorrow due tomorrow',
              icon: CupertinoIcons.doc_text,
              onTap: _openAssignments,
            );
          },
        ),
        const Divider(height: 1),
        _StudentSchoolRow(
          title: 'Attendance',
          icon: CupertinoIcons.check_mark_circled,
          onTap: _openAttendance,
        ),
        const SizedBox(height: 24),
        Text('Classes', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        _SchoolworkLoad(
          future: _courses,
          onRetry: () => setState(_reload),
          builder: (courses) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (courses.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Your classes will appear here.'),
                ),
              for (final (index, course) in courses.indexed) ...[
                if (index > 0) const Divider(height: 1),
                _StudentSchoolRow(
                  key: ValueKey(course.section.id),
                  title: course.section.title,
                  subtitle: course.section.term,
                  icon: CupertinoIcons.book,
                  detail: _CurrentCourseGrade(access: course),
                  onTap: () => _open(context, _ClassWorkspace(access: course)),
                ),
              ],
              for (final term in {
                for (final course in courses) course.section.term,
              })
                _TermReportCard(
                  key: ValueKey(term),
                  term: term,
                  courses: courses
                      .where((course) => course.section.term == term)
                      .toList(),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StudentSchoolRow extends StatelessWidget {
  const _StudentSchoolRow({
    super.key,
    required this.title,
    required this.icon,
    required this.onTap,
    this.subtitle,
    this.detail,
  });

  final String title;
  final IconData icon;
  final VoidCallback onTap;
  final String? subtitle;
  final Widget? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
      horizontalTitleGap: 12,
      leading: SizedBox(
        width: 28,
        child: Icon(icon, size: 21, color: theme.colorScheme.primary),
      ),
      title: Text(title, style: theme.textTheme.titleMedium),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (detail case final grade?) ...[grade, const SizedBox(width: 8)],
          Icon(
            CupertinoIcons.chevron_right,
            size: 15,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}

class _AssignmentsPage extends StatefulWidget {
  const _AssignmentsPage({required this.access});

  final _ClassAccess access;

  @override
  State<_AssignmentsPage> createState() => _AssignmentsPageState();
}

class _AssignmentsPageState extends State<_AssignmentsPage> {
  Future<List<SchoolAssignment>> _fetch() =>
      widget.access.repo.assignments(widget.access.section.id);
  late var _tasks = _fetch();

  @override
  Widget build(BuildContext context) => _SchoolworkLoad(
    future: _tasks,
    onRetry: () => setState(() => _tasks = _fetch()),
    loading: const Text('Loading assignments…'),
    builder: (tasks) => tasks.isEmpty
        ? const Text('No assignments yet.')
        : Column(
            children: [
              for (final (index, task) in tasks.indexed) ...[
                if (index > 0) const Divider(height: 1),
                _AssignmentRow(
                  title: task.title,
                  subtitle:
                      '${_assignmentDeadline(context, task)} · ${task.points} pts',
                  onOpen: () => widget.access.openAssignment(context, task),
                ),
              ],
            ],
          ),
  );
}

class _SubmissionPage extends StatefulWidget {
  const _SubmissionPage({
    required this.repo,
    required this.section,
    required this.task,
    required this.student,
  });
  final SchoolworkRepository repo;
  final SchoolClass section;
  final SchoolAssignment task;
  final String student;

  @override
  State<_SubmissionPage> createState() => _SubmissionPageState();
}

class _SubmissionPageState extends State<_SubmissionPage> {
  late var _result = _fetch();

  Future<({AssignmentSubmission? submission, AssignmentFeedback? feedback})>
  _fetch() async {
    final classId = widget.section.id;
    final taskId = widget.task.id;
    final student = widget.student;
    final submission = await widget.repo.submission(classId, taskId, student);
    final feedback = await widget.repo.feedback(classId, taskId, student);
    return (
      submission: submission,
      feedback: feedback?.matches(submission) == true ? feedback : null,
    );
  }

  void _refresh() => setState(() {
    _result = _fetch();
  });

  Future<void> _submit(AssignmentSubmission? existing) async {
    final submitted = await showDialog<bool>(
      context: context,
      builder: (context) => _SubmitWorkDialog(
        existing: existing,
        send: (text, link, name, data, keep) => widget.repo.submit(
          widget.section.id,
          widget.task.id,
          text,
          link,
          fileName: name,
          file: data,
          keepAttachment: keep,
        ),
      ),
    );
    if (submitted == true && mounted) _refresh();
  }

  Future<void> _shareAttachment(AssignmentAttachment attachment) async {
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    await appSave(context, () async {
      final data = await widget.repo.downloadAttachment(
        widget.section.id,
        widget.task.id,
        widget.student,
        attachment,
      );
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              data,
              name: attachment.name,
              mimeType: 'application/octet-stream',
            ),
          ],
          fileNameOverrides: [attachment.name],
          sharePositionOrigin: origin,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.task.title)),
    body: _SchoolworkLoad(
      future: _result,
      onRetry: _refresh,
      builder: (data) {
        final submission = data.submission;
        final feedback = data.feedback;
        final offline = widget.task.delivery == AssignmentDelivery.offline;
        final missing =
            feedback == null &&
            widget.task.missingOnlineWork(submission, DateTime.now());
        return ContentColumn(
          children: [
            Text(
              widget.task.title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 6),
            Text(
              '${_assignmentDeadline(context, widget.task)} · ${widget.task.points} pts',
            ),
            Text(widget.task.delivery.label),
            const SizedBox(height: 12),
            if (widget.task.instructions.isNotEmpty)
              Text(widget.task.instructions),
            const SizedBox(height: 24),
            Text(
              submission == null
                  ? (offline ? 'Hand in offline' : 'No submission yet.')
                  : 'Submitted',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (submission != null) ...[
              if (submission.text.isNotEmpty) SelectableText(submission.text),
              if (submission.attachment case final attachment?)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(CupertinoIcons.paperclip),
                  title: Text(attachment.name),
                  trailing: const Icon(CupertinoIcons.arrow_down_circle),
                  onTap: () => _shareAttachment(attachment),
                ),
              if (schoolResourceLink(submission.link) case final link?)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    icon: const Icon(CupertinoIcons.arrow_up_right_square),
                    label: const Text('Open submitted link'),
                    onPressed: () async {
                      if (!await launchUrl(
                            link,
                            mode: LaunchMode.externalApplication,
                          ) &&
                          context.mounted) {
                        showAppError(context, 'Could not open this link.');
                      }
                    },
                  ),
                ),
            ],
            const SizedBox(height: 16),
            if (feedback != null) ...[
              Text(
                '${schoolPoints(feedback.score)} / ${feedback.outOf}',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              if (feedback.feedback.isNotEmpty)
                SelectableText(feedback.feedback),
            ] else if (missing)
              Text(
                submission == null
                    ? 'Missing · 0 / ${widget.task.points}'
                    : 'Late submission · 0 / ${widget.task.points} pending grade',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              )
            else if (submission != null)
              const Text('Awaiting feedback'),
            const SizedBox(height: 16),
            if (!offline)
              FilledButton(
                onPressed: () => _submit(submission),
                child: Text(
                  submission == null ? 'Submit work' : 'Resubmit work',
                ),
              ),
          ],
        );
      },
    ),
  );
}

String _assignmentDeadline(BuildContext context, SchoolAssignment task) {
  final deadline = task.explicitDeadline?.toLocal();
  final day = _formatSchoolDate(
    context,
    deadline == null ? task.due : academicDay(deadline),
  );
  if (deadline == null) return 'Due $day';
  final time = MaterialLocalizations.of(context)
      .formatTimeOfDay(TimeOfDay.fromDateTime(deadline));
  return 'Due $day at $time';
}

Future<void> _open(BuildContext context, Widget page) =>
    Navigator.push<void>(context, MaterialPageRoute(builder: (_) => page));

class _SchoolworkLoad<T> extends StatelessWidget {
  const _SchoolworkLoad({
    required this.future,
    required this.builder,
    required this.onRetry,
    this.shell,
    this.loading = const Center(child: CircularProgressIndicator()),
  });
  final Future<T> future;
  final Widget Function(T) builder;
  final VoidCallback onRetry;
  final Widget Function(Widget body)? shell;
  final Widget loading;

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return shell?.call(loading) ?? loading;
      }
      if (snapshot.hasError) {
        final error = Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load class information.'),
              TextButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ),
        );
        return shell?.call(error) ?? error;
      }
      return builder(snapshot.data as T);
    },
  );
}

class _SubmitWorkDialog extends StatefulWidget {
  const _SubmitWorkDialog({required this.existing, required this.send});

  final AssignmentSubmission? existing;
  final Future<void> Function(
    String text,
    String link,
    String? name,
    Uint8List? bytes,
    bool keep,
  )
  send;

  @override
  State<_SubmitWorkDialog> createState() => _SubmitWorkDialogState();
}

class _SubmitWorkDialogState extends State<_SubmitWorkDialog> {
  late final _answer = TextEditingController(text: widget.existing?.text);
  late final _link = TextEditingController(text: widget.existing?.link);
  XFile? _file;
  bool _keep = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _answer.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    try {
      final file = await openFile();
      if (file == null) return;
      final size = await file.length();
      if (!mounted) return;
      if (size <= 0 || size > assignmentFileLimit) {
        setState(() => _error = 'Choose a file up to 3 MB.');
        return;
      }
      setState(() {
        _file = file;
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not open that file.');
    }
  }

  Future<void> _send() async {
    final answer = _answer.text.trim();
    final url = _link.text.trim();
    final link = schoolResourceLink(url);
    if (url.isNotEmpty && link == null) {
      setState(() => _error = 'Use a valid HTTPS link.');
      return;
    }
    if (answer.isEmpty &&
        url.isEmpty &&
        _file == null &&
        !(_keep && widget.existing?.attachment != null)) {
      setState(() => _error = 'Enter an answer, add a link, or upload a file.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = _file;
      if (file != null && await file.length() > assignmentFileLimit) {
        throw ArgumentError('Choose a file up to 3 MB.');
      }
      await widget.send(
        answer,
        link?.toString() ?? '',
        file?.name,
        await file?.readAsBytes(),
        _keep,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error is ArgumentError
              ? '${error.message}'
              : 'Could not submit. Your work is ready to retry.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final attachment =
        _file?.name ?? (_keep ? widget.existing?.attachment?.name : null);
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(widget.existing == null ? 'Submit work' : 'Resubmit work'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _answer,
              maxLength: 12000,
              maxLines: 5,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'Your answer',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _link,
              maxLength: 2048,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'Link to your work (HTTPS)',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            if (attachment != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(CupertinoIcons.paperclip),
                title: Text(
                  attachment,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  tooltip: 'Remove attachment',
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _file = null;
                          _keep = false;
                        }),
                  icon: const Icon(CupertinoIcons.xmark_circle),
                ),
              ),
            TextButton.icon(
              onPressed: _busy ? null : _pickFile,
              icon: const Icon(CupertinoIcons.paperclip),
              label: Text(attachment == null ? 'Upload file' : 'Replace file'),
            ),
            if (_error case final message?)
              Text(
                message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _busy ? null : _send,
            child: Text(_busy ? 'Submitting…' : 'Submit'),
          ),
        ],
      ),
    );
  }
}
