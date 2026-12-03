import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_ui.dart';
import 'chat_components.dart';
import 'chat_reply_gesture.dart';
import 'data/friend_repository.dart';
import 'data/school_chat_repository.dart';
import 'data/school_moderation.dart';
import 'moderation/text_moderation.dart';
import 'school_moderation_ui.dart';

class SchoolChatPage extends StatefulWidget {
  const SchoolChatPage({
    super.key,
    required this.friends,
    required this.chat,
    required this.onAddFriend,
    this.moderation,
    this.localPreferences,
    this.navigation,
    this.onClose,
    this.initialConversation,
    this.onSelectConversation,
  });

  final FriendRepository friends;
  final SchoolChatRepository chat;
  final VoidCallback onAddFriend;
  final SchoolModeration? moderation;
  final SharedPreferencesAsync? localPreferences;
  final Widget? navigation;
  final VoidCallback? onClose;
  final String? initialConversation;
  final ValueChanged<String>? onSelectConversation;

  @override
  State<SchoolChatPage> createState() => _SchoolChatPageState();
}

class _SchoolChatPageState extends State<SchoolChatPage> {
  late Stream<List<SchoolFriendRequest>> _requests;
  String _query = '';
  late String? _selection = widget.initialConversation;
  Set<String> _pinned = {};
  String get _pinsKey => 'compass.preview.chat.${widget.chat.uid}.pins';

  @override
  void initState() {
    super.initState();
    _requests = widget.friends.watchRequests();
    unawaited(_restorePins());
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
  }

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
    final next = {..._pinned};
    if (!next.remove(id)) next.add(id);
    await appSave(context, () async {
      await widget.localPreferences?.setStringList(_pinsKey, next.toList());
      if (mounted) setState(() => _pinned = next);
    });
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
        final incoming = requests
            .where(
              (request) =>
                  request.isIncoming(uid) &&
                  request.status == FriendRequestStatus.pending,
            )
            .length;
        final accepted =
            [
              for (final request in requests)
                if (request.status == FriendRequestStatus.accepted)
                  (
                    id: request.otherUid(uid),
                    name: request.otherName(uid) ?? 'School member',
                  ),
            ]..sort((a, b) {
              final aPinned = _pinned.contains(a.id);
              final bPinned = _pinned.contains(b.id);
              if (aPinned != bPinned) return aPinned ? -1 : 1;
              return a.name.toLowerCase().compareTo(b.name.toLowerCase());
            });
        final selected =
            accepted.where((friend) => friend.id == _selection).firstOrNull ??
            accepted.firstOrNull;
        final visible = accepted
            .where((friend) => friend.name.toLowerCase().contains(_query))
            .toList();
        return ChatWorkspace(
          navigation: widget.navigation,
          insetTitleBar: widget.onClose != null,
          detail: selected == null
              ? null
              : _SchoolConversationPage(
                  key: ValueKey(selected.id),
                  chat: widget.chat,
                  peerId: selected.id,
                  peerName: selected.name,
                  moderation: widget.moderation,
                  embedded: true,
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
                  pendingRequests: incoming,
                  onClose: widget.onClose,
                  onBlocked: moderation == null
                      ? null
                      : () => openBlockedPeople(context, moderation),
                  onSearch: accepted.isEmpty
                      ? null
                      : (value) =>
                            setState(() => _query = value.trim().toLowerCase()),
                ),
                const Divider(),
                Expanded(
                  child: snapshot.hasError
                      ? _ConversationStatus(
                          message: 'Could not load your friends.',
                          onRetry: () => setState(
                            () => _requests = widget.friends.watchRequests(),
                          ),
                        )
                      : snapshot.connectionState == ConnectionState.waiting
                      ? const Center(child: CircularProgressIndicator())
                      : accepted.isEmpty
                      ? const _ConversationStatus(
                          message: 'Your friends appear here after accepting a request.',
                        )
                      : visible.isEmpty
                      ? const _ConversationStatus(
                          message: 'No friends match your search.',
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(9, 6, 9, 14),
                          itemCount: visible.length,
                          itemBuilder: (context, index) {
                            final friend = visible[index];
                            return _SchoolThreadRow(
                              key: ValueKey(friend.id),
                              chat: widget.chat,
                              name: friend.name,
                              peerId: friend.id,
                              pinned: _pinned.contains(friend.id),
                              selected: split && selected?.id == friend.id,
                              onPin: () => _togglePin(friend.id),
                              onTap: () {
                                if (split) {
                                  setState(() => _selection = friend.id);
                                  widget.onSelectConversation?.call(friend.id);
                                } else {
                                  openSchoolConversation(
                                    context,
                                    chat: widget.chat,
                                    peerId: friend.id,
                                    peerName: friend.name,
                                    moderation: widget.moderation,
                                  );
                                }
                              },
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
    required this.selected,
    required this.onPin,
    required this.onTap,
  });

  final SchoolChatRepository chat;
  final String name, peerId;
  final bool pinned, selected;
  final VoidCallback onPin, onTap;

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
      return ChatThreadRow(
        name: widget.name,
        preview: message == null ? null : _messagePreview(message),
        time: message == null ? null : relativeTime(message.createdAt),
        pinned: widget.pinned,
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
}) => Navigator.of(context).push<void>(
  chatRoute(
    (_) => _SchoolConversationPage(
      chat: chat,
      peerId: peerId,
      peerName: peerName,
      moderation: moderation,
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
  });

  final SchoolChatRepository chat;
  final String peerId, peerName;
  final SchoolModeration? moderation;
  final bool embedded;

  @override
  State<_SchoolConversationPage> createState() =>
      _SchoolConversationPageState();
}

class _SchoolConversationPageState extends State<_SchoolConversationPage> {
  final _draft = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _history = <String, SchoolChatMessage>{};
  late Stream<List<SchoolChatMessage>> _messages;
  ({String id, String text, String? replyTo, String? photo})? _lastAttempt;
  ({TextEditingValue draft, SchoolChatMessage? reply, String? photo})?
  _beforeEdit;
  SchoolChatMessage? _reply, _editing;
  String? _photo, _enteringId;
  bool _sending = false;
  bool _loadingEarlier = false;
  bool _hasEarlier = true;

  @override
  void initState() {
    super.initState();
    _listen();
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
    _draft.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _composing =>
      _draft.value.isComposingRangeValid && !_draft.value.composing.isCollapsed;
  bool get _blocked => widget.moderation?.isBlocked(widget.peerId) ?? false;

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

  Future<void> _chooseAttachment() async {
    try {
      final photo = await choosePhoto(
        maxBytes: schoolChatPhotoLimit,
        width: 600,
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
      _enteringId = '${widget.chat.uid}:${attempt.id}';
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
                  SchoolReportTarget.message(
                    widget.chat.uid,
                    widget.peerId,
                    message.id,
                  ),
                ),
              );
            },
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
          if (widget.moderation case final moderation?)
            PopupMenuButton<String>(
              tooltip: 'Conversation actions',
              icon: const Icon(CupertinoIcons.ellipsis_circle),
              onSelected: (value) {
                if (value == 'manage') {
                  openBlockedPeople(context, moderation);
                } else {
                  confirmSchoolBlock(
                    context,
                    moderation,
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
                final byId = {
                  ..._history,
                  for (final message in latest) message.id: message,
                };
                final messages = byId.values.toList()..sort(_compareMessages);
                final canLoadEarlier =
                    _hasEarlier && latest.length >= schoolChatMessagePageSize;
                return Column(
                  children: [
                    Expanded(
                      child: messages.isEmpty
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
                                          : () => _loadEarlier(messages),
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
                                    quoted: byId[message.replyTo],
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
    final showReactionsBelow = !usesMacChatLauncher && reactions.isNotEmpty;
    final joinsAbove = _grouped(earlier, message);
    final joinsBelow = _grouped(message, later);
    final time = message.createdAt.toLocal();
    final clock = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(time));
    final showTime =
        earlier == null ||
        time.difference(earlier.createdAt).inMinutes >= 35 ||
        !DateUtils.isSameDay(time, earlier.createdAt.toLocal());
    final row = Builder(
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
            if (message.unsent)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Message unsent',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontStyle: FontStyle.italic,
                  ),
                ),
              )
            else
              ChatBubble(
                own: own,
                joinedAbove: joinsAbove,
                joinedBelow: joinsBelow,
                reactions: reactions,
                quote: message.replyTo == null
                    ? null
                    : ChatQuote(
                        name: quoted == null
                            ? 'Reply'
                            : quoted.senderId == widget.chat.uid
                            ? 'You'
                            : widget.peerName,
                        text: quoted == null
                            ? 'Earlier message'
                            : _messagePreview(quoted),
                      ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (message.photo case final photo?) ChatPhoto(data: photo),
                    if (message.text.isNotEmpty)
                      Text(message.text, style: chatMessageStyle(context, own)),
                  ],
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
    return message.id == _enteringId && !MediaQuery.disableAnimationsOf(context)
        ? TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 210),
            curve: Curves.easeOutCubic,
            onEnd: () {
              if (_enteringId == message.id) _enteringId = null;
            },
            builder: (context, value, child) => Opacity(
              opacity: .55 + .45 * value,
              child: Transform.translate(
                offset: Offset(0, (1 - value) * 9),
                child: child,
              ),
            ),
            child: row,
          )
        : row;
  }

  Widget _composer() => Column(
    children: [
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
                  'Replying to ${reply.senderId == widget.chat.uid ? 'you' : widget.peerName}',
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
              onAttach: _chooseAttachment,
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
