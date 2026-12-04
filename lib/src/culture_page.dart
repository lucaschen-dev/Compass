import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_ui.dart';
import 'course_catalog.dart';
import 'data/school_resources.dart';
import 'school_demo.dart';

Future<void> openFacultyDirectory(
  BuildContext context, {
  required DemoSchool school,
  required Set<String> readIds,
  required Future<void> Function(String) onToggleRead,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => _GuideSection(
      school: school,
      title: 'Faculty & classrooms',
      readIds: readIds,
      onToggleRead: onToggleRead,
    ),
  ),
);

class SchoolResourcesPage extends StatefulWidget {
  const SchoolResourcesPage({
    super.key,
    required this.school,
    required this.readIds,
    required this.onToggleRead,
    required this.onOpenCalendar,
    required this.onOpenGraduation,
    this.repository,
  });

  final DemoSchool school;
  final Set<String> readIds;
  final Future<void> Function(String) onToggleRead;
  final VoidCallback onOpenCalendar, onOpenGraduation;
  final SchoolResourcesRepository? repository;

  @override
  State<SchoolResourcesPage> createState() => _SchoolResourcesPageState();
}

class _SchoolResourcesPageState extends State<SchoolResourcesPage> {
  String _query = '';
  late final _resources = widget.repository?.watch();
  late final _canManage = widget.repository?.canManage();

  bool _matches(String title, String summary) =>
      '$title $summary'.toLowerCase().contains(_query);

  void _openSection(String title) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => _GuideSection(
        school: widget.school,
        title: title,
        readIds: widget.readIds,
        onToggleRead: widget.onToggleRead,
      ),
    ),
  );

  Future<void> _openLink(SchoolResource resource) async {
    try {
      if (await launchUrl(
        resource.link,
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // Give a user-visible error when no browser can open the link.
    }
    if (mounted) showAppError(context, 'Could not open this link.');
  }

  Future<void> _edit([SchoolResource? resource]) => showDialog<void>(
    context: context,
    builder: (_) =>
        _ResourceEditor(repository: widget.repository!, existing: resource),
  );

  Future<void> _remove(SchoolResource resource) async {
    if (!await confirmAction(
      context,
      title: 'Remove this resource?',
      action: 'Remove',
    )) {
      return;
    }
    try {
      await widget.repository!.remove(resource.id!);
    } catch (_) {
      if (mounted) showAppError(context, 'Could not remove this resource.');
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<SchoolResource>>(
    stream: _resources,
    builder: (context, snapshot) => FutureBuilder<bool>(
      future: _canManage,
      builder: (context, permission) {
        final canManage = permission.data == true;
        final theme = Theme.of(context);
        final cards = <_ResourceCard>[
          for (final link in snapshot.data ?? const <SchoolResource>[])
            if (_matches(link.title, '${link.summary} ${link.category.label}'))
              _ResourceCard(
                key: ValueKey(link.id),
                title: link.title,
                summary: link.summary,
                category: link.category,
                icon: _resourceIcon(link.category),
                onOpen: () => _openLink(link),
                external: true,
                onEdit: canManage ? () => _edit(link) : null,
                onRemove: canManage ? () => _remove(link) : null,
              ),
          if (_matches('School calendar', 'Schedules and upcoming events'))
            _ResourceCard(
              title: 'School calendar',
              summary: 'Schedules and upcoming events',
              category: ResourceCategory.campus,
              icon: CupertinoIcons.calendar,
              onOpen: widget.onOpenCalendar,
            ),
          if (_matches(
            'Graduation requirements',
            'Credits and graduation progress',
          ))
            _ResourceCard(
              title: 'Graduation requirements',
              summary: 'Credits and graduation progress',
              category: ResourceCategory.academics,
              icon: CupertinoIcons.check_mark_circled,
              onOpen: widget.onOpenGraduation,
            ),
          for (final section in [
            (
              title: 'Dress code',
              summary: 'Uniforms and what to wear',
              category: ResourceCategory.handbook,
              icon: Icons.checkroom_outlined,
            ),
            (
              title: 'Grade',
              summary: 'Guidance by grade level',
              category: ResourceCategory.academics,
              icon: CupertinoIcons.square_stack,
            ),
            (
              title: 'Faculty & classrooms',
              summary: 'Advisers and classroom locations',
              category: ResourceCategory.campus,
              icon: CupertinoIcons.building_2_fill,
            ),
            (
              title: 'Campus life',
              summary: 'School routines and student support',
              category: ResourceCategory.campus,
              icon: CupertinoIcons.person_2,
            ),
            (
              title: 'Course catalog',
              summary: 'Browse subjects and course descriptions',
              category: ResourceCategory.academics,
              icon: CupertinoIcons.book,
            ),
          ])
            if (_matches(section.title, section.summary) ||
                widget.school.guide.any(
                  (note) =>
                      _matches(note.title, note.description) &&
                      section.title ==
                          (note.category.toLowerCase().contains('dress')
                              ? 'Dress code'
                              : 'Campus life'),
                ))
              _ResourceCard(
                title: section.title,
                summary: section.summary,
                category: section.category,
                icon: section.icon,
                onOpen: () => _openSection(section.title),
              ),
        ];
        return ContentColumn(
          maxWidth: 1120,
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 84),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Resources',
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                if (canManage)
                  IconButton(
                    tooltip: 'Add resource',
                    onPressed: () => _edit(),
                    icon: const Icon(CupertinoIcons.plus),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              decoration: compassSearchDecoration(context, 'Search resources'),
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
            ),
            const SizedBox(height: 16),
            if (snapshot.hasError)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('Could not load school links.'),
              ),
            if (cards.isEmpty)
              const Text('No matching resources.')
            else
              LayoutBuilder(
                builder: (context, size) {
                  final columns = switch (size.maxWidth) {
                    >= 920 => 4,
                    >= 660 => 3,
                    >= 285 => 2,
                    _ => 1,
                  };
                  const spacing = 12.0;
                  final width =
                      (size.maxWidth - (columns - 1) * spacing) / columns;
                  return Column(
                    spacing: spacing,
                    children: [
                      for (
                        var index = 0;
                        index < cards.length;
                        index += columns
                      )
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: spacing,
                            children: [
                              for (final card
                                  in cards.skip(index).take(columns))
                                SizedBox(width: width, child: card),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
          ],
        );
      },
    ),
  );
}

IconData _resourceIcon(ResourceCategory category) => switch (category) {
  ResourceCategory.handbook => CupertinoIcons.doc_text,
  ResourceCategory.academics => CupertinoIcons.book,
  ResourceCategory.campus => CupertinoIcons.building_2_fill,
  ResourceCategory.safety => CupertinoIcons.shield,
  ResourceCategory.other => CupertinoIcons.link,
};

class _ResourceCard extends StatelessWidget {
  const _ResourceCard({
    super.key,
    required this.title,
    required this.summary,
    required this.category,
    required this.icon,
    required this.onOpen,
    this.external = false,
    this.onEdit,
    this.onRemove,
  });

  final String title, summary;
  final ResourceCategory category;
  final IconData icon;
  final VoidCallback onOpen;
  final bool external;
  final VoidCallback? onEdit, onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(17),
      side: BorderSide(color: colors.outlineVariant),
    );
    final accent = switch (category) {
      ResourceCategory.handbook => const Color(0xff93665a),
      ResourceCategory.academics => const Color(0xff6777a3),
      ResourceCategory.campus => const Color(0xff508579),
      ResourceCategory.safety => const Color(0xffa86a51),
      ResourceCategory.other => colors.primary,
    };
    return Material(
      color: colors.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: .15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, size: 21, color: colors.onSurface),
                  ),
                  const Spacer(),
                  if (onEdit != null)
                    PopupMenuButton<bool>(
                      tooltip: 'Manage $title',
                      icon: const Icon(CupertinoIcons.ellipsis, size: 18),
                      onSelected: (edit) => edit ? onEdit!() : onRemove!(),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: true, child: Text('Edit')),
                        PopupMenuItem(value: false, child: Text('Remove')),
                      ],
                    )
                  else
                    Icon(
                      external
                          ? CupertinoIcons.arrow_up_right
                          : CupertinoIcons.chevron_right,
                      size: 14,
                      color: colors.onSurfaceVariant,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(title, style: theme.textTheme.titleSmall),
              if (summary.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ResourceEditor extends StatefulWidget {
  const _ResourceEditor({required this.repository, this.existing});

  final SchoolResourcesRepository repository;
  final SchoolResource? existing;

  @override
  State<_ResourceEditor> createState() => _ResourceEditorState();
}

class _ResourceEditorState extends State<_ResourceEditor> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _summary = TextEditingController(text: widget.existing?.summary);
  late final _link = TextEditingController(
    text: widget.existing?.link.toString(),
  );
  late var _category = widget.existing?.category ?? ResourceCategory.campus;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _summary.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.save(
        SchoolResource(
          id: widget.existing?.id,
          title: _title.text.trim(),
          summary: _summary.text.trim(),
          category: _category,
          link: schoolResourceLink(_link.text)!,
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not publish this resource. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.existing == null ? 'Add resource' : 'Edit resource'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _title,
            maxLength: 90,
            enabled: !_saving,
            decoration: const InputDecoration(
              labelText: 'Title',
              counterText: '',
            ),
            validator: (value) =>
                value!.trim().isEmpty ? 'Enter a title.' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _summary,
            maxLength: 360,
            enabled: !_saving,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Description',
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<ResourceCategory>(
            initialValue: _category,
            decoration: const InputDecoration(labelText: 'Category'),
            items: [
              for (final category in ResourceCategory.values)
                DropdownMenuItem(value: category, child: Text(category.label)),
            ],
            onChanged: _saving
                ? null
                : (category) => setState(() => _category = category!),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _link,
            enabled: !_saving,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'HTTPS link'),
            validator: (value) => schoolResourceLink(value ?? '') == null
                ? 'Enter a valid HTTPS link.'
                : null,
          ),
          if (_error case final message?) ...[
            const SizedBox(height: 8),
            Text(
              message,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _saving ? null : _submit,
        child: Text(_saving ? 'Publishing…' : 'Publish'),
      ),
    ],
  );
}

class _GuideSection extends StatefulWidget {
  const _GuideSection({
    required this.school,
    required this.title,
    required this.readIds,
    required this.onToggleRead,
  });
  final DemoSchool school;
  final String title;
  final Set<String> readIds;
  final Future<void> Function(String) onToggleRead;
  @override
  State<_GuideSection> createState() => _GuideSectionState();
}

class _GuideSectionState extends State<_GuideSection> {
  @override
  Widget build(BuildContext context) {
    final dress = widget.title == 'Dress code';
    final notes = widget.school.guide.where(
      (g) => dress
          ? g.category.toLowerCase().contains('dress')
          : !g.category.toLowerCase().contains('dress'),
    );
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ContentColumn(
        children: [
          if (widget.title == 'Course catalog')
            CourseCatalog(school: widget.school, showTitle: false)
          else if (widget.title == 'Grade' && widget.school.isRegistered)
            const Text('No grade information yet.')
          else if (widget.title == 'Grade')
            for (final grade in [9, 10, 11, 12])
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('Grade $grade'),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: Text(switch (grade) {
                      9 => 'Meet your adviser, learn your campus routines, and build a balanced course schedule.',
                      10 => 'Explore electives and clubs. Check your graduation progress with your adviser.',
                      11 => 'Review your remaining requirements and plan next year’s courses.',
                      _ => 'Confirm your graduation checklist, final courses, and application deadlines with your adviser.',
                    }),
                  ),
                ],
              )
          else if (widget.title == 'Faculty & classrooms' &&
              widget.school.isRegistered)
            const Text('No faculty listed yet.')
          else if (widget.title == 'Faculty & classrooms') ...[
            Text(
              'Faculty directory',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 20),
            for (final entry in [
              (
                name: 'Morgan Lee',
                role: 'Student adviser',
                room: 'Main office',
              ),
              (name: 'Sam Rivera', role: 'Science', room: 'Room 204'),
              (
                name: 'Taylor Park',
                role: 'Arts',
                room: widget.school.id == 'alderline'
                    ? 'Art studio'
                    : 'Auditorium',
              ),
            ]) ...[
              ListTile(
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                leading: StudentAvatar(name: entry.name),
                title: Text(entry.name),
                subtitle: Text('${entry.role} · ${entry.room}'),
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: Text(entry.name),
                    content: Text(
                      '${entry.role}\n${entry.room}\n${entry.name.toLowerCase().replaceAll(' ', '.')}@${widget.school.id}.example',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Done'),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(),
            ],
          ] else if (widget.school.isRegistered && notes.isEmpty)
            const Text('No information has been added to this section yet.')
          else
            for (final note in notes) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      note.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      note.description,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 14),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () async {
                          await appSave(
                            context,
                            () => widget.onToggleRead(note.id),
                          );
                          if (mounted) setState(() {});
                        },
                        icon: Icon(
                          widget.readIds.contains(note.id)
                              ? Icons.check_circle
                              : Icons.circle_outlined,
                          size: 18,
                        ),
                        label: Text(
                          widget.readIds.contains(note.id)
                              ? 'Read'
                              : 'Mark as read',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(),
            ],
        ],
      ),
    );
  }
}
