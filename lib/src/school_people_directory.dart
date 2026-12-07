import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import 'app_ui.dart';
import 'data/friend_repository.dart';
import 'data/school_moderation.dart';
import 'school_moderation_ui.dart';

Future<void> openSchoolPeopleDirectory(
  BuildContext context, {
  required String schoolName,
  required FriendRepository repository,
  SchoolModeration? moderation,
  void Function(BuildContext, String, String)? onOpenChat,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => SchoolPeopleDirectory(
      schoolName: schoolName,
      repository: repository,
      moderation: moderation,
      onOpenChat: onOpenChat,
    ),
  ),
);

class SchoolPeopleDirectory extends StatefulWidget {
  const SchoolPeopleDirectory({
    super.key,
    required this.schoolName,
    required this.repository,
    this.moderation,
    this.onOpenChat,
  });

  final String schoolName;
  final FriendRepository repository;
  final SchoolModeration? moderation;
  final void Function(BuildContext, String, String)? onOpenChat;

  @override
  State<SchoolPeopleDirectory> createState() => _SchoolPeopleDirectoryState();
}

class _SchoolPeopleDirectoryState extends State<SchoolPeopleDirectory> {
  late var _directory = widget.repository.watchDirectory();

  @override
  void didUpdateWidget(covariant SchoolPeopleDirectory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      _directory = widget.repository.watchDirectory();
    }
  }

  Future<void> _open(SchoolDirectoryMember person) async {
    await widget.repository.startConversation(person.uid);
    if (mounted) widget.onOpenChat?.call(context, person.uid, person.name);
  }

  Future<void> _visibility(bool listed) => appSave(
    context,
    listed ? widget.repository.hideProfile : widget.repository.publishProfile,
  );

  @override
  Widget build(BuildContext context) {
    final moderation = widget.moderation;
    return ListenableBuilder(
      listenable: Listenable.merge([moderation]),
      builder: (context, _) => ContactPage(
        schoolName: widget.schoolName,
        directory: _directory,
        self: widget.repository.uid,
        onRetry: () =>
            setState(() => _directory = widget.repository.watchDirectory()),
        onMessage: _open,
        onVisibility: _visibility,
        isBlocked: moderation?.isBlocked,
        onBlocked: moderation == null
            ? null
            : () => openBlockedPeople(context, moderation),
      ),
    );
  }
}

enum _ContactGroup { faculty, student }

class ContactPage extends StatefulWidget {
  const ContactPage({
    super.key,
    required this.schoolName,
    required this.directory,
    required this.onMessage,
    this.self,
    this.onRetry,
    this.isBlocked,
    this.onBlocked,
    this.onVisibility,
  });

  final String schoolName;
  final Stream<List<SchoolDirectoryMember>> directory;
  final Future<void> Function(SchoolDirectoryMember) onMessage;
  final String? self;
  final VoidCallback? onRetry, onBlocked;
  final bool Function(String)? isBlocked;
  final Future<void> Function(bool listed)? onVisibility;

  @override
  State<ContactPage> createState() => _ContactPageState();
}

class _ContactPageState extends State<ContactPage> {
  _ContactGroup _group = _ContactGroup.student;
  String _query = '';
  String? _opening;
  bool _saving = false;
  static const _unlistedSubject = 'Subject not listed';
  static const _unlistedGrade = 'Grade not listed';

  Iterable<String> _headings(SchoolDirectoryMember person) {
    if (person.isFaculty) {
      return person.subjects.isEmpty
          ? const [_unlistedSubject]
          : person.subjects;
    }
    final grade = person.grade;
    return [
      grade != null && grade >= 9 && grade <= 12
          ? 'Grade $grade'
          : _unlistedGrade,
    ];
  }

  Map<String, List<SchoolDirectoryMember>> _sections(
    List<SchoolDirectoryMember> directory,
  ) {
    final sections = <String, List<SchoolDirectoryMember>>{};
    for (final person in directory) {
      if (person.uid == widget.self ||
          person.isFaculty != (_group == _ContactGroup.faculty) ||
          widget.isBlocked?.call(person.uid) == true) {
        continue;
      }
      for (final heading in _headings(person)) {
        if ('${person.name} $heading'.toLowerCase().contains(_query)) {
          sections.putIfAbsent(heading, () => []).add(person);
        }
      }
    }
    for (final people in sections.values) {
      people.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
    }
    if (_group == _ContactGroup.student) {
      return {
        for (final key in [
          for (var grade = 9; grade <= 12; grade++) 'Grade $grade',
          _unlistedGrade,
        ])
          key: ?sections[key],
      };
    }
    final subjects =
        sections.keys.where((key) => key != _unlistedSubject).toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return {
      for (final subject in subjects) subject: sections[subject]!,
      _unlistedSubject: ?sections[_unlistedSubject],
    };
  }

  Future<void> _open(SchoolDirectoryMember person) async {
    if (_opening != null) return;
    setState(() => _opening = person.uid);
    try {
      await widget.onMessage(person);
    } on FriendActionException catch (error) {
      if (mounted) showAppError(context, error.message);
    } catch (_) {
      if (mounted) showAppError(context, 'Could not open this conversation.');
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  Future<void> _visibility(bool listed) async {
    setState(() => _saving = true);
    try {
      await widget.onVisibility!(listed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Contact'),
        actions: [
          if (widget.onBlocked case final onBlocked?)
            IconButton(
              tooltip: 'Blocked people',
              icon: const Icon(
                CupertinoIcons.nosign,
                size: compassActionIconSize,
              ),
              onPressed: onBlocked,
            ),
        ],
      ),
      body: ContentColumn(
        maxWidth: 640,
        children: [
          Text(widget.schoolName, style: theme.textTheme.titleMedium),
          const SizedBox(height: 14),
          TextField(
            decoration: compassSearchDecoration(context, 'Search contacts'),
            onChanged: (value) =>
                setState(() => _query = value.trim().toLowerCase()),
          ),
          const SizedBox(height: 12),
          SegmentedButton<_ContactGroup>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: _ContactGroup.faculty,
                label: Text('Faculty'),
              ),
              ButtonSegment(
                value: _ContactGroup.student,
                label: Text('Student'),
              ),
            ],
            selected: {_group},
            onSelectionChanged: (selection) =>
                setState(() => _group = selection.single),
          ),
          const SizedBox(height: 18),
          StreamBuilder<List<SchoolDirectoryMember>>(
            stream: widget.directory,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Column(
                  children: [
                    const Text('Could not load Contact.'),
                    if (widget.onRetry case final retry?)
                      TextButton(
                        onPressed: retry,
                        child: const Text('Try again'),
                      ),
                  ],
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final directory = snapshot.requireData;
              final sections = _sections(directory);
              final listed = directory.any(
                (person) => person.uid == widget.self,
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (sections.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        _query.isEmpty
                            ? 'No contacts listed.'
                            : 'No matching contacts.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  for (final section in sections.entries) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 4),
                      child: Semantics(
                        header: true,
                        child: Text(
                          section.key,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                    ),
                    for (final person in section.value)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: StudentAvatar(name: person.name, radius: 19),
                        title: Text(person.name),
                        onTap: _opening == null ? () => _open(person) : null,
                        trailing: _opening == person.uid
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : IconButton(
                                tooltip: 'Message ${person.name}',
                                icon: const Icon(CupertinoIcons.chat_bubble),
                                onPressed: _opening == null
                                    ? () => _open(person)
                                    : null,
                              ),
                      ),
                  ],
                  if (widget.onVisibility != null) ...[
                    const Divider(),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Show me in Contact'),
                      subtitle: const Text(
                        'Share your name and grade with your school.',
                      ),
                      value: listed,
                      onChanged: _saving ? null : (_) => _visibility(listed),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
