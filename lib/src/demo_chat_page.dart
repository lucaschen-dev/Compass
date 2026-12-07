import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;

import 'app_ui.dart';
import 'chat_attachments.dart';
import 'chat_components.dart';
import 'chat_friend_directory.dart';
import 'chat_reply_gesture.dart';
import 'community_models.dart';
import 'data/school_chat_repository.dart'
    show SchoolChatRoom, schoolChatPhotoLimit;
import 'moderation/text_moderation.dart';
import 'school_demo.dart';
import 'school_group_ui.dart';

export 'chat_friend_directory.dart'
    show isBlockedClassmate, openDemoContactDirectory;

class DemoChatPage extends StatefulWidget {
  const DemoChatPage({
    super.key,
    required this.community,
    required this.school,
    required this.friendIds,
    required this.onAddFriend,
    this.onClose,
    this.initialConversation,
    this.onSelectConversation,
  });
  final CommunityController community;
  final DemoSchool school;
  final Set<String> friendIds;
  final Future<void> Function(String) onAddFriend;
  final VoidCallback? onClose;
  final String? initialConversation;
  final ValueChanged<String>? onSelectConversation;
  @override
  State<DemoChatPage> createState() => _DemoChatPageState();
}

class _DemoChatPageState extends State<DemoChatPage> {
  String _query = '', _filter = 'All';
  late String? _selection = widget.initialConversation;
  bool _split = false;

  List<SchoolChatRoom> get _rooms => SchoolChatRoom.forStudent(
    widget.school.name,
    widget.community.profile.grade,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final community = widget.community;
      final known = community.threads.map((thread) => thread.id).toSet();
      final missing = _rooms.where((room) => !known.contains(room.id)).toList();
      final names = {for (final room in _rooms) room.id: room.name};
      if (missing.isEmpty &&
          !community.threads.any(
            (thread) =>
                names.containsKey(thread.id) && names[thread.id] != thread.name,
          )) {
        return;
      }
      await appSave(
        context,
        () => community.change(() {
          community.threads = [
            for (final thread in community.threads)
              names.containsKey(thread.id)
                  ? thread.copyWith(name: names[thread.id])
                  : thread,
            for (final room in missing)
              ChatThread(
                id: room.id,
                name: room.name,
                members: const ['me'],
                group: true,
                messages: const [],
              ),
          ];
        }),
      );
    });
  }

  Future<void> _openContacts() => openDemoContactDirectory(
    context,
    community: widget.community,
    onMessage: (person) async {
      final chat = await openOrCreateDemoChat(
        widget.community,
        person.uid,
        person.name,
      );
      if (mounted) _open(chat);
    },
  );

  Future<void> _new() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _NewChat(c: widget.community, onOpen: _open),
  );
  void _open(ChatThread t) {
    if (_split) {
      setState(() => _selection = t.id);
      widget.onSelectConversation?.call(t.id);
    } else {
      Navigator.push(
        context,
        chatRoute((_) => ConversationPage(c: widget.community, threadId: t.id)),
      );
    }
  }

  Future<void> _actions(BuildContext anchor, ChatThread t) => showChatActions(
    anchor,
    actions: [
      if (t.ownerId == 'me')
        (
          label: 'Rename group',
          icon: CupertinoIcons.pencil,
          run: () async {
            final name = await askChatGroupName(
              context,
              'Rename group',
              name: t.name,
            );
            if (name != null && mounted) {
              await appSave(
                context,
                () => _changeThread(
                  widget.community,
                  t.id,
                  (thread) => thread.copyWith(name: name),
                ),
              );
            }
          },
        ),
      for (final action in [
        (label: t.pinned ? 'Unpin' : 'Pin', icon: CupertinoIcons.pin, value: 0),
        (
          label: t.archived ? 'Unarchive' : 'Archive',
          icon: CupertinoIcons.archivebox,
          value: 1,
        ),
        (
          label: t.muted ? 'Unmute' : 'Mute',
          icon: CupertinoIcons.bell_slash,
          value: 2,
        ),
        (
          label: t.unread > 0 ? 'Mark as read' : 'Mark as unread',
          icon: CupertinoIcons.envelope,
          value: 3,
        ),
      ])
        (
          label: action.label,
          icon: action.icon,
          run: () => appSave(
            context,
            () => _changeThread(
              widget.community,
              t.id,
              (current) => switch (action.value) {
                0 => current.copyWith(pinned: !current.pinned),
                1 => current.copyWith(archived: !current.archived),
                2 => current.copyWith(muted: !current.muted),
                _ => current.copyWith(unread: current.unread > 0 ? 0 : 1),
              },
            ),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.community,
    builder: (context, _) {
      final roomOrder = _rooms.map((room) => room.id).toList();
      final ordered =
          widget.community.threads
              .where(
                (thread) =>
                    SchoolChatRoom.roomId(thread.id) == null ||
                    roomOrder.contains(thread.id),
              )
              .toList()
            ..sort((a, b) {
              final aRoom = roomOrder.indexOf(a.id);
              final bRoom = roomOrder.indexOf(b.id);
              if (aRoom >= 0 || bRoom >= 0) {
                if (aRoom < 0) return 1;
                if (bRoom < 0) return -1;
                return aRoom.compareTo(bRoom);
              }
              if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
              final aDate = a.messages.lastOrNull?.at;
              final bDate = b.messages.lastOrNull?.at;
              if (aDate == null) {
                return bDate == null ? a.name.compareTo(b.name) : 1;
              }
              if (bDate == null) return -1;
              return bDate.compareTo(aDate);
            });
      final threads = ordered.where((thread) {
        if (_filter == 'Archived' ? !thread.archived : thread.archived) {
          return false;
        }
        if (_filter == 'Unread' && thread.unread == 0) return false;
        if (_filter == 'Groups' && !thread.group) return false;
        return _query.isEmpty ||
            thread.name.toLowerCase().contains(_query) ||
            thread.messages.any(
              (message) =>
                  !message.unsent &&
                  message.text.toLowerCase().contains(_query),
            );
      }).toList();
      final selected =
          ordered.where((thread) => thread.id == _selection).firstOrNull ??
          ordered
              .where(
                (thread) =>
                    !thread.archived &&
                    !thread.left &&
                    SchoolChatRoom.roomId(thread.id) == null,
              )
              .firstOrNull ??
          ordered
              .where((thread) => !thread.archived && !thread.left)
              .firstOrNull;
      return ChatWorkspace(
        insetTitleBar: widget.onClose != null && usesMacChatLayout,
        detail: selected == null
            ? null
            : ConversationPage(
                key: ValueKey(selected.id),
                c: widget.community,
                threadId: selected.id,
                embedded: true,
              ),
        inbox: (context, split) {
          _split = split;
          if (split) _selection = selected?.id;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ChatInboxHeader(
                split: split,
                onAddFriend: _openContacts,
                onCompose: _new,
                onClose: widget.onClose,
                onSearch: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
                filter: _filter,
                onFilter: (value) => setState(() => _filter = value),
              ),
              const Divider(),
              Expanded(
                child: threads.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(
                            _query.isEmpty && _filter == 'All'
                                ? 'Start a conversation with a sample classmate.'
                                : 'No conversations match this view.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(9, 6, 9, 16),
                        itemCount: threads.length,
                        itemBuilder: (context, index) {
                          final t = threads[index];
                          final last = t.messages.lastOrNull;
                          return ChatThreadRow(
                            key: ValueKey(t.id),
                            name: t.name,
                            group: t.group,
                            preview: t.draft.isNotEmpty
                                ? 'Draft: ${t.draft}'
                                : t.left
                                ? 'Conversation unavailable'
                                : last == null
                                ? null
                                : _demoMessagePreview(last),
                            time: last == null ? null : relativeTime(last.at),
                            selected: split && t.id == selected?.id,
                            unread: t.unread > 0,
                            pinned: t.pinned,
                            muted: t.muted,
                            onTap: () => _open(t),
                            onActions: () => _actions(context, t),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      );
    },
  );
}

Future<void> _changeThread(
  CommunityController community,
  String threadId,
  ChatThread Function(ChatThread) update,
) => community.change(() {
  community.threads = [
    for (final thread in community.threads)
      if (thread.id == threadId) update(thread) else thread,
  ];
});

Future<ChatThread> openOrCreateDemoChat(
  CommunityController community,
  String uid,
  String name,
) async {
  final existing = community.threads
      .where((thread) => !thread.group && thread.members.contains(uid))
      .firstOrNull;
  if (existing != null) return existing;

  final thread = ChatThread(
    id: 'direct-$uid',
    name: name,
    members: ['me', uid],
    messages: [],
  );
  await community.change(() {
    if (!community.threads.any((existing) => existing.id == thread.id)) {
      community.threads = [...community.threads, thread];
    }
  });
  return community.threads.firstWhere((existing) => existing.id == thread.id);
}

class _NewChat extends StatefulWidget {
  const _NewChat({required this.c, required this.onOpen});
  final CommunityController c;
  final ValueChanged<ChatThread> onOpen;
  @override
  State<_NewChat> createState() => _NewChatState();
}

class _NewChatState extends State<_NewChat> {
  String _query = '';
  bool _group = false, _busy = false;
  final _members = <String>{};
  final _name = TextEditingController();
  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create([DemoPerson? person]) async {
    if (_busy) return;
    final group = _group;
    final members = group ? _members.toList() : [person!.id];
    if (group && (_name.text.trim().isEmpty || members.length < 2)) {
      showAppError(context, 'Name the group and choose at least two people.');
      return;
    }
    if (members.any((id) => isBlockedClassmate(widget.c, id))) {
      showAppError(context, 'Remove blocked contacts before starting a chat.');
      return;
    }
    setState(() => _busy = true);
    try {
      final ChatThread thread;
      if (person != null) {
        thread = await openOrCreateDemoChat(widget.c, person.id, person.name);
      } else {
        thread = ChatThread(
          id: 'group-${widget.c.newId()}',
          name: _name.text.trim(),
          members: ['me', ...members],
          messages: [],
          group: true,
          ownerId: 'me',
        );
        await widget.c.change(
          () => widget.c.threads = [...widget.c.threads, thread],
        );
      }
      if (mounted) {
        Navigator.pop(context);
        widget.onOpen(thread);
      }
    } catch (_) {
      if (mounted) {
        showAppError(context, 'Could not create the chat.');
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MediaQuery.sizeOf(context).height * .8,
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                _group ? 'New group' : 'New chat',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const Spacer(),
              TextButton(
                onPressed: () => setState(() => _group = !_group),
                child: Text(_group ? 'Direct' : 'New group'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (_group) ...[
            TextField(
              controller: _name,
              maxLength: 60,
              decoration: const InputDecoration(hintText: 'Group name'),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            decoration: const InputDecoration(
              hintText: 'Search people',
              prefixIcon: Icon(Icons.search_rounded),
            ),
            onChanged: (v) => setState(() => _query = v.toLowerCase()),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              children: [
                for (final person in widget.c.school.classmates.where(
                  (p) =>
                      p.name.toLowerCase().contains(_query) &&
                      !isBlockedClassmate(widget.c, p.id),
                ))
                  ListTile(
                    leading: StudentAvatar(name: person.name),
                    title: Text(person.name),
                    subtitle: Text('Grade ${person.grade}'),
                    trailing: _group
                        ? Checkbox(
                            value: _members.contains(person.id),
                            onChanged: (v) => setState(
                              () => v == true
                                  ? _members.add(person.id)
                                  : _members.remove(person.id),
                            ),
                          )
                        : null,
                    onTap: () => _group
                        ? setState(
                            () => _members.contains(person.id)
                                ? _members.remove(person.id)
                                : _members.add(person.id),
                          )
                        : _create(person),
                  ),
              ],
            ),
          ),
          if (_group)
            FilledButton(
              onPressed: _busy ? null : () => _create(),
              child: const Text('Create group'),
            ),
        ],
      ),
    ),
  );
}

class ConversationPage extends StatefulWidget {
  const ConversationPage({
    super.key,
    required this.c,
    required this.threadId,
    this.embedded = false,
  });
  final CommunityController c;
  final String threadId;
  final bool embedded;
  @override
  State<ConversationPage> createState() => _ConversationPageState();
}

class _ConversationPageState extends State<ConversationPage> {
  late final _text = TextEditingController(text: thread.draft);
  final _composerFocus = FocusNode();
  final _messages = ScrollController();
  String? _replyTo, _photo, _enteringMessage;
  ChatMessage? _editing;
  ({TextEditingValue draft, String? reply, String? photo})? _beforeEdit;
  bool _busy = false, _pickingPhoto = false;
  int _sentCount = 0;
  Timer? _demoTyping;
  String? _demoTyper;
  Timer? _draft;
  ChatThread get thread =>
      widget.c.threads.firstWhere((t) => t.id == widget.threadId);

  bool get _unavailable =>
      thread.left ||
      (!thread.group &&
          thread.members.any(
            (id) => id != 'me' && isBlockedClassmate(widget.c, id),
          ));
  @override
  void initState() {
    super.initState();
    if (thread.unread > 0) {
      widget.c.patchThread(thread.id, unread: 0).catchError((_) {});
    }
  }

  @override
  void dispose() {
    if (_draft?.isActive == true) _saveDraft(_text.text);
    _demoTyping?.cancel();
    _draft?.cancel();
    _messages.dispose();
    _composerFocus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _draftChanged(String value) {
    if (_editing != null) return;
    _draft?.cancel();
    _draft = Timer(const Duration(milliseconds: 500), () {
      _saveDraft(value);
    });
  }

  void _saveDraft(String value) {
    unawaited(
      widget.c.patchThread(widget.threadId, draft: value).catchError((_) {}),
    );
  }

  Future<void> _send() async {
    final text = _text.text;
    final replyTo = _replyTo;
    final photo = _photo;
    final editing = _editing;
    final composing =
        _text.value.isComposingRangeValid && !_text.value.composing.isCollapsed;
    if (_busy ||
        _unavailable ||
        composing ||
        (text.trim().isEmpty && photo == null)) {
      return;
    }
    _draft?.cancel();
    setState(() => _busy = true);
    try {
      final blocked = await TextModeration.blockReason(text);
      if (!mounted) return;
      if (blocked != null) {
        if (editing == null) _saveDraft(text);
        showAppError(context, blocked);
        return;
      }
      if (editing != null) {
        await _modify(editing, text: text.trim());
        if (mounted) setState(_finishEdit);
        return;
      }
      final previousMessageId = thread.messages.lastOrNull?.id;
      await widget.c.send(
        thread.id,
        text: text,
        replyTo: replyTo,
        photo: photo,
      );
      if (mounted) {
        setState(() {
          final lastMessage = thread.messages.lastOrNull;
          if (lastMessage != null &&
              lastMessage.authorId == 'me' &&
              lastMessage.id != previousMessageId &&
              !MediaQuery.disableAnimationsOf(context)) {
            _enteringMessage = lastMessage.id;
          }
          _sentCount++;
          if (_text.text == text) _text.clear();
          if (_replyTo == replyTo) _replyTo = null;
          if (_photo == photo) _photo = null;
          if (!thread.group) _demoTyper = thread.name;
        });
        if (_demoTyper != null) {
          _demoTyping?.cancel();
          _demoTyping = Timer(const Duration(seconds: 3), () {
            if (mounted) setState(() => _demoTyper = null);
          });
        }
        _showLatest();
      }
    } catch (_) {
      if (mounted) {
        if (editing == null && _draft?.isActive != true) _saveDraft(_text.text);
        showAppError(context, 'Could not save this message.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_messages.hasClients || _messages.offset == 0) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _messages.jumpTo(0);
      } else {
        unawaited(
          _messages.animateTo(
            0,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
          ),
        );
      }
    });
  }

  void _startReply(ChatMessage message) {
    if (_unavailable || message.unsent || _busy) return;
    setState(() {
      if (_editing != null) _finishEdit();
      _replyTo = message.id;
    });
    _composerFocus.requestFocus();
  }

  Future<void> _modify(ChatMessage message, {String? text, String? reaction}) =>
      _changeThread(widget.c, widget.threadId, (current) {
        if (current.left) return current;
        return current.copyWith(
          messages: [
            for (final m in current.messages)
              if (m.id != message.id || m.unsent)
                m
              else if (text != null && text != m.text)
                if (m.canEdit(DateTime.now()))
                  m.copyWith(
                    text: text,
                    edited: true,
                    editHistory: [...m.editHistory, m.text],
                  )
                else
                  throw StateError('This message can no longer be edited.')
              else
                m.copyWith(reaction: reaction),
          ],
        );
      });

  void _startEdit(ChatMessage message) {
    if (_unavailable || _busy || !message.canEdit(DateTime.now())) return;
    if (_draft?.isActive == true) _saveDraft(_text.text);
    _draft?.cancel();
    setState(() {
      _beforeEdit ??= (draft: _text.value, reply: _replyTo, photo: _photo);
      _editing = message;
      _replyTo = null;
      _photo = null;
      _text.value = TextEditingValue(
        text: message.text,
        selection: TextSelection.collapsed(offset: message.text.length),
      );
    });
    _composerFocus.requestFocus();
  }

  void _finishEdit() {
    if (_beforeEdit case final saved?) {
      _text.value = saved.draft;
      _replyTo = saved.reply;
      _photo = saved.photo;
    }
    _beforeEdit = null;
    _editing = null;
  }

  Future<void> _removeMessage(ChatMessage message) async {
    if (await confirmAction(
          context,
          title: 'Delete this message for you?',
          action: 'Delete',
        ) &&
        mounted) {
      await appSave(
        context,
        () => _changeThread(
          widget.c,
          widget.threadId,
          (current) => current.copyWith(
            messages: current.messages
                .where((m) => m.id != message.id)
                .toList(),
          ),
        ),
      );
    }
  }

  Future<void> _actions(BuildContext anchor, ChatMessage message) {
    final canRespond = !message.unsent && !_unavailable;
    final now = DateTime.now();
    return showChatActions(
      anchor,
      selectedReaction: message.reaction,
      alignTrailing: message.authorId == 'me',
      onReact: canRespond
          ? (reaction) {
              unawaited(
                appSave(
                  context,
                  () => _modify(
                    message,
                    reaction: message.reaction == reaction ? '' : reaction,
                  ),
                ),
              );
            }
          : null,
      actions: [
        if (canRespond)
          (
            label: 'Reply',
            icon: CupertinoIcons.reply,
            run: () => _startReply(message),
          ),
        if (canRespond && message.canEdit(now))
          (
            label: 'Edit',
            icon: CupertinoIcons.pencil,
            run: () => _startEdit(message),
          ),
        if (canRespond && message.canUnsend(now))
          (
            label: 'Undo Send',
            icon: CupertinoIcons.arrow_uturn_left,
            run: () {
              unawaited(
                appSave(
                  context,
                  () => widget.c.retract(thread.id, message.id, DateTime.now()),
                ),
              );
            },
          ),
        if (!message.unsent && message.text.isNotEmpty)
          (
            label: 'Copy',
            icon: CupertinoIcons.doc_on_doc,
            run: () {
              unawaited(Clipboard.setData(ClipboardData(text: message.text)));
            },
          ),
        (
          label: 'Delete for me',
          icon: CupertinoIcons.trash,
          run: () => _removeMessage(message),
        ),
      ],
    );
  }

  Future<void> _info() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: StudentAvatar(name: thread.name, radius: 38)),
            const SizedBox(height: 18),
            Text(
              thread.name,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 10),
            const Text(
              'This is a sample conversation. Messages stay in your Compass '
              'account and are not delivered to classmates.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            for (final id in thread.members)
              ListTile(
                leading: StudentAvatar(name: widget.c.authorName(id)),
                title: Text(id == 'me' ? 'You' : widget.c.authorName(id)),
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.notifications_off_outlined),
              title: Text(thread.muted ? 'Unmute' : 'Mute'),
              onTap: () {
                final muted = !thread.muted;
                appSave(
                  this.context,
                  () => _changeThread(
                    widget.c,
                    widget.threadId,
                    (current) => current.copyWith(muted: muted),
                  ),
                );
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.archive_outlined),
              title: Text(thread.archived ? 'Unarchive' : 'Archive'),
              onTap: () {
                final archived = !thread.archived;
                appSave(
                  this.context,
                  () => _changeThread(
                    widget.c,
                    widget.threadId,
                    (current) => current.copyWith(archived: archived),
                  ),
                );
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.exit_to_app),
              title: Text(
                thread.group
                    ? (thread.left ? 'Group left' : 'Leave group')
                    : (thread.left ? 'Unblock' : 'Block contact'),
              ),
              onTap: thread.group && thread.left
                  ? null
                  : () async {
                      final leave = !thread.left;
                      if (!leave ||
                          await confirmAction(
                            context,
                            title: thread.group
                                ? 'Leave this group?'
                                : 'Block this contact?',
                            action: thread.group ? 'Leave' : 'Block',
                          )) {
                        if (mounted && context.mounted) {
                          await appSave(
                            this.context,
                            () => _changeThread(
                              widget.c,
                              widget.threadId,
                              (current) => current.copyWith(left: leave),
                            ),
                          );
                          if (context.mounted) Navigator.pop(context);
                        }
                      }
                    },
            ),
          ],
        ),
      ),
    ),
  );
  KeyEventResult _enter(FocusNode _, KeyEvent event) {
    final value = _text.value;
    final enter =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (!enter ||
        (value.isComposingRangeValid && !value.composing.isCollapsed)) {
      return KeyEventResult.ignored;
    }
    if (event is KeyRepeatEvent) return KeyEventResult.handled;
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (HardwareKeyboard.instance.isShiftPressed) {
      final selection = value.selection;
      final end = selection.isValid ? selection.end : value.text.length;
      final start = selection.isValid ? selection.start : end;
      final next = value.text.replaceRange(start, end, '\n');
      if (next.length <= 2000) {
        _text.value = TextEditingValue(
          text: next,
          selection: TextSelection.collapsed(offset: start + 1),
        );
        _draftChanged(next);
      }
    } else {
      unawaited(_send());
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.c,
    builder: (context, _) {
      final t = thread;
      final byId = {for (final message in t.messages) message.id: message};
      return Scaffold(
        backgroundColor: chatCanvasColor(context),
        appBar: chatAppBar(
          context,
          name: t.name,
          embedded: widget.embedded,
          onTitlePressed: _info,
          actions: [
            IconButton(
              onPressed: _info,
              tooltip: 'Conversation info',
              icon: const Icon(CupertinoIcons.info_circle),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                children: [
                  Expanded(
                    child: t.messages.isEmpty
                        ? const Center(child: Text('No messages yet.'))
                        : ListView.builder(
                            controller: _messages,
                            reverse: true,
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 9),
                            itemCount: t.messages.length,
                            findChildIndexCallback: (key) {
                              final index = t.messages.indexWhere(
                                (m) => key == ValueKey(m.id),
                              );
                              return index < 0
                                  ? null
                                  : t.messages.length - index - 1;
                            },
                            itemBuilder: (context, index) {
                              final position = t.messages.length - 1 - index;
                              final message = t.messages[position];
                              return KeyedSubtree(
                                key: ValueKey(message.id),
                                child: _messageRow(
                                  context,
                                  message,
                                  earlier: position > 0
                                      ? t.messages[position - 1]
                                      : null,
                                  later: position + 1 < t.messages.length
                                      ? t.messages[position + 1]
                                      : null,
                                  quoted: byId[message.replyTo],
                                ),
                              );
                            },
                          ),
                  ),
                  if (_unavailable)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        t.group
                            ? 'You left this demo group.'
                            : 'Contact blocked. Unblock to write a message.',
                      ),
                    )
                  else
                    _composer(byId[_replyTo]),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _messageRow(
    BuildContext context,
    ChatMessage message, {
    ChatMessage? earlier,
    ChatMessage? later,
    ChatMessage? quoted,
  }) {
    final theme = Theme.of(context);
    final own = message.authorId == 'me';
    final reaction = message.reaction ?? '';
    final showReactionBelow = !usesMacChatLayout && reaction.isNotEmpty;
    final above = _joined(earlier, message);
    final below = _joined(message, later);
    final time = message.at.toLocal();
    final l10n = MaterialLocalizations.of(context);
    final startsGroup =
        earlier == null ||
        time.difference(earlier.at).inMinutes >= 35 ||
        !DateUtils.isSameDay(time, earlier.at.toLocal());
    return Builder(
      builder: (anchor) => SwipeReply(
        onActions: () => _actions(anchor, message),
        onReply: _unavailable || message.unsent
            ? null
            : () => _startReply(message),
        child: Column(
          crossAxisAlignment: own
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            if (startsGroup)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    '${l10n.formatShortDate(time)} · ${l10n.formatTimeOfDay(TimeOfDay.fromDateTime(time))}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ),
            if (thread.group && !own && !above && !message.unsent)
              Padding(
                padding: const EdgeInsets.fromLTRB(7, 3, 7, 3),
                child: Text(
                  widget.c.authorName(message.authorId),
                  style: theme.textTheme.bodySmall,
                ),
              ),
            chatMessageChange(
              context,
              own: own,
              unsent: message.unsent,
              onSendAnimationEnd:
                  message.id == _enteringMessage && !message.unsent
                  ? () {
                      if (_enteringMessage == message.id) {
                        _enteringMessage = null;
                      }
                    }
                  : null,
              child: message.unsent
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Message unsent',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    )
                  : ChatBubble(
                      own: own,
                      reactions: [if (reaction.isNotEmpty) reaction],
                      quote: message.replyTo == null
                          ? null
                          : ChatQuote(
                              name: quoted == null
                                  ? 'Reply'
                                  : widget.c.authorName(quoted.authorId),
                              text: quoted == null
                                  ? 'Earlier message'
                                  : _demoMessagePreview(quoted),
                            ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (message.photo case final photo?)
                            ChatPhoto(data: photo),
                          if (message.text.isNotEmpty)
                            Text(
                              message.text,
                              style: chatMessageStyle(context, own),
                            ),
                        ],
                      ),
                    ),
            ),
            if (showReactionBelow || message.edited)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showReactionBelow)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(reaction, style: theme.textTheme.bodySmall),
                    ),
                  if (message.editHistory.isNotEmpty)
                    TextButton(
                      onPressed: () =>
                          showChatEditHistory(context, message.editHistory),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text('Edited'),
                    )
                  else if (message.edited)
                    Text('Edited', style: theme.textTheme.bodySmall),
                ],
              ),
            SizedBox(height: below ? 3 : 10),
          ],
        ),
      ),
    );
  }

  Widget _composer(ChatMessage? reply) => Column(
    children: [
      chatTypingNotice(context, [?(_demoTyper)]),
      const Divider(),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
        child: Column(
          children: [
            AnimatedSize(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              child: switch ((_editing, reply)) {
                (final editing?, _) => _composerContext(
                  'Editing message',
                  editing.text,
                  () => setState(_finishEdit),
                ),
                (null, final quoted?) => _composerContext(
                  'Replying to ${widget.c.authorName(quoted.authorId)}',
                  _demoMessagePreview(quoted),
                  () => setState(() => _replyTo = null),
                ),
                _ => const SizedBox.shrink(),
              },
            ),
            if (_photo case final photo?)
              Row(
                children: [
                  ChatPhoto(data: photo, preview: true),
                  IconButton(
                    tooltip: 'Remove attachment',
                    onPressed: _busy
                        ? null
                        : () => setState(() => _photo = null),
                    icon: const Icon(CupertinoIcons.xmark_circle),
                  ),
                ],
              ),
            ChatInputBar(
              controller: _text,
              focus: _composerFocus,
              onKeyEvent: _enter,
              onSend: _send,
              maxLength: 2000,
              editing: _editing != null,
              sending: _busy,
              hasPhoto: _photo != null,
              sentCount: _sentCount,
              onAttach: _pickPhoto,
              onChanged: _draftChanged,
            ),
          ],
        ),
      ),
    ],
  );

  Widget _composerContext(String name, String text, VoidCallback close) =>
      chatComposerContext(
        title: name,
        text: text,
        editing: _editing != null,
        onClose: _busy ? null : close,
      );

  Future<void> _pickPhoto(BuildContext anchor) async {
    if (_pickingPhoto) return;
    _pickingPhoto = true;
    try {
      final photo = await chooseChatPhoto(
        anchor,
        maxBytes: schoolChatPhotoLimit,
      );
      if (mounted && photo != null && _editing == null) {
        setState(() => _photo = photo);
      }
    } catch (error) {
      if (mounted) {
        showAppError(
          context,
          error is ArgumentError ? error.message : 'Could not open this photo.',
        );
      }
    } finally {
      _pickingPhoto = false;
    }
  }
}

String _demoMessagePreview(ChatMessage message) => message.unsent
    ? 'Message unsent'
    : message.text.isNotEmpty
    ? message.text
    : 'Photo';

bool _joined(ChatMessage? a, ChatMessage? b) =>
    a != null &&
    b != null &&
    !a.unsent &&
    !b.unsent &&
    a.authorId == b.authorId &&
    b.at.difference(a.at).inMinutes < 3;
