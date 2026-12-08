import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_ui.dart';
import 'chat_attachments.dart';
import 'chat_components.dart';
import 'chat_reply_gesture.dart';
import 'chat_typing.dart';
import 'data/friend_repository.dart';
import 'data/school_chat_repository.dart';
import 'data/school_chat_groups.dart';
import 'data/school_moderation.dart';
import 'moderation/text_moderation.dart';
import 'school_moderation_ui.dart';
import 'school_group_ui.dart';

class SchoolChatPage extends StatefulWidget {
  const SchoolChatPage({
    super.key,
    required this.friends,
    required this.chat,
    required this.onAddFriend,
    this.moderation,
    this.localPreferences,
    this.onClose,
    this.initialConversation,
    this.onSelectConversation,
    this.onRead,
    this.rooms = const [],
    this.groups,
  });

  final FriendRepository friends;
  final SchoolChatRepository chat;
  final VoidCallback onAddFriend;
  final SchoolModeration? moderation;
  final SharedPreferencesAsync? localPreferences;
  final VoidCallback? onClose;
  final String? initialConversation;
  final ValueChanged<String>? onSelectConversation;
  final void Function(String, SchoolChatMessage)? onRead;
  final List<SchoolChatRoom> rooms;
  final SchoolChatGroups? groups;

  @override
  State<SchoolChatPage> createState() => _SchoolChatPageState();
}

class _SchoolChatPageState extends State<SchoolChatPage> {
  late Stream<List<SchoolFriendRequest>> _requests;
  String _query = '';
  late String? _selection = widget.initialConversation;
  Set<String> _pinned = {};
  Map<String, ChatPreference> _preferences = {};
  List<SchoolChatRoom> _rooms = [];
  StreamSubscription<List<SchoolChatRoom>>? _roomsSub;
  StreamSubscription<Map<String, ChatPreference>>? _prefsSub;
  String get _pinsKey => 'compass.preview.chat.${widget.chat.uid}.pins';

  @override
  void initState() {
    super.initState();
    _requests = widget.friends.watchRequests();
    unawaited(_restorePins());
    _watchRooms();
    _watchPreferences();
  }

  @override
  void didUpdateWidget(SchoolChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.friends != widget.friends) {
      _requests = widget.friends.watchRequests();
      _query = '';
      _selection = null;
    }
    if (oldWidget.chat.uid != widget.chat.uid) {
      _pinned = {};
      unawaited(_restorePins());
    }
    if (oldWidget.groups != widget.groups ||
        oldWidget.rooms.map((room) => room.id).join('|') !=
            widget.rooms.map((room) => room.id).join('|')) {
      _watchRooms();
    }
    if (oldWidget.groups != widget.groups) _watchPreferences();
  }

  void _watchRooms() {
    unawaited(_roomsSub?.cancel());
    _rooms = widget.rooms;
    _roomsSub = widget.groups?.watchRooms(widget.rooms).listen((rooms) {
      if (mounted) setState(() => _rooms = rooms);
    }, onError: (Object _) {});
  }

  void _watchPreferences() {
    unawaited(_prefsSub?.cancel());
    _preferences = {};
    _prefsSub = widget.groups?.watchPreferences().listen((preferences) {
      if (mounted) setState(() => _preferences = preferences);
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    unawaited(_roomsSub?.cancel());
    unawaited(_prefsSub?.cancel());
    super.dispose();
  }

  bool _isPinned(String id) => _preferences[id]?.pinned ?? _pinned.contains(id);

  Future<void> _restorePins() async {
    final key = _pinsKey;
    try {
      final pins = await widget.localPreferences?.getStringList(key);
      if (mounted && key == _pinsKey && pins != null) {
        setState(() => _pinned = pins.toSet());
      }
    } catch (_) {
      // The conversation list stays available when local preferences fail.
    }
  }

  Future<void> _togglePin(String id) async {
    if (widget.groups case final groups?) {
      await appSave(
        context,
        () => groups.setPreference(id, pinned: !_isPinned(id)),
      );
      return;
    }
    final next = {..._pinned};
    if (!next.remove(id)) next.add(id);
    await appSave(context, () async {
      await widget.localPreferences?.setStringList(_pinsKey, next.toList());
      if (mounted) setState(() => _pinned = next);
    });
  }

  Future<void> _toggleMute(String id) async {
    if (widget.groups case final groups?) {
      await appSave(
        context,
        () => groups.setPreference(
          id,
          muted: !(_preferences[id]?.muted ?? false),
        ),
      );
    }
  }

  Future<void> _rename(SchoolChatRoom room) async {
    final groups = widget.groups;
    if (groups == null) return;
    final name = await askChatGroupName(
      context,
      'Rename group',
      name: room.name,
    );
    if (name != null && mounted) {
      await appSave(context, () => groups.rename(room, name));
    }
  }

  void _open(String id, String name, {required bool split}) {
    if (split) {
      setState(() => _selection = id);
    } else {
      openSchoolConversation(
        context,
        chat: widget.chat,
        peerId: id,
        peerName: name,
        moderation: widget.moderation,
        onRead: widget.onRead,
      );
    }
    widget.onSelectConversation?.call(id);
  }

  Future<void> _createGroup(bool split) async {
    final groups = widget.groups;
    if (groups == null) return;
    final room = await createSchoolChatGroup(
      context,
      groups,
      widget.friends,
      widget.moderation,
    );
    if (room != null && mounted) {
      if (!_rooms.any((entry) => entry.id == room.id)) {
        setState(() => _rooms = [..._rooms, room]);
      }
      _open(room.id, room.name, split: split);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.moderation]),
    builder: (context, _) => StreamBuilder<List<SchoolFriendRequest>>(
      stream: _requests,
      builder: (context, snapshot) {
        final uid = widget.friends.uid;
        final requests = snapshot.connectionState == ConnectionState.waiting
            ? const <SchoolFriendRequest>[]
            : (snapshot.data ?? [])
                  .where(
                    (request) =>
                        widget.moderation?.isBlocked(request.otherUid(uid)) !=
                        true,
                  )
                  .toList();
        final accepted =
            [
              for (final request in requests)
                if (request.status == FriendRequestStatus.accepted)
                  (
                    id: request.otherUid(uid),
                    name: request.otherName(uid) ?? 'School member',
                  ),
            ]..sort((a, b) {
              final aPinned = _isPinned(a.id);
              final bPinned = _isPinned(b.id);
              if (aPinned != bPinned) return aPinned ? -1 : 1;
              return a.name.toLowerCase().compareTo(b.name.toLowerCase());
            });
        final allConversations = [
          for (final room in _rooms) (id: room.id, name: room.name),
          ...accepted,
        ];
        final conversations = [
          ...allConversations.where((item) => _isPinned(item.id)),
          ...allConversations.where((item) => !_isPinned(item.id)),
        ];
        final selected =
            conversations
                .where((friend) => friend.id == _selection)
                .firstOrNull ??
            accepted.firstOrNull ??
            conversations.firstOrNull;
        final visible = conversations
            .where((friend) => friend.name.toLowerCase().contains(_query))
            .toList();
        return ChatWorkspace(
          insetTitleBar: widget.onClose != null && usesMacChatLayout,
          detail: selected == null
              ? null
              : _SchoolConversationPage(
                  key: ValueKey(selected.id),
                  chat: widget.chat,
                  peerId: selected.id,
                  peerName: selected.name,
                  moderation: widget.moderation,
                  embedded: true,
                  onRead: widget.onRead,
                ),
          inbox: (context, split) {
            if (split) _selection = selected?.id;
            final moderation = widget.moderation;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ChatInboxHeader(
                  split: split,
                  onAddFriend: widget.onAddFriend,
                  onCompose: widget.groups == null
                      ? null
                      : () => _createGroup(split),
                  onClose: widget.onClose,
                  onBlocked: moderation == null
                      ? null
                      : () => openBlockedPeople(context, moderation),
                  onSearch: conversations.isEmpty
                      ? null
                      : (value) =>
                            setState(() => _query = value.trim().toLowerCase()),
                ),
                const Divider(),
                Expanded(
                  child: snapshot.hasError && conversations.isEmpty
                      ? _ConversationStatus(
                          message: 'Could not load conversations.',
                          onRetry: () => setState(
                            () => _requests = widget.friends.watchRequests(),
                          ),
                        )
                      : snapshot.connectionState == ConnectionState.waiting &&
                            conversations.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : conversations.isEmpty
                      ? const _ConversationStatus(
                          message: 'Open Contact to start a conversation.',
                        )
                      : visible.isEmpty
                      ? const _ConversationStatus(
                          message: 'No conversations match your search.',
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(9, 6, 9, 14),
                          itemCount: visible.length,
                          itemBuilder: (context, index) {
                            final friend = visible[index];
                            final room = _rooms
                                .where((room) => room.id == friend.id)
                                .firstOrNull;
                            return _SchoolThreadRow(
                              key: ValueKey(friend.id),
                              chat: widget.chat,
                              name: friend.name,
                              peerId: friend.id,
                              pinned: _isPinned(friend.id),
                              muted: _preferences[friend.id]?.muted ?? false,
                              selected: split && selected?.id == friend.id,
                              onPin: () => _togglePin(friend.id),
                              onMute: widget.groups == null
                                  ? null
                                  : () => _toggleMute(friend.id),
                              onRename: room != null && room.ownerId == uid
                                  ? () => _rename(room)
                                  : null,
                              onTap: () =>
                                  _open(friend.id, friend.name, split: split),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        );
      },
    ),
  );
}

class _SchoolThreadRow extends StatefulWidget {
  const _SchoolThreadRow({
    super.key,
    required this.chat,
    required this.name,
    required this.peerId,
    required this.pinned,
    required this.muted,
    required this.selected,
    required this.onPin,
    required this.onTap,
    this.onMute,
    this.onRename,
  });

  final SchoolChatRepository chat;
  final String name, peerId;
  final bool pinned, muted, selected;
  final VoidCallback onPin, onTap;
  final VoidCallback? onMute, onRename;

  @override
  State<_SchoolThreadRow> createState() => _SchoolThreadRowState();
}

class _SchoolThreadRowState extends State<_SchoolThreadRow> {
  late Stream<SchoolChatMessage?> _latest = widget.chat.watchLatestMessage(
    widget.peerId,
  );

  @override
  void didUpdateWidget(_SchoolThreadRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chat != widget.chat || oldWidget.peerId != widget.peerId) {
      _latest = widget.chat.watchLatestMessage(widget.peerId);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<SchoolChatMessage?>(
    stream: _latest,
    builder: (context, snapshot) {
      final message = snapshot.data;
      final group = SchoolChatRoom.roomId(widget.peerId) != null;
      return ChatThreadRow(
        name: widget.name,
        group: group,
        preview: message == null ? null : _messagePreview(message),
        time: message == null ? null : relativeTime(message.createdAt),
        pinned: widget.pinned,
        muted: widget.muted,
        selected: widget.selected,
        onTap: widget.onTap,
        onActions: () => showChatActions(
          context,
          actions: [
            (
              label: widget.pinned ? 'Unpin' : 'Pin',
              icon: CupertinoIcons.pin,
              run: widget.onPin,
            ),
            if (widget.onMute case final mute?)
              (
                label: widget.muted ? 'Unmute' : 'Mute',
                icon: widget.muted
                    ? CupertinoIcons.bell
                    : CupertinoIcons.bell_slash,
                run: mute,
              ),
            if (widget.onRename case final rename?)
              (label: 'Rename group', icon: CupertinoIcons.pencil, run: rename),
          ],
        ),
      );
    },
  );
}

Future<void> openSchoolConversation(
  BuildContext context, {
  required SchoolChatRepository chat,
  required String peerId,
  required String peerName,
  SchoolModeration? moderation,
  void Function(String, SchoolChatMessage)? onRead,
}) => Navigator.of(context).push<void>(
  chatRoute(
    (_) => _SchoolConversationPage(
      chat: chat,
      peerId: peerId,
      peerName: peerName,
      moderation: moderation,
      onRead: onRead,
    ),
  ),
);

class _SchoolConversationPage extends StatefulWidget {
  const _SchoolConversationPage({
    super.key,
    required this.chat,
    required this.peerId,
    required this.peerName,
    this.moderation,
    this.embedded = false,
    this.onRead,
  });

  final SchoolChatRepository chat;
  final String peerId, peerName;
  final SchoolModeration? moderation;
  final bool embedded;
  final void Function(String, SchoolChatMessage)? onRead;

  @override
  State<_SchoolConversationPage> createState() =>
      _SchoolConversationPageState();
}

class _SchoolConversationPageState extends State<_SchoolConversationPage> {
  final _draft = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _history = <String, SchoolChatMessage>{};
  late final _typers = widget.chat.watchTyping(widget.peerId);
  late final _typing = ChatTypingPublisher(
    (typing) => widget.chat.setTyping(widget.peerId, typing),
  );
  late final AppLifecycleListener _typingLifecycle;
  late Stream<List<SchoolChatMessage>> _messages;
  ({String id, String text, String? replyTo, String? photo})? _lastAttempt;
  ({TextEditingValue draft, SchoolChatMessage? reply, String? photo})?
  _beforeEdit;
  SchoolChatMessage? _reply, _editing;
  String? _photo, _enteringId;
  bool _sending = false, _pickingPhoto = false;
  int _sentCount = 0;
  bool _loadingEarlier = false;
  bool _hasEarlier = true;

  @override
  void initState() {
    super.initState();
    _listen();
    _focus.addListener(_typingFocus);
    _typingLifecycle = AppLifecycleListener(onPause: _typing.stop);
  }

  void _listen() {
    _messages = widget.chat.watchMessages(widget.peerId).map((messages) {
      if (_history.isNotEmpty) {
        _history.addEntries(
          messages.map((message) => MapEntry(message.id, message)),
        );
      }
      return messages;
    });
  }

  @override
  void dispose() {
    _typingLifecycle.dispose();
    _typing.stop();
    _focus.removeListener(_typingFocus);
    _draft.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _typingFocus() {
    if (!_focus.hasFocus) _typing.stop();
  }

  void _draftChanged(String value) {
    if (_editing == null && !_blocked && !_sending) _typing.change(value);
  }

  bool get _composing =>
      _draft.value.isComposingRangeValid && !_draft.value.composing.isCollapsed;
  String? get _room => SchoolChatRoom.roomId(widget.peerId);
  bool get _blocked =>
      _room == null && (widget.moderation?.isBlocked(widget.peerId) ?? false);

  String _sender(SchoolChatMessage message) =>
      message.senderId == widget.chat.uid
      ? 'You'
      : _room == null
      ? widget.peerName
      : message.senderName ?? 'School member';

  void _startReply(SchoolChatMessage message) {
    if (_blocked || message.unsent || _sending) return;
    setState(() {
      if (_editing != null) _finishEdit();
      _reply = message;
    });
    _focus.requestFocus();
  }

  void _startEdit(SchoolChatMessage message) {
    if (_blocked ||
        _sending ||
        !message.canEdit(widget.chat.uid, DateTime.now())) {
      return;
    }
    setState(() {
      _beforeEdit ??= (draft: _draft.value, reply: _reply, photo: _photo);
      _editing = message;
      _reply = null;
      _photo = null;
      _draft.value = TextEditingValue(
        text: message.text,
        selection: TextSelection.collapsed(offset: message.text.length),
      );
    });
    _focus.requestFocus();
  }

  void _finishEdit() {
    if (_beforeEdit case final saved?) {
      _draft.value = saved.draft;
      _reply = saved.reply;
      _photo = saved.photo;
    }
    _beforeEdit = null;
    _editing = null;
  }

  Future<void> _chooseAttachment(BuildContext anchor) async {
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

  Future<void> _send() async {
    final text = _draft.text.trim();
    final editing = _editing;
    final photo = _photo;
    final replyTo = _reply?.id;
    if (_blocked || _sending || _composing || (text.isEmpty && photo == null)) {
      return;
    }
    if (widget.moderation != null &&
        text.isNotEmpty &&
        !communityTextAllowed(text)) {
      showAppError(context, communityTextWarning);
      return;
    }
    if (text.length > schoolChatMessageLimit) {
      showAppError(context, 'Please shorten this message before sending.');
      return;
    }

    _typing.stop();
    setState(() => _sending = true);
    try {
      final warning = await TextModeration.blockReason(text);
      if (!mounted) return;
      if (warning != null) {
        showAppError(context, warning);
        return;
      }
      if (_blocked) return;
      if (editing != null) {
        await widget.chat.editMessage(widget.peerId, editing.id, text);
        await _refreshOlder(editing.id);
        if (mounted) setState(_finishEdit);
        return;
      }
      final lastAttempt = _lastAttempt;
      final attempt =
          lastAttempt != null &&
              lastAttempt.text == text &&
              lastAttempt.replyTo == replyTo &&
              lastAttempt.photo == photo
          ? lastAttempt
          : (
              id: widget.chat.createMessageId(),
              text: text,
              replyTo: replyTo,
              photo: photo,
            );
      _lastAttempt = attempt;
      if (!MediaQuery.disableAnimationsOf(context)) {
        _enteringId = '${widget.chat.uid}:${attempt.id}';
      }
      await widget.chat.sendMessage(
        widget.peerId,
        messageId: attempt.id,
        text: text,
        replyTo: replyTo,
        photo: photo,
      );
      if (!mounted) return;
      setState(() {
        _lastAttempt = null;
        _sentCount++;
        if (_draft.text.trim() == text) _draft.clear();
        if (_reply?.id == replyTo) _reply = null;
        if (_photo == photo) _photo = null;
      });
      _showLatest();
    } on SchoolChatActionException catch (error) {
      if (mounted) showAppError(context, error.message);
    } catch (_) {
      if (mounted) {
        showAppError(
          context,
          editing == null
              ? 'Could not send. Your draft is still here.'
              : 'Could not save this edit.',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _showLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _scroll.offset == 0) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _scroll.jumpTo(0);
      } else {
        unawaited(
          _scroll.animateTo(
            0,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
          ),
        );
      }
    });
  }

  KeyEventResult _enter(FocusNode _, KeyEvent event) {
    final enter =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (!enter || _composing) return KeyEventResult.ignored;
    if (event is KeyRepeatEvent) return KeyEventResult.handled;
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (HardwareKeyboard.instance.isShiftPressed) {
      _insertLineBreak();
    } else {
      unawaited(_send());
    }
    return KeyEventResult.handled;
  }

  void _insertLineBreak() {
    final value = _draft.value;
    final selection = value.selection;
    final end = selection.isValid ? selection.end : value.text.length;
    final start = selection.isValid ? selection.start : end;
    final text = value.text.replaceRange(start, end, '\n');
    if (text.length <= schoolChatMessageLimit) {
      _draft.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: start + 1),
      );
    }
  }

  Future<void> _loadEarlier(List<SchoolChatMessage> visible) async {
    if (_loadingEarlier) return;
    setState(() => _loadingEarlier = true);
    try {
      final earlier = await widget.chat.loadOlderMessages(
        widget.peerId,
        visible.first,
      );
      if (!mounted) return;
      setState(() {
        _history.addEntries(
          [
            ...earlier,
            ...visible,
          ].map((message) => MapEntry(message.id, message)),
        );
        _hasEarlier = earlier.length >= schoolChatMessagePageSize;
      });
    } catch (_) {
      if (mounted) showAppError(context, 'Could not load earlier messages.');
    } finally {
      if (mounted) setState(() => _loadingEarlier = false);
    }
  }

  Future<void> _refreshOlder(String messageId) async {
    if (!_history.containsKey(messageId)) return;
    try {
      final latest = await widget.chat.getMessage(widget.peerId, messageId);
      if (mounted && latest != null) {
        setState(() => _history[messageId] = latest);
      }
    } catch (_) {
      // The mutation is already saved. The next history request will fetch it.
    }
  }

  Future<void> _updateMessage(
    SchoolChatMessage message,
    Future<void> Function() action,
  ) async {
    try {
      await action();
      await _refreshOlder(message.id);
    } on SchoolChatActionException catch (error) {
      if (mounted) showAppError(context, error.message);
    } catch (_) {
      if (mounted) showAppError(context, 'Could not update this message.');
    }
  }

  Future<void> _actions(BuildContext anchor, SchoolChatMessage message) {
    final now = DateTime.now();
    final moderation = widget.moderation;
    final own = message.senderId == widget.chat.uid;
    final canRespond = !message.unsent && !_blocked;
    return showChatActions(
      anchor,
      selectedReaction: message.reactions[widget.chat.uid],
      alignTrailing: own,
      onReact: canRespond
          ? (reaction) {
              unawaited(
                _updateMessage(
                  message,
                  () => widget.chat.setReaction(
                    widget.peerId,
                    message.id,
                    message.reactions[widget.chat.uid] == reaction
                        ? null
                        : reaction,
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
        if (canRespond && message.canEdit(widget.chat.uid, now))
          (
            label: 'Edit',
            icon: CupertinoIcons.pencil,
            run: () => _startEdit(message),
          ),
        if (canRespond && message.canUnsend(widget.chat.uid, now))
          (
            label: 'Undo Send',
            icon: CupertinoIcons.arrow_uturn_left,
            run: () {
              unawaited(
                _updateMessage(
                  message,
                  () => widget.chat.unsendMessage(widget.peerId, message.id),
                ),
              );
            },
          ),
        if (message.text.isNotEmpty && !message.unsent)
          (
            label: 'Copy',
            icon: CupertinoIcons.doc_on_doc,
            run: () {
              unawaited(Clipboard.setData(ClipboardData(text: message.text)));
            },
          ),
        if (!own && moderation != null && !message.unsent)
          (
            label: 'Report message',
            icon: CupertinoIcons.flag,
            run: () {
              unawaited(
                showSchoolReport(
                  context,
                  moderation,
                  _room == null
                      ? SchoolReportTarget.message(
                          widget.chat.uid,
                          widget.peerId,
                          message.id,
                        )
                      : SchoolReportTarget.groupMessage(_room!, message.id),
                ),
              );
            },
          ),
        if (_room != null && !own && moderation != null && !message.unsent)
          (
            label: 'Block sender',
            icon: CupertinoIcons.nosign,
            run: () => confirmSchoolBlock(
              context,
              moderation,
              message.senderId,
              _sender(message),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.moderation]),
    builder: (context, _) => Scaffold(
      backgroundColor: chatCanvasColor(context),
      appBar: chatAppBar(
        context,
        name: widget.peerName,
        embedded: widget.embedded,
        actions: [
          if (_room == null && widget.moderation != null)
            PopupMenuButton<String>(
              tooltip: 'Conversation actions',
              icon: const Icon(CupertinoIcons.ellipsis_circle),
              onSelected: (value) {
                if (value == 'manage') {
                  openBlockedPeople(context, widget.moderation!);
                } else {
                  confirmSchoolBlock(
                    context,
                    widget.moderation!,
                    widget.peerId,
                    widget.peerName,
                  );
                }
              },
              itemBuilder: (_) => [
                if (_blocked)
                  const PopupMenuItem(
                    value: 'manage',
                    child: Text('Blocked people'),
                  )
                else
                  const PopupMenuItem(
                    value: 'block',
                    child: Text('Block person'),
                  ),
              ],
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: StreamBuilder<List<SchoolChatMessage>>(
              stream: _messages,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return _ConversationStatus(
                    message: 'Could not load this conversation.',
                    onRetry: () => setState(_listen),
                  );
                }
                final latest = snapshot.data;
                if (latest == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (widget.onRead case final markRead?) {
                  final newest = latest.lastOrNull;
                  if (newest != null) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted &&
                          ModalRoute.of(context)?.isCurrent == true) {
                        markRead(widget.peerId, newest);
                      }
                    });
                  }
                }
                final byId = {
                  ..._history,
                  for (final message in latest) message.id: message,
                };
                final allMessages = byId.values.toList()
                  ..sort(_compareMessages);
                bool visible(SchoolChatMessage message) =>
                    _room == null ||
                    widget.moderation?.isBlocked(message.senderId) != true;
                final messages = allMessages.where(visible).toList();
                final canLoadEarlier =
                    _hasEarlier && latest.length >= schoolChatMessagePageSize;
                return Column(
                  children: [
                    Expanded(
                      child: messages.isEmpty && !canLoadEarlier
                          ? const _ConversationStatus(
                              message: 'No messages yet.',
                            )
                          : ListView.builder(
                              controller: _scroll,
                              reverse: true,
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 9),
                              itemCount:
                                  messages.length + (canLoadEarlier ? 1 : 0),
                              findChildIndexCallback: (key) {
                                final index = messages.indexWhere(
                                  (message) => key == ValueKey(message.id),
                                );
                                return index < 0
                                    ? null
                                    : messages.length - 1 - index;
                              },
                              itemBuilder: (context, index) {
                                if (index == messages.length) {
                                  return Center(
                                    child: TextButton(
                                      onPressed: _loadingEarlier
                                          ? null
                                          : () => _loadEarlier(allMessages),
                                      child: Text(
                                        _loadingEarlier
                                            ? 'Loading earlier messages…'
                                            : 'Load earlier messages',
                                      ),
                                    ),
                                  );
                                }
                                final position = messages.length - 1 - index;
                                final message = messages[position];
                                return KeyedSubtree(
                                  key: ValueKey(message.id),
                                  child: _messageRow(
                                    context,
                                    message,
                                    earlier: position > 0
                                        ? messages[position - 1]
                                        : null,
                                    later: position + 1 < messages.length
                                        ? messages[position + 1]
                                        : null,
                                    quoted: switch (byId[message.replyTo]) {
                                      final target? when visible(target) =>
                                        target,
                                      _ => null,
                                    },
                                  ),
                                );
                              },
                            ),
                    ),
                    if (_blocked)
                      const _ConversationStatus(
                        message: 'Unblock this person to send messages.',
                      )
                    else
                      _composer(),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );

  Widget _messageRow(
    BuildContext context,
    SchoolChatMessage message, {
    SchoolChatMessage? earlier,
    SchoolChatMessage? later,
    SchoolChatMessage? quoted,
  }) {
    final theme = Theme.of(context);
    final own = message.senderId == widget.chat.uid;
    final reactions = message.reactions.values.toList(growable: false);
    final showReactionsBelow = !usesMacChatLayout && reactions.isNotEmpty;
    final joinsAbove = _grouped(earlier, message);
    final joinsBelow = _grouped(message, later);
    final time = message.createdAt.toLocal();
    final clock = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(time));
    final showTime =
        earlier == null ||
        time.difference(earlier.createdAt).inMinutes >= 35 ||
        !DateUtils.isSameDay(time, earlier.createdAt.toLocal());
    return Builder(
      builder: (anchor) => SwipeReply(
        onActions: message.unsent
            ? null
            : () => unawaited(_actions(anchor, message)),
        onReply: message.unsent || _blocked ? null : () => _startReply(message),
        child: Column(
          crossAxisAlignment: own
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            if (showTime)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    '${MaterialLocalizations.of(context).formatShortDate(time)} · $clock',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ),
            if (_room != null && !own && !joinsAbove && !message.unsent)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 0, 3),
                child: Text(_sender(message), style: theme.textTheme.bodySmall),
              ),
            chatMessageChange(
              context,
              own: own,
              unsent: message.unsent,
              onSendAnimationEnd: message.id == _enteringId && !message.unsent
                  ? () {
                      if (_enteringId == message.id) _enteringId = null;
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
                      reactions: reactions,
                      quote: message.replyTo == null
                          ? null
                          : ChatQuote(
                              name: quoted == null ? 'Reply' : _sender(quoted),
                              text: quoted == null
                                  ? 'Earlier message'
                                  : _messagePreview(quoted),
                            ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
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
            if (!message.unsent &&
                ((own && later == null) ||
                    showReactionsBelow ||
                    message.editHistory.isNotEmpty))
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showReactionsBelow)
                    for (final reaction in reactions)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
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
                    ),
                  if (own && later == null && message.editHistory.isEmpty)
                    Text('Sent', style: theme.textTheme.bodySmall),
                ],
              ),
            SizedBox(height: joinsBelow ? 3 : 10),
          ],
        ),
      ),
    );
  }

  Widget _composer() => Column(
    children: [
      StreamBuilder<List<SchoolChatTyper>>(
        stream: _typers,
        builder: (context, snapshot) => chatTypingNotice(context, [
          for (final typer in snapshot.data ?? const <SchoolChatTyper>[])
            if (widget.moderation?.isBlocked(typer.uid) != true) typer.name,
        ]),
      ),
      const Divider(),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
        child: Column(
          children: [
            AnimatedSize(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              child: switch ((_editing, _reply)) {
                (final editing?, _) => _composerContext(
                  'Editing message',
                  editing.text,
                  () => setState(_finishEdit),
                ),
                (null, final reply?) => _composerContext(
                  'Replying to ${_sender(reply)}',
                  _messagePreview(reply),
                  () => setState(() => _reply = null),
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
                    onPressed: _sending
                        ? null
                        : () => setState(() => _photo = null),
                    icon: const Icon(CupertinoIcons.xmark_circle),
                  ),
                ],
              ),
            ChatInputBar(
              controller: _draft,
              focus: _focus,
              onKeyEvent: _enter,
              onSend: _send,
              maxLength: schoolChatMessageLimit,
              editing: _editing != null,
              sending: _sending,
              hasPhoto: _photo != null,
              sentCount: _sentCount,
              onAttach: _chooseAttachment,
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
        onClose: _sending ? null : close,
      );
}

String _messagePreview(SchoolChatMessage message) => message.unsent
    ? 'Message unsent'
    : message.text.isNotEmpty
    ? message.text
    : 'Photo';

bool _grouped(SchoolChatMessage? a, SchoolChatMessage? b) =>
    a != null &&
    b != null &&
    !a.unsent &&
    !b.unsent &&
    a.senderId == b.senderId &&
    b.createdAt.difference(a.createdAt).inMinutes < 3;

int _compareMessages(SchoolChatMessage a, SchoolChatMessage b) {
  final time = a.createdAt.compareTo(b.createdAt);
  return time == 0 ? a.id.compareTo(b.id) : time;
}

class _ConversationStatus extends StatelessWidget {
  const _ConversationStatus({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          if (onRetry case final retry?)
            TextButton(onPressed: retry, child: const Text('Try again')),
        ],
      ),
    ),
  );
}
