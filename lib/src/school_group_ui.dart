import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import 'app_ui.dart';
import 'data/friend_repository.dart';
import 'data/school_chat_groups.dart';
import 'data/school_chat_repository.dart';
import 'data/school_moderation.dart';

Future<String?> askChatGroupName(
  BuildContext context,
  String title, {
  String? name,
}) async {
  final result = await showDialog<String>(
    context: context,
    builder: (context) => _GroupForm(
      title: title,
      initialName: name,
      onSave: (name, _) async => Navigator.pop(context, name),
    ),
  );
  return result;
}

Future<SchoolChatRoom?> createSchoolChatGroup(
  BuildContext context,
  SchoolChatGroups groups,
  FriendRepository friends,
  SchoolModeration? moderation,
) => showDialog<SchoolChatRoom>(
  context: context,
  builder: (context) => _GroupForm(
    title: 'New group',
    directory: friends.watchDirectory().map(
      (members) => members
          .where(
            (person) =>
                person.uid != friends.uid &&
                moderation?.isBlocked(person.uid) != true,
          )
          .toList(),
    ),
    onSave: (name, members) async {
      final group = await groups.create(name, members);
      if (context.mounted) Navigator.pop(context, group);
    },
  ),
);

class _GroupForm extends StatefulWidget {
  const _GroupForm({
    required this.title,
    required this.onSave,
    this.initialName,
    this.directory,
  });

  final String title;
  final String? initialName;
  final Stream<List<SchoolDirectoryMember>>? directory;
  final Future<void> Function(String name, Set<String> members) onSave;

  @override
  State<_GroupForm> createState() => _GroupFormState();
}

class _GroupFormState extends State<_GroupForm> {
  late final _name = TextEditingController(text: widget.initialName);
  final _members = <String>{};
  bool _saving = false;
  String? _error;
  String _query = '';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || !communityTextAllowed(name)) {
      setState(() => _error = 'Enter a group name appropriate for school.');
      return;
    }
    if (widget.directory != null && _members.isEmpty) {
      setState(() => _error = 'Choose at least one school contact.');
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.onSave(name, _members);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save this group. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: SizedBox(
      width: 360,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _name,
            enabled: !_saving,
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Group name',
              counterText: '',
            ),
          ),
          if (widget.directory case final directory?) ...[
            const SizedBox(height: 12),
            TextField(
              decoration: compassSearchDecoration(context, 'Find someone'),
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
            ),
            const SizedBox(height: 10),
            Text('${_members.length} of 7 contacts selected'),
            SizedBox(
              height: 190,
              child: StreamBuilder<List<SchoolDirectoryMember>>(
                stream: directory,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Text('Could not load school contacts.');
                  }
                  final people = snapshot.data;
                  if (people == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final matches = people
                      .where(
                        (person) => person.name.toLowerCase().contains(_query),
                      )
                      .toList();
                  if (matches.isEmpty) {
                    return const Center(child: Text('No matching contacts.'));
                  }
                  return ListView.builder(
                    itemCount: matches.length,
                    itemBuilder: (context, index) {
                      final person = matches[index];
                      final added = _members.contains(person.uid);
                      return CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(person.name),
                        value: added,
                        onChanged: _saving || (!added && _members.length >= 7)
                            ? null
                            : (_) => setState(() {
                                if (!_members.remove(person.uid)) {
                                  _members.add(person.uid);
                                }
                              }),
                      );
                    },
                  );
                },
              ),
            ),
          ],
          if (_error case final error?)
            Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: Text(widget.directory == null ? 'Save' : 'Create'),
      ),
    ],
  );
}

class SchoolGroupNamesPage extends StatefulWidget {
  const SchoolGroupNamesPage({
    super.key,
    required this.schoolName,
    required this.groups,
  });

  final String schoolName;
  final SchoolChatGroups groups;

  @override
  State<SchoolGroupNamesPage> createState() => _SchoolGroupNamesPageState();
}

class _SchoolGroupNamesPageState extends State<SchoolGroupNamesPage> {
  late final _rooms = widget.groups.watchRooms(
    SchoolChatRoom.forSchool(widget.schoolName),
    administration: true,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('School groups')),
    body: StreamBuilder<List<SchoolChatRoom>>(
      stream: _rooms,
      builder: (context, snapshot) => ContentColumn(
        maxWidth: 580,
        children: [
          for (final room in snapshot.data ?? const <SchoolChatRoom>[])
            ListTile(
              title: Text(room.name),
              contentPadding: EdgeInsets.zero,
              trailing: const Icon(CupertinoIcons.pencil),
              onTap: () async {
                final name = await askChatGroupName(
                  context,
                  'Rename group',
                  name: room.name,
                );
                if (name != null && context.mounted) {
                  await appSave(
                    context,
                    () => widget.groups.rename(room, name),
                  );
                }
              },
            ),
        ],
      ),
    ),
  );
}
