import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoPageRoute;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'app_ui.dart';
import 'chat_message_rules.dart';

const chatSplitWidth = 650.0;
const macChatAccent = Color(0xff2166bd);
bool get usesMacChatLayout =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

class ChatWorkspace extends StatelessWidget {
  const ChatWorkspace({
    super.key,
    required this.inbox,
    this.detail,
    this.insetTitleBar = false,
  });

  final Widget Function(BuildContext, bool split) inbox;
  final Widget? detail;
  final bool insetTitleBar;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      final split = size.maxWidth >= chatSplitWidth;
      final colors = Theme.of(context).colorScheme;
      final sidebarColor = insetTitleBar && colors.brightness == Brightness.dark
          ? const Color(0xff23252a)
          : colors.surfaceContainerLow;
      final content = inbox(context, split);
      final list = insetTitleBar
          ? SafeArea(left: false, right: false, bottom: false, child: content)
          : content;
      if (!split) {
        return insetTitleBar
            ? ColoredBox(color: sidebarColor, child: list)
            : list;
      }
      return Row(
        children: [
          SizedBox(
            width: (size.maxWidth * .33).clamp(252, 328),
            child: ColoredBox(color: sidebarColor, child: list),
          ),
          VerticalDivider(width: 1, color: colors.outlineVariant),
          Expanded(
            child: AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : Duration(milliseconds: usesMacChatLayout ? 130 : 170),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: usesMacChatLayout
                    ? Tween<double>(begin: .82, end: 1).animate(animation)
                    : animation,
                child: child,
              ),
              layoutBuilder: (current, previous) => usesMacChatLayout
                  ? current ?? const SizedBox.expand()
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        for (final child in previous)
                          IgnorePointer(child: ExcludeSemantics(child: child)),
                        ?current,
                      ],
                    ),
              child:
                  detail ??
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 29,
                          backgroundColor: colors.surfaceContainerLow,
                          child: Icon(
                            CupertinoIcons.chat_bubble_2,
                            size: 25,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text('No conversation open'),
                      ],
                    ),
                  ),
            ),
          ),
        ],
      );
    },
  );
}

class ChatInboxHeader extends StatelessWidget {
  const ChatInboxHeader({
    super.key,
    required this.split,
    required this.onAddFriend,
    this.onSearch,
    this.onCompose,
    this.onBlocked,
    this.onClose,
    this.filter = 'All',
    this.onFilter,
  });

  final bool split;
  final VoidCallback onAddFriend;
  final ValueChanged<String>? onSearch;
  final VoidCallback? onCompose, onBlocked, onClose;
  final String filter;
  final ValueChanged<String>? onFilter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mac = usesMacChatLayout && split;
    final toolbarButton = mac
        ? IconButton.styleFrom(
            minimumSize: const Size.square(34),
            padding: const EdgeInsets.all(4),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          )
        : IconButton.styleFrom(
            minimumSize: const Size.square(44),
            padding: const EdgeInsets.all(8),
          );
    const contacts = Icon(CupertinoIcons.person_2, size: compassActionIconSize);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        split ? 14 : 16,
        mac ? 3 : 10,
        split ? 10 : 14,
        mac ? 8 : 10,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (onClose != null)
                IconButton(
                  tooltip: 'Back to campus',
                  onPressed: onClose,
                  style: toolbarButton,
                  icon: const Icon(
                    CupertinoIcons.chevron_left,
                    size: compassActionIconSize,
                  ),
                ),
              Expanded(
                child: Text(
                  'Messages',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineLarge?.copyWith(
                    fontSize: mac ? 16 : (split ? 21 : 25),
                    letterSpacing: mac ? 0 : null,
                    fontVariations: const [FontVariation('wght', 550)],
                  ),
                ),
              ),
              if (split || MediaQuery.sizeOf(context).width < 430)
                IconButton(
                  tooltip: 'Contact',
                  onPressed: onAddFriend,
                  style: toolbarButton,
                  icon: contacts,
                )
              else
                TextButton.icon(
                  onPressed: onAddFriend,
                  icon: contacts,
                  label: const Text('Contact'),
                ),
              if (onBlocked != null)
                IconButton(
                  tooltip: 'Blocked people',
                  onPressed: onBlocked,
                  style: toolbarButton,
                  icon: const Icon(
                    CupertinoIcons.nosign,
                    size: compassActionIconSize,
                  ),
                ),
              if (onCompose != null)
                IconButton(
                  tooltip: 'New chat',
                  onPressed: onCompose,
                  style: toolbarButton,
                  color: colors.primary,
                  icon: const Icon(
                    CupertinoIcons.square_pencil,
                    size: compassActionIconSize,
                  ),
                ),
            ],
          ),
          if (onSearch != null) ...[
            SizedBox(height: mac ? 3 : 7),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    style: mac
                        ? _macChatText(theme.textTheme.bodyMedium)
                        : null,
                    decoration:
                        compassSearchDecoration(
                          context,
                          mac ? 'Search' : 'Search chats',
                        ).copyWith(
                          contentPadding: mac
                              ? const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                )
                              : null,
                          prefixIcon: mac
                              ? const Icon(
                                  CupertinoIcons.search,
                                  size: compassActionIconSize,
                                )
                              : null,
                          prefixIconConstraints: mac
                              ? const BoxConstraints(minWidth: 30)
                              : null,
                        ),
                    onChanged: onSearch,
                  ),
                ),
                if (onFilter != null) ...[
                  const SizedBox(width: 4),
                  PopupMenuButton<String>(
                    tooltip: 'Filter conversations',
                    initialValue: filter,
                    onSelected: onFilter,
                    icon: Icon(
                      filter == 'All'
                          ? CupertinoIcons.line_horizontal_3_decrease_circle
                          : CupertinoIcons
                                .line_horizontal_3_decrease_circle_fill,
                      size: compassActionIconSize,
                      color: filter == 'All'
                          ? colors.onSurfaceVariant
                          : colors.primary,
                    ),
                    itemBuilder: (context) => [
                      for (final label in [
                        'All',
                        'Unread',
                        'Groups',
                        'Archived',
                      ])
                        CheckedPopupMenuItem(
                          value: label,
                          checked: filter == label,
                          child: Text(label),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ],
          if (filter != 'All')
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Text(filter, style: theme.textTheme.labelMedium),
            ),
        ],
      ),
    );
  }
}

Widget chatMessageChange(
  BuildContext context, {
  required bool own,
  required bool unsent,
  required Widget child,
  VoidCallback? onSendAnimationEnd,
}) {
  final alignment = own ? Alignment.centerRight : Alignment.centerLeft;
  return _ChatSendMotion(
    onEnd: onSendAnimationEnd,
    child: AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 190),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          alignment: alignment,
          scale: Tween(begin: .88, end: 1.0).animate(animation),
          child: child,
        ),
      ),
      layoutBuilder: (current, previous) =>
          Stack(alignment: alignment, children: [...previous, ?current]),
      child: KeyedSubtree(key: ValueKey(unsent), child: child),
    ),
  );
}

class _ChatSendMotion extends StatefulWidget {
  const _ChatSendMotion({required this.child, this.onEnd});

  final Widget child;
  final VoidCallback? onEnd;

  @override
  State<_ChatSendMotion> createState() => _ChatSendMotionState();
}

class _ChatSendMotionState extends State<_ChatSendMotion>
    with SingleTickerProviderStateMixin {
  AnimationController? _motion;
  bool _reducedMotion = false;

  static final _settleScale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: .74,
        end: 1.055,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 72,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.055,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 28,
    ),
  ]);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (_reducedMotion) {
      _motion?.value = 1;
    } else {
      _start();
    }
  }

  @override
  void didUpdateWidget(covariant _ChatSendMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    _start();
  }

  void _start() {
    final finish = widget.onEnd;
    if (_reducedMotion || _motion != null || finish == null) return;
    _motion =
        AnimationController(
            vsync: this,
            duration: const Duration(milliseconds: 480),
          )
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed) finish();
          })
          ..forward();
  }

  @override
  void dispose() {
    _motion?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _motion ?? const AlwaysStoppedAnimation(1.0),
    child: widget.child,
    builder: (context, child) {
      final progress = _motion?.value;
      if (progress == null) return child!;
      final lift = Curves.easeOutCubic.transform(progress);
      final fade = Curves.easeOut.transform((progress / .43).clamp(0.0, 1.0));
      return Transform.translate(
        offset: Offset(16 * (1 - lift), 42 * (1 - lift)),
        child: Transform.scale(
          scale: _settleScale.transform(progress),
          alignment: Alignment.bottomRight,
          child: Opacity(opacity: .22 + .78 * fade, child: child),
        ),
      );
    },
  );
}

class ChatThreadRow extends StatelessWidget {
  const ChatThreadRow({
    super.key,
    required this.name,
    this.preview,
    required this.onTap,
    this.onActions,
    this.time,
    this.selected = false,
    this.unread = false,
    this.pinned = false,
    this.muted = false,
    this.group = false,
  });

  final String name;
  final String? preview;
  final String? time;
  final bool selected, unread, pinned, muted, group;
  final VoidCallback onTap;
  final VoidCallback? onActions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mac = usesMacChatLayout;
    final onHighlight = mac && selected;
    final headline = onHighlight ? Colors.white : colors.onSurface;
    final secondary = onHighlight
        ? Colors.white.withValues(alpha: .88)
        : colors.onSurfaceVariant;
    return Semantics(
      selected: selected,
      child: GestureDetector(
        onSecondaryTap: onActions,
        child: Material(
          color: onHighlight
              ? macChatAccent
              : selected
              ? colors.primaryContainer
              : Colors.transparent,
          borderRadius: BorderRadius.circular(mac ? 10 : 13),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            dense: mac,
            minTileHeight: mac ? 57 : null,
            contentPadding: EdgeInsets.symmetric(
              horizontal: 11,
              vertical: mac ? 3 : 7,
            ),
            horizontalTitleGap: mac ? 9 : 11,
            leading: group
                ? CircleAvatar(
                    radius: mac ? 16 : 19,
                    backgroundColor: selected
                        ? colors.surface
                        : colors.primaryContainer,
                    child: Icon(
                      CupertinoIcons.person_2_fill,
                      color: colors.primary,
                      size: compassActionIconSize,
                    ),
                  )
                : StudentAvatar(
                    name: name,
                    radius: mac ? 16 : 19,
                    backgroundColor: selected
                        ? colors.surface
                        : Color.alphaBlend(
                            colors.primary.withValues(alpha: .11),
                            colors.surface,
                          ),
                  ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: headline,
                      fontSize: mac ? 13.5 : null,
                      letterSpacing: mac ? 0 : null,
                      fontVariations: [
                        FontVariation('wght', unread || selected ? 580 : 480),
                      ],
                    ),
                  ),
                ),
                if (time != null) ...[
                  const SizedBox(width: 5),
                  Text(
                    time!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: secondary,
                      fontSize: mac ? 11 : null,
                      letterSpacing: mac ? 0 : null,
                    ),
                  ),
                ],
                if (unread) ...[
                  const SizedBox(width: 5),
                  Icon(
                    Icons.circle,
                    size: 6,
                    color: onHighlight ? Colors.white : colors.primary,
                    semanticLabel: 'Unread',
                  ),
                ],
              ],
            ),
            subtitle: preview == null && !pinned && !muted
                ? null
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (pinned)
                        Padding(
                          padding: const EdgeInsets.only(right: 4, top: 3),
                          child: Icon(
                            CupertinoIcons.pin_fill,
                            size: 11,
                            color: secondary,
                            semanticLabel: 'Pinned',
                          ),
                        ),
                      if (muted)
                        Padding(
                          padding: const EdgeInsets.only(right: 4, top: 3),
                          child: Icon(
                            CupertinoIcons.bell_slash,
                            size: 11,
                            color: secondary,
                            semanticLabel: 'Muted',
                          ),
                        ),
                      if (preview != null)
                        Expanded(
                          child: Text(
                            preview!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: secondary,
                              fontSize: mac ? 12 : null,
                              height: mac ? 1.25 : null,
                              letterSpacing: mac ? 0 : null,
                            ),
                          ),
                        ),
                    ],
                  ),
            onTap: onTap,
            onLongPress: onActions,
          ),
        ),
      ),
    );
  }
}

CupertinoPageRoute<void> chatRoute(WidgetBuilder builder) =>
    CupertinoPageRoute<void>(builder: builder);

AppBar chatAppBar(
  BuildContext context, {
  required String name,
  required bool embedded,
  VoidCallback? onTitlePressed,
  List<Widget> actions = const [],
}) => AppBar(
  automaticallyImplyLeading: !embedded,
  centerTitle: false,
  toolbarHeight: usesMacChatLayout ? 44 : (embedded ? 52 : 56),
  backgroundColor: chatCanvasColor(context),
  titleSpacing: embedded ? 18 : 0,
  title: GestureDetector(
    onTap: onTitlePressed,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        StudentAvatar(name: name, radius: usesMacChatLayout ? 13 : 15),
        const SizedBox(width: 9),
        Flexible(
          child: Text(
            name,
            style: usesMacChatLayout
                ? _macChatText(
                    Theme.of(context).textTheme.titleMedium,
                    weight: 560,
                  )
                : Theme.of(context).textTheme.titleLarge,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        ),
      ],
    ),
  ),
  actions: actions,
  bottom: const PreferredSize(
    preferredSize: Size.fromHeight(1),
    child: Divider(),
  ),
);

Color? chatCanvasColor(BuildContext context) {
  if (!usesMacChatLayout) return null;
  return Theme.of(context).brightness == Brightness.dark
      ? const Color(0xff191a1e)
      : const Color(0xfffcfcfd);
}

TextStyle? _macChatText(TextStyle? style, {double weight = 440}) =>
    style?.copyWith(
      fontSize: 13.5,
      height: 1.34,
      letterSpacing: 0,
      fontVariations: [FontVariation('wght', weight)],
    );

Widget chatTypingNotice(BuildContext context, List<String> names) {
  final label = switch (names.length) {
    0 => null,
    1 => '${names.first} is typing…',
    2 => '${names[0]} and ${names[1]} are typing…',
    _ => '${names.first} and ${names.length - 1} others are typing…',
  };
  final theme = Theme.of(context);
  final notice = label == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Semantics(
              liveRegion: true,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        );
  if (MediaQuery.disableAnimationsOf(context)) return notice;
  return AnimatedSize(
    duration: const Duration(milliseconds: 180),
    curve: Curves.easeOutCubic,
    child: notice,
  );
}

class ChatInputBar extends StatelessWidget {
  const ChatInputBar({
    super.key,
    required this.controller,
    required this.focus,
    required this.onKeyEvent,
    required this.onSend,
    required this.maxLength,
    required this.editing,
    required this.sending,
    required this.hasPhoto,
    required this.sentCount,
    this.onChanged,
    this.onAttach,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final KeyEventResult Function(FocusNode, KeyEvent) onKeyEvent;
  final VoidCallback onSend;
  final int maxLength, sentCount;
  final bool editing, sending, hasPhoto;
  final ValueChanged<String>? onChanged;
  final ValueChanged<BuildContext>? onAttach;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mac = usesMacChatLayout;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final motion = reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 130);
    return Row(
      children: [
        if (!editing) ...[
          Builder(
            builder: (anchor) => IconButton.filledTonal(
              tooltip: 'Add attachment',
              style: IconButton.styleFrom(
                backgroundColor: colors.surfaceContainerLow,
                foregroundColor: colors.onSurface,
                minimumSize: Size.square(mac ? 34 : 44),
                padding: mac ? EdgeInsets.zero : null,
                tapTargetSize: mac ? MaterialTapTargetSize.shrinkWrap : null,
              ),
              onPressed: sending || onAttach == null
                  ? null
                  : () => onAttach!(anchor),
              icon: const Icon(
                CupertinoIcons.plus,
                size: compassActionIconSize,
              ),
            ),
          ),
          const SizedBox(width: 7),
        ],
        Expanded(
          child: CompassGlass(
            radius: BorderRadius.circular(mac ? 18 : 24),
            child: Row(
              children: [
                Expanded(
                  child: Focus(
                    canRequestFocus: false,
                    onKeyEvent: onKeyEvent,
                    child: TextField(
                      controller: controller,
                      focusNode: focus,
                      onChanged: onChanged,
                      maxLength: maxLength,
                      minLines: 1,
                      maxLines: 5,
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.send,
                      onEditingComplete: () {},
                      onSubmitted: (_) => onSend(),
                      style: mac
                          ? _macChatText(theme.textTheme.bodyLarge)
                          : null,
                      decoration: InputDecoration(
                        hintText: 'Message',
                        counterText: '',
                        filled: false,
                        contentPadding: mac
                            ? const EdgeInsets.fromLTRB(12, 8, 4, 8)
                            : const EdgeInsets.fromLTRB(14, 11, 4, 11),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 3),
                  child: SizedBox(
                    height: mac ? 34 : 46,
                    width: mac ? 34 : null,
                    child: Center(
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: controller,
                        builder: (context, value, _) {
                          final ready =
                              value.text.trim().isNotEmpty || hasPhoto;
                          return TweenAnimationBuilder<double>(
                            key: ValueKey(sentCount),
                            tween: Tween(
                              begin: reducedMotion || sentCount == 0
                                  ? 1.0
                                  : 0.0,
                              end: 1.0,
                            ),
                            duration: reducedMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 320),
                            builder: (context, progress, _) => _sendButton(
                              colors,
                              mac: mac,
                              ready: ready,
                              progress: progress,
                              showDuration: motion,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _sendButton(
    ColorScheme colors, {
    required bool mac,
    required bool ready,
    required double progress,
    required Duration showDuration,
  }) {
    final confirming = progress < 1 && !sending && !editing;
    final bounce = confirming ? math.sin(math.pi * progress) : 0.0;
    final fade = Curves.easeIn.transform(progress);
    final button = IconButton.filled(
      tooltip: editing ? 'Save edit' : 'Send message',
      onPressed: ready && !sending ? onSend : null,
      style: IconButton.styleFrom(
        backgroundColor: mac ? macChatAccent : null,
        foregroundColor: mac ? Colors.white : null,
        disabledBackgroundColor: confirming
            ? Color.lerp(
                mac ? macChatAccent : colors.primary,
                colors.onSurface.withValues(alpha: .12),
                fade,
              )
            : null,
        disabledForegroundColor: confirming
            ? Color.lerp(
                mac ? Colors.white : colors.onPrimary,
                colors.onSurface.withValues(alpha: .38),
                fade,
              )
            : null,
        minimumSize: Size.square(mac ? 26 : 34),
        fixedSize: mac ? const Size.square(26) : null,
        padding: EdgeInsets.zero,
        tapTargetSize: mac ? MaterialTapTargetSize.shrinkWrap : null,
      ),
      icon: sending
          ? const SizedBox.square(
              dimension: 15,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Transform.translate(
              offset: Offset(0, -6 * bounce),
              child: Icon(
                editing
                    ? CupertinoIcons.check_mark
                    : mac
                    ? Icons.arrow_upward_rounded
                    : CupertinoIcons.arrow_up,
                size: compassActionIconSize,
              ),
            ),
    );
    if (!mac) return button;
    final visible = ready || sending || confirming;
    return AnimatedScale(
      scale: visible ? 1 : .84,
      duration: showDuration,
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: showDuration,
        child: button,
      ),
    );
  }
}

class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.own,
    required this.child,
    this.quote,
    this.reactions = const [],
  });

  final bool own;
  final Widget child;
  final ChatQuote? quote;
  final List<String> reactions;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final mac = usesMacChatLayout;
    final hasReactionBadge = mac && reactions.isNotEmpty;
    final fill = own
        ? (mac ? macChatAccent : colors.primaryContainer)
        : mac
        ? (colors.brightness == Brightness.dark
              ? const Color(0xff2d3036)
              : const Color(0xffeef0f4))
        : colors.surfaceContainerHigh;
    final bubble = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(mac ? 16 : 19),
        color: fill,
      ),
      child: Padding(
        padding: mac
            ? const EdgeInsets.symmetric(horizontal: 11, vertical: 7)
            : const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [if (!mac) ?quote, child],
        ),
      ),
    );
    final message = hasReactionBadge
        ? Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                bubble,
                PositionedDirectional(
                  top: -12,
                  end: 5,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: macChatAccent,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: colors.surface, width: 1.5),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Text(
                        reactions.join(' '),
                        style: const TextStyle(fontSize: 12, height: 1),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          )
        : bubble;
    final presentation = mac && quote != null
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: own
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [quote!, message],
          )
        : message;
    return LayoutBuilder(
      builder: (context, size) => Align(
        alignment: own
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: math.min(mac ? 465 : 480, size.maxWidth * .84),
          ),
          child: presentation,
        ),
      ),
    );
  }
}

TextStyle? chatMessageStyle(BuildContext context, bool own) {
  final body = Theme.of(context).textTheme.bodyLarge;
  if (!usesMacChatLayout) return body;
  return _macChatText(body)?.copyWith(color: own ? Colors.white : null);
}

class ChatQuote extends StatelessWidget {
  const ChatQuote({
    super.key,
    required this.name,
    required this.text,
    this.icon = CupertinoIcons.reply,
    this.trailing,
  });

  final String name, text;
  final IconData icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mac = usesMacChatLayout;
    final quoteText = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall,
        ),
        Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: EdgeInsets.fromLTRB(10, 7, trailing == null ? 10 : 3, 7),
      decoration: BoxDecoration(
        color: mac
            ? theme.colorScheme.surfaceContainerLow
            : theme.colorScheme.surface.withValues(alpha: .72),
        border: mac
            ? Border.all(color: theme.colorScheme.outlineVariant)
            : null,
        borderRadius: BorderRadius.circular(mac ? 13 : 9),
      ),
      child: mac
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: compassActionIconSize,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Flexible(child: quoteText),
                ?trailing,
              ],
            )
          : quoteText,
    );
  }
}

Widget chatComposerContext({
  required String title,
  required String text,
  required bool editing,
  required VoidCallback? onClose,
}) {
  final close = IconButton(
    tooltip: editing ? 'Cancel edit' : 'Cancel reply',
    onPressed: onClose,
    icon: const Icon(CupertinoIcons.xmark_circle, size: compassActionIconSize),
  );
  if (!usesMacChatLayout) {
    return Row(
      children: [
        Expanded(
          child: ChatQuote(name: title, text: text),
        ),
        close,
      ],
    );
  }
  return Align(
    alignment: AlignmentDirectional.centerStart,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: ChatQuote(
        name: title,
        text: text,
        icon: editing ? CupertinoIcons.pencil : CupertinoIcons.reply,
        trailing: close,
      ),
    ),
  );
}

class ChatPhoto extends StatelessWidget {
  const ChatPhoto({super.key, required this.data, this.preview = false});

  final String data;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final photo = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.memory(
        base64Decode(data),
        width: preview ? 66 : 224,
        height: preview ? 66 : null,
        fit: preview ? BoxFit.cover : BoxFit.contain,
        errorBuilder: (_, _, _) => const Text('Photo unavailable'),
      ),
    );
    if (preview) return photo;
    return GestureDetector(
      onTap: () => showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660, maxHeight: 560),
            child: InteractiveViewer(child: photo),
          ),
        ),
      ),
      child: photo,
    );
  }
}

Future<void> showChatEditHistory(BuildContext context, List<String> history) =>
    showModalBottomSheet<void>(
      context: context,
      constraints: const BoxConstraints(maxWidth: 540),
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => ContentColumn(
        children: [
          Text('Edit history', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 14),
          for (final version in history.reversed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SelectableText(version),
            ),
        ],
      ),
    );

typedef ChatAction = ({String label, IconData icon, VoidCallback run});

Future<void> showChatActions(
  BuildContext context, {
  required List<ChatAction> actions,
  ValueChanged<String>? onReact,
  String? selectedReaction,
  bool alignTrailing = false,
}) async {
  if (actions.isEmpty && onReact == null) return;
  final box = context.findRenderObject();
  final viewport = MediaQuery.sizeOf(context);
  final anchor = box is RenderBox
      ? box.localToGlobal(Offset.zero) & box.size
      : Offset.zero & viewport;
  final point = Offset(
    alignTrailing ? anchor.right : anchor.left,
    anchor.center.dy,
  );
  final value = await showMenu<String>(
    context: context,
    position: RelativeRect.fromSize(Rect.fromPoints(point, point), viewport),
    constraints: const BoxConstraints(minWidth: 210, maxWidth: 280),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    items: [
      if (onReact != null)
        PopupMenuItem<String>(
          enabled: false,
          padding: const EdgeInsets.symmetric(horizontal: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final reaction in chatReactions.entries)
                Builder(
                  builder: (menuContext) => SizedBox(
                    width: 36,
                    height: 44,
                    child: IconButton(
                      tooltip: reaction.value,
                      padding: EdgeInsets.zero,
                      style: selectedReaction == reaction.key
                          ? IconButton.styleFrom(
                              backgroundColor: Theme.of(menuContext)
                                  .colorScheme
                                  .primaryContainer,
                            )
                          : null,
                      onPressed: () => Navigator.pop(menuContext, reaction.key),
                      icon: Text(
                        reaction.key,
                        style: const TextStyle(fontSize: 18),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      for (final (index, action) in actions.indexed)
        PopupMenuItem<String>(
          value: '$index',
          height: 42,
          child: Row(
            children: [
              Icon(action.icon, size: compassActionIconSize),
              const SizedBox(width: 10),
              Flexible(child: Text(action.label)),
            ],
          ),
        ),
    ],
  );
  if (value == null || !context.mounted) return;
  if (chatReactions.containsKey(value)) {
    onReact?.call(value);
  } else if (int.tryParse(value) case final index?) {
    actions[index].run();
  }
}
