part of 'schoolwork_page.dart';

enum _ClassTab {
  bulletin('Bulletin'),
  topics('Topics'),
  assignments('Assignments');

  const _ClassTab(this.label);
  final String label;
}

class _ClassWorkspace extends StatefulWidget {
  const _ClassWorkspace({required this.access});

  final _ClassAccess access;

  @override
  State<_ClassWorkspace> createState() => _ClassWorkspaceState();
}

class _ClassWorkspaceState extends State<_ClassWorkspace> {
  _ClassTab _tab = _ClassTab.bulletin;

  Future<List<ClassMaterial>> _fetch() =>
      widget.access.repo.materials(widget.access.section.id);
  late var _materials = _fetch();

  void _refresh() => setState(() {
    _materials = _fetch();
  });

  void _read(ClassMaterial item) => _open(
    context,
    Scaffold(
      appBar: AppBar(title: Text(item.title)),
      body: ContentColumn(
        children: [
          if (item.text.isNotEmpty) SelectableText(item.text),
          if (schoolResourceLink(item.link) case final url?) ...[
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                icon: const Icon(CupertinoIcons.arrow_up_right_square),
                label: const Text('Open resource'),
                onPressed: () => appSave(context, () async {
                  if (!await launchUrl(
                    url,
                    mode: LaunchMode.externalApplication,
                  )) {
                    throw ArgumentError('Could not open this resource.');
                  }
                }),
              ),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _materialSection(
    BuildContext context,
    List<ClassMaterial> materials,
    ClassMaterialKind kind,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final items = materials.where((item) => item.kind == kind);
    final title = switch (kind) {
      ClassMaterialKind.announcement => 'Announcements',
      ClassMaterialKind.syllabus => 'Syllabus',
      ClassMaterialKind.topic => 'Topics',
    };
    final icon = switch (kind) {
      ClassMaterialKind.announcement => CupertinoIcons.bell,
      ClassMaterialKind.syllabus => CupertinoIcons.doc_text,
      ClassMaterialKind.topic => CupertinoIcons.bookmark,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: theme.textTheme.titleLarge),
        const SizedBox(height: 10),
        if (items.isEmpty)
          _AcademicPanel(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(switch (kind) {
                ClassMaterialKind.announcement => 'No announcements yet.',
                ClassMaterialKind.syllabus => 'No syllabus yet.',
                ClassMaterialKind.topic => 'No topics yet.',
              }),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, size) {
              const spacing = 12.0;
              final columns =
                  kind != ClassMaterialKind.topic || size.maxWidth < 510
                  ? 1
                  : (size.maxWidth >= 820 ? 3 : 2);
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final item in items)
                    SizedBox(
                      width:
                          (size.maxWidth - spacing * (columns - 1)) / columns,
                      child: _AcademicPanel(
                        child: ListTile(
                          leading: Icon(icon, color: colors.primary, size: 20),
                          title: Text(item.title),
                          subtitle: item.text.isEmpty
                              ? null
                              : Text(
                                  item.text,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                ),
                          trailing: const Icon(
                            CupertinoIcons.chevron_right,
                            size: 16,
                          ),
                          onTap: () => _read(item),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final access = widget.access;
    return Scaffold(
      appBar: AppBar(title: Text(access.section.title)),
      body: ContentColumn(
        maxWidth: 1060,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  access.section.term,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton(
                onPressed: () =>
                    _open(context, _CourseGradeDetails(access: access)),
                child: const Text('Grade details'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _AcademicTabs<_ClassTab>(
            key: const ValueKey('class-navigation'),
            selected: _tab,
            options: _ClassTab.values,
            label: (tab) => tab.label,
            onSelect: (tab) => setState(() => _tab = tab),
          ),
          const SizedBox(height: 20),
          if (_tab == _ClassTab.assignments)
            _AssignmentsPage(access: access)
          else
            _SchoolworkLoad(
              future: _materials,
              onRetry: _refresh,
              loading: const Text('Loading class materials…'),
              builder: (items) {
                if (_tab == _ClassTab.topics) {
                  return _materialSection(
                    context,
                    items,
                    ClassMaterialKind.topic,
                  );
                }
                final announcements = _materialSection(
                  context,
                  items,
                  ClassMaterialKind.announcement,
                );
                final syllabus = _materialSection(
                  context,
                  items,
                  ClassMaterialKind.syllabus,
                );
                return LayoutBuilder(
                  builder: (context, size) => size.maxWidth >= 670
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 3, child: announcements),
                            const SizedBox(width: 18),
                            Expanded(flex: 2, child: syllabus),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            announcements,
                            const SizedBox(height: 18),
                            syllabus,
                          ],
                        ),
                );
              },
            ),
        ],
      ),
    );
  }
}
