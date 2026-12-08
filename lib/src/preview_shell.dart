import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart'
    show HapticFeedback, LogicalKeyboardKey, SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_ui.dart';
import 'chat_components.dart' show chatRoute, chatSplitWidth, usesMacChatLayout;
import 'activity_pages.dart';
import 'compass_backdrop.dart';
import 'community_feed.dart';
import 'community_models.dart';
import 'community_profile.dart';
import 'culture_page.dart';
import 'data/school_post_categories.dart';
import 'data/school_post_review.dart';
import 'data/schoolwork.dart';
import 'data/friend_repository.dart';
import 'data/school_chat_unread.dart';
import 'data/school_chat_repository.dart';
import 'demo_chat_page.dart';
import 'live_calendar_service.dart';
import 'school_calendar_card.dart';
import 'school_calendar_data.dart';
import 'school_demo.dart';
import 'school_chat_page.dart';
import 'school_pages.dart';
import 'school_people_directory.dart';
import 'schoolwork_page.dart';
import 'firebase/compass_remote.dart';
import 'firebase/compass_scope.dart';

enum _Destination {
  academics('Academics', CupertinoIcons.book, CupertinoIcons.book_fill),
  community('Community', CupertinoIcons.person_2, CupertinoIcons.person_2_fill),
  resources(
    'Resources',
    CupertinoIcons.square_grid_2x2,
    CupertinoIcons.square_grid_2x2_fill,
  );

  const _Destination(this.label, this.icon, this.activeIcon);
  final String label;
  final IconData icon, activeIcon;
}

class PreviewShell extends StatefulWidget {
  const PreviewShell({
    super.key,
    required this.school,
    required this.themeMode,
    required this.onChangeTheme,
    required this.cultureReadIds,
    required this.onToggleCultureRead,
    required this.friendIds,
    required this.onAddFriend,
    required this.ucInterest,
    required this.onUcInterestChanged,
    required this.completedByRequirement,
    required this.onAdjustRequirementCompleted,
    required this.calendar,
    required this.onSaveCalendar,
    required this.community,
    required this.accountEmail,
    required this.onLogout,
    this.onRequestDeletion,
    this.schoolSignInSettings,
    required this.localPreferences,
    required this.initialSaved,
  });
  final DemoSchool school;
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode) onChangeTheme;
  final Set<String> cultureReadIds, friendIds;
  final Future<void> Function(String) onToggleCultureRead, onAddFriend;
  final bool ucInterest;
  final Future<void> Function(bool) onUcInterestChanged;
  final Map<String, int> completedByRequirement;
  final Future<void> Function(DemoCreditRequirement, int)
  onAdjustRequirementCompleted;
  final ImportedSchoolCalendar? calendar;
  final Future<void> Function(ImportedSchoolCalendar?) onSaveCalendar;
  final CommunityController community;
  final String accountEmail;
  final Future<void> Function() onLogout;
  final Future<void> Function(String receipt)? onRequestDeletion;
  final WidgetBuilder? schoolSignInSettings;
  final SharedPreferencesAsync localPreferences;
  final Map<String, Object?> initialSaved;
  @override
  State<PreviewShell> createState() => _PreviewShellState();
}

class _PreviewShellState extends State<PreviewShell>
    with SingleTickerProviderStateMixin {
  _Destination _selected = _Destination.academics;
  late final _demoSchoolwork = SchoolworkRepository.demo(
    widget.localPreferences,
    widget.school.id,
    widget.accountEmail,
  ).demoView(SchoolworkRole.student);
  late final _demoPostCategories = DemoSchoolPostCategories(
    widget.localPreferences,
    widget.school.id,
    () => false,
  );
  late final _demoPostReview = DemoSchoolPostReview(
    widget.localPreferences,
    widget.community,
    'compass.demo.postReview.${widget.school.id}.${widget.accountEmail}',
  );
  StreamSubscription<List<SchoolPostCategory>>? _categoryUpdates;
  final _officialRooms = ValueNotifier<List<SchoolChatRoom>>(const []);
  StreamSubscription<List<SchoolChatRoom>>? _officialRoomUpdates, _roomUpdates;
  StreamSubscription<List<SchoolFriendRequest>>? _friendUpdates;
  Set<String> _groupIds = {}, _directIds = {};
  SchoolChatUnread? _unread;
  final _arrivalSurface = GlobalKey();
  final _chatAnchor = GlobalKey();
  Offset? _arrivalTarget;
  String? _lastConversation;
  bool _chatOpen = false;
  late final _arrival = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  );
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _remote = CompassScope.maybeOf(context);
      _remote?.notice.addListener(_onSyncNotice);
      if (_remote case final remote?) _watchUnread(remote);
      _remote?.chatPush.listen(
        onMessage: (message) {
          if (mounted && !_chatOpen) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(message),
                action: SnackBarAction(label: 'Messages', onPressed: _openChat),
              ),
            );
          }
        },
        onOpen: () {
          if (mounted) unawaited(_openChat());
        },
      );
      final categories = _categoryRepository(_remote);
      _categoryUpdates = categories?.watch().listen(
        (items) => widget.community.postCategories = items,
        onError: (Object _) {},
      );
      _startArrival();
      _refreshSection(_selected);
    });
  }

  void _watchUnread(CompassRemote remote) {
    _unread = SchoolChatUnread(
      remote.chat,
      remote.moderation,
      widget.localPreferences,
      widget.school.id,
    );
    _friendUpdates = remote.friends.watchRequests().listen((requests) {
      _directIds = {
        for (final request in requests)
          if (request.status == FriendRequestStatus.accepted)
            request.otherUid(remote.uid),
      };
      _unread?.watch({..._directIds, ..._groupIds});
    }, onError: (Object _) {});
    _officialRoomUpdates = remote.watchOfficialChatRooms().listen((rooms) {
      _officialRooms.value = rooms;
      unawaited(_roomUpdates?.cancel());
      _roomUpdates = remote.groups.watchRooms(rooms).listen((rooms) {
        _groupIds = rooms.map((room) => room.id).toSet();
        _unread?.watch({..._directIds, ..._groupIds});
      }, onError: (Object _) {});
    });
    setState(() {});
  }

  SchoolPostCategories? _categoryRepository(CompassRemote? remote) =>
      remote?.postCategories ??
      (widget.school.isRegistered ? null : _demoPostCategories);

  void _startArrival() {
    final surface =
        _arrivalSurface.currentContext?.findRenderObject() as RenderBox?;
    final anchor = _chatAnchor.currentContext?.findRenderObject() as RenderBox?;
    if (MediaQuery.disableAnimationsOf(context) ||
        surface == null ||
        anchor == null ||
        !anchor.hasSize) {
      _arrival.value = 1;
      return;
    }
    _arrivalTarget = surface.globalToLocal(
      anchor.localToGlobal(anchor.size.center(Offset.zero)),
    );
    _arrival.forward();
  }

  @override
  void dispose() {
    _remote?.notice.removeListener(_onSyncNotice);
    unawaited(_categoryUpdates?.cancel());
    unawaited(_officialRoomUpdates?.cancel());
    unawaited(_roomUpdates?.cancel());
    unawaited(_friendUpdates?.cancel());
    _officialRooms.dispose();
    _unread?.dispose();
    _demoPostCategories.dispose();
    if (!widget.school.isRegistered) _demoPostReview.dispose();
    _arrival.dispose();
    super.dispose();
  }

  CompassRemote? _remote;

  void _onSyncNotice() {
    final message = _remote?.notice.value;
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _select(_Destination destination) {
    if (destination == _selected) return;
    _selectionFeedback();
    setState(() => _selected = destination);
    _refreshSection(destination);
  }

  void _selectionFeedback() {
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android)) {
      unawaited(HapticFeedback.selectionClick());
    }
  }

  void _refreshSection(_Destination destination) {
    final remote = _remote ?? CompassScope.maybeOf(context);
    if (destination == _Destination.community) {
      unawaited(remote?.refreshPosts(force: true));
    }
  }

  Future<void> _openFriends(BuildContext context) {
    final remote = CompassScope.maybeOf(context);
    if (remote != null) {
      return openSchoolPeopleDirectory(
        context,
        schoolName: shortSchoolName(widget.school),
        repository: remote.friends,
        moderation: remote.moderation,
        onOpenChat: (context, uid, name) => openSchoolConversation(
          context,
          chat: remote.chat,
          peerId: uid,
          peerName: name,
          moderation: remote.moderation,
          onRead: _unread?.markRead,
        ),
      );
    }
    return openDemoContactDirectory(
      context,
      community: widget.community,
      onMessage: (person) async {
        final chat = await openOrCreateDemoChat(
          widget.community,
          person.uid,
          person.name,
        );
        if (!mounted) return;
        _lastConversation = chat.id;
        await _openChat(openSelection: true);
      },
    );
  }

  void _profile() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (profileContext) => CommunityProfilePage(
        c: widget.community,
        email: widget.accountEmail,
        themeMode: widget.themeMode,
        onChangeTheme: widget.onChangeTheme,
        onLogout: () async {
          await _remote?.chatPush.disconnect();
          await widget.onLogout();
        },
        onRequestDeletion: widget.onRequestDeletion,
        schoolSignInSettings: widget.schoolSignInSettings,
        cloudBacked: CompassScope.maybeOf(context) != null,
        review: _postReview(CompassScope.maybeOf(context)),
        showDemoReview: !widget.school.isRegistered,
        chatPush: _remote?.chatPush,
        onOpenFriends: () => _openFriends(profileContext),
      ),
    ),
  );

  void _openCalendar() {
    final promptKey = calendarPromptKey(widget.school.id, widget.accountEmail);
    final schoolId = widget.school.id;
    final saveCalendar = widget.onSaveCalendar;
    final preferences = widget.localPreferences;
    final saved = widget.initialSaved;
    var calendar = widget.calendar;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => StatefulBuilder(
          builder: (context, refresh) => Scaffold(
            appBar: AppBar(title: const Text('School calendar')),
            body: ContentColumn(
              children: [
                SchoolCalendarCard(
                  schoolId: schoolId,
                  calendar: calendar,
                  onSaveCalendar: (next) async {
                    await saveCalendar(next);
                    if (context.mounted) refresh(() => calendar = next);
                  },
                  promptOnOpen: saved[promptKey] != true,
                  onPrompted: () async {
                    await preferences.setBool(promptKey, true);
                    saved[promptKey] = true;
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openGraduation() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => GraduationRequirementsPage(
        school: widget.school,
        ucInterest: widget.ucInterest,
        completedByRequirement: widget.completedByRequirement,
        onAdjustCompleted: widget.onAdjustRequirementCompleted,
        onUcInterestChanged: widget.onUcInterestChanged,
      ),
    ),
  );

  Widget _chatPage(
    BuildContext context,
    CompassRemote? remote, {
    required VoidCallback onClose,
  }) {
    void rememberConversation(String id) => _lastConversation = id;
    return remote == null
        ? DemoChatPage(
            community: widget.community,
            school: widget.school,
            friendIds: widget.friendIds,
            onAddFriend: widget.onAddFriend,
            onClose: onClose,
            initialConversation: _lastConversation,
            onSelectConversation: rememberConversation,
          )
        : ValueListenableBuilder<List<SchoolChatRoom>>(
            valueListenable: _officialRooms,
            builder: (context, rooms, _) => SchoolChatPage(
              friends: remote.friends,
              chat: remote.chat,
              rooms: rooms,
              onRead: _unread?.markRead,
              groups: remote.groups,
              moderation: remote.moderation,
              localPreferences: widget.localPreferences,
              onAddFriend: () => _openFriends(context),
              onClose: onClose,
              initialConversation: _lastConversation,
              onSelectConversation: rememberConversation,
            ),
          );
  }

  Future<void> _openChat({bool openSelection = false}) async {
    if (_chatOpen) return;
    _chatOpen = true;
    final remote = CompassScope.maybeOf(context);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final navigator = Navigator.of(context);
    _selectionFeedback();
    Widget buildChat(BuildContext context) {
      final threadId = _lastConversation;
      if (openSelection &&
          remote == null &&
          !usesMacChatLayout &&
          MediaQuery.sizeOf(context).width < chatSplitWidth &&
          threadId != null) {
        return ConversationPage(c: widget.community, threadId: threadId);
      }
      void close() => Navigator.of(context).pop();
      return CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): close},
        child: FocusScope(
          autofocus: true,
          child: Scaffold(
            body: SafeArea(
              top: !usesMacChatLayout,
              child: _chatPage(context, remote, onClose: close),
            ),
          ),
        ),
      );
    }

    final route = !usesMacChatLayout && !reducedMotion
        ? chatRoute(buildChat)
        : PageRouteBuilder<void>(
            transitionDuration: reducedMotion
                ? Duration.zero
                : const Duration(milliseconds: 220),
            reverseTransitionDuration: reducedMotion
                ? Duration.zero
                : const Duration(milliseconds: 170),
            pageBuilder: (context, _, _) => buildChat(context),
            transitionsBuilder: (context, animation, _, child) {
              final progress = animation.drive(
                CurveTween(curve: Curves.easeOutCubic),
              );
              return FadeTransition(
                opacity: progress,
                child: SlideTransition(
                  position: progress.drive(
                    Tween(begin: const Offset(0, .02), end: Offset.zero),
                  ),
                  child: child,
                ),
              );
            },
          );
    try {
      await navigator.push(route);
      await route.completed;
    } finally {
      _chatOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.community,
    builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final remote = CompassScope.maybeOf(context);
      final schoolwork =
          remote?.schoolwork ??
          (widget.school.isRegistered ? null : _demoSchoolwork);
      Widget page() => switch (_selected) {
        _Destination.community => CommunityFeed(
          community: widget.community,
          friendIds: widget.friendIds,
          onAddFriend: remote == null ? widget.onAddFriend : null,
          onRefreshPhotos: remote == null
              ? null
              : () => remote.refreshPosts(force: true),
          submitGalleryPost: remote?.submitGalleryPost,
          postReview: _postReview(remote),
          gallerySubmissions: remote?.gallerySubmissions,
          onOpenCalendar: _openCalendar,
          onOpenContact: () => _openFriends(context),
          newcomerSection: _FirstWeek(
            onCalendar: _openCalendar,
            onAdviser: () => openFacultyDirectory(
              context,
              school: widget.school,
              readIds: widget.cultureReadIds,
              onToggleRead: widget.onToggleCultureRead,
            ),
            onClubs: () => openActivityDirectory(
              context,
              school: widget.school,
              community: widget.community,
              friendIds: widget.friendIds,
              onAddFriend: remote == null ? widget.onAddFriend : null,
              clubs: true,
            ),
            onClassmates: () => _openFriends(context),
            sampleClassmates: remote == null,
          ),
        ),
        _Destination.resources => SchoolResourcesPage(
          school: widget.school,
          readIds: widget.cultureReadIds,
          onToggleRead: widget.onToggleCultureRead,
          repository: remote?.resources,
          onOpenGraduation: _openGraduation,
        ),
        _Destination.academics => AcademicsPage(
          repository: schoolwork,
          calendar: widget.calendar,
        ),
      };
      return LayoutBuilder(
        builder: (context, size) {
          final compactCampus =
              size.maxWidth < chatSplitWidth ||
              (!usesMacChatLayout &&
                  MediaQuery.sizeOf(context).shortestSide < 480);
          final wide = size.maxWidth >= 760 && !compactCampus;
          final content = KeyedSubtree(
            key: PageStorageKey(_selected),
            child: page(),
          );
          final avatar = StudentAvatar(
            name: widget.community.profile.name,
            photo: widget.community.profile.avatar,
            radius: wide ? 16 : 13,
          );
          final badgeSize = compactCampus ? 48.0 : 56.0;
          final scaffold = Scaffold(
            backgroundColor: Colors.transparent,
            extendBody: !wide,
            body: SafeArea(
              bottom: wide,
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _DesktopNavigation(
                          selected: _selected,
                          width: size.maxWidth >= 1200 ? 176 : 160,
                          onSelected: _select,
                          avatar: avatar,
                          onProfile: _profile,
                        ),
                        VerticalDivider(width: 1, color: colors.outlineVariant),
                        Expanded(child: content),
                      ],
                    )
                  : Builder(
                      builder: (context) => Stack(
                        children: [
                          Positioned.fill(child: content),
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: MediaQuery.paddingOf(context).bottom,
                            height: 12,
                            child: IgnorePointer(
                              key: const ValueKey('campus-scroll-edge'),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      colors.surface.withValues(alpha: 0),
                                      colors.surface.withValues(alpha: .20),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
            bottomNavigationBar: wide
                ? null
                : _CampusTabs(
                    selected: _selected,
                    onSelected: _select,
                    avatar: avatar,
                    onProfile: _profile,
                  ),
            floatingActionButton: SizedBox.square(
              key: _chatAnchor,
              dimension: badgeSize,
              child: AnimatedBuilder(
                animation: _arrival,
                builder: (context, child) => Opacity(
                  opacity: MediaQuery.disableAnimationsOf(context)
                      ? 1
                      : ((_arrival.value - .92) / .08).clamp(0.0, 1.0),
                  child: child,
                ),
                child: FloatingActionButton(
                  heroTag: null,
                  tooltip: 'Open chat',
                  onPressed: _openChat,
                  backgroundColor: Colors.transparent,
                  elevation: 2,
                  shape: const CircleBorder(),
                  child: ExcludeSemantics(
                    child: ListenableBuilder(
                      listenable: Listenable.merge([_unread]),
                      builder: (context, _) {
                        final unread =
                            _unread?.value ??
                            widget.community.threads.any(
                              (thread) =>
                                  !thread.archived &&
                                  !thread.left &&
                                  thread.unread > 0,
                            );
                        return Badge(
                          key: const ValueKey('chat-unread-badge'),
                          isLabelVisible: unread,
                          smallSize: 12,
                          backgroundColor: const Color(0xFFE53935),
                          child: SchoolMark.badge(
                            key: const ValueKey('chat-school-mark'),
                            school: widget.school,
                            size: badgeSize,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          );
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: _themeOverlay(context),
            child: SizedBox.expand(
              key: _arrivalSurface,
              child: AnimatedBuilder(
                animation: _arrival,
                child: scaffold,
                builder: (context, child) {
                  final phase = MediaQuery.disableAnimationsOf(context)
                      ? 1.0
                      : _arrival.value;

                  final center = Offset(
                    size.maxWidth / 2,
                    size.maxHeight / 2 - 18,
                  );
                  final travel = Curves.easeInOutCubic.transform(
                    ((phase - .22) / .78).clamp(0.0, 1.0),
                  );
                  final current = Offset.lerp(
                    center,
                    _arrivalTarget ?? center,
                    travel,
                  )!;
                  final markSize = 104 + (badgeSize - 104) * travel;
                  final cover =
                      1 -
                      Curves.easeOutCubic.transform(
                        ((phase - .28) / .61).clamp(0.0, 1.0),
                      );
                  return ColoredBox(
                    color: colors.surface,
                    child: Stack(
                      children: [
                        IgnorePointer(
                          ignoring: phase < 1,
                          child: ExcludeSemantics(
                            excluding: phase < 1,
                            child: child!,
                          ),
                        ),
                        if (phase < 1)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: Opacity(
                                opacity: cover,
                                child: ColoredBox(
                                  color: colors.surface,
                                  child: CompassBackdrop.school(
                                    schoolColor: widget.school.brandColor,
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (phase < .58)
                          Positioned(
                            top: center.dy + 67,
                            left: 26,
                            right: 26,
                            child: Opacity(
                              opacity: (1 - (phase - .15) / .43).clamp(
                                0.0,
                                1.0,
                              ),
                              child: Text(
                                widget.school.name,
                                textAlign: TextAlign.center,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall,
                              ),
                            ),
                          ),
                        if (phase < 1)
                          Positioned(
                            left: current.dx - markSize / 2,
                            top: current.dy - markSize / 2,
                            child: IgnorePointer(
                              child: Opacity(
                                opacity: (1 - (phase - .92) / .08).clamp(
                                  0.0,
                                  1.0,
                                ),
                                child: SchoolMark.badge(
                                  key: const ValueKey('arriving-school-mark'),
                                  school: widget.school,
                                  size: markSize,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          );
        },
      );
    },
  );

  SystemUiOverlayStyle _themeOverlay(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? SystemUiOverlayStyle.light
      : SystemUiOverlayStyle.dark;

  SchoolPostReview? _postReview(CompassRemote? remote) =>
      remote?.postReview ??
      (widget.school.isRegistered ? null : _demoPostReview);
}

class _CampusTabs extends StatelessWidget {
  const _CampusTabs({
    required this.selected,
    required this.onSelected,
    required this.avatar,
    required this.onProfile,
  });

  final _Destination selected;
  final ValueChanged<_Destination> onSelected;
  final Widget avatar;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      key: const ValueKey('campus-bottom-navigation'),
      color: Colors.transparent,
      child: CompassGlass(
        radius: const BorderRadius.vertical(top: Radius.circular(18)),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                for (final destination in _Destination.values)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: selected == destination,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => onSelected(destination),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: selected == destination
                                      ? colors.primary.withValues(alpha: .12)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: SizedBox(
                                  width: 48,
                                  height: 28,
                                  child: Icon(
                                    selected == destination
                                        ? destination.activeIcon
                                        : destination.icon,
                                    color: selected == destination
                                        ? colors.primary
                                        : colors.onSurfaceVariant,
                                    size: compassActionIconSize,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                destination.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 11,
                                  letterSpacing: 0,
                                  fontWeight: selected == destination
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: selected == destination
                                      ? colors.primary
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: Tooltip(
                    message: 'Personal center',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: onProfile,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(height: 28, child: Center(child: avatar)),
                            const SizedBox(height: 2),
                            Text(
                              'Profile',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 11,
                                letterSpacing: 0,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FirstWeek extends StatelessWidget {
  const _FirstWeek({
    required this.onCalendar,
    required this.onAdviser,
    required this.onClubs,
    required this.onClassmates,
    required this.sampleClassmates,
  });

  final VoidCallback onCalendar, onAdviser, onClubs, onClassmates;
  final bool sampleClassmates;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          key: const PageStorageKey('first-week'),
          shape: const Border(),
          collapsedShape: const Border(),
          leading: const Icon(Icons.explore_outlined),
          title: Text('First week', style: theme.textTheme.titleMedium),
          childrenPadding: const EdgeInsets.only(bottom: 8),
          children: [
            for (final action in [
              (
                icon: Icons.event_outlined,
                label: 'Check the school calendar',
                open: onCalendar,
              ),
              (
                icon: Icons.door_front_door_outlined,
                label: 'Find an adviser or classroom',
                open: onAdviser,
              ),
              (
                icon: Icons.groups_outlined,
                label: 'Find a club',
                open: onClubs,
              ),
              (
                icon: Icons.person_add_alt_outlined,
                label: sampleClassmates
                    ? 'Meet sample classmates'
                    : 'Connect with school members',
                open: onClassmates,
              ),
            ])
              ListTile(
                leading: Icon(action.icon, size: 20),
                title: Text(action.label),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: action.open,
              ),
          ],
        ),
      ),
    );
  }
}

class _DesktopNavigation extends StatelessWidget {
  const _DesktopNavigation({
    required this.selected,
    required this.width,
    required this.onSelected,
    required this.avatar,
    required this.onProfile,
  });
  final _Destination selected;
  final double width;
  final ValueChanged<_Destination> onSelected;
  final Widget avatar;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SizedBox(
      key: const ValueKey('desktop-navigation'),
      width: width,
      child: Material(
        color: colors.surfaceContainerLow.withValues(alpha: .75),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 0),
          child: Column(
            children: [
              for (final destination in _Destination.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Semantics(
                    selected: destination == selected,
                    button: true,
                    child: Material(
                      color: destination == selected
                          ? colors.onSurface.withValues(alpha: .085)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      child: InkWell(
                        onTap: () => onSelected(destination),
                        borderRadius: BorderRadius.circular(9),
                        child: SizedBox(
                          height: 41,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Row(
                              children: [
                                Icon(
                                  destination.icon,
                                  size: compassActionIconSize,
                                  color: destination == selected
                                      ? colors.primary
                                      : colors.onSurfaceVariant,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    destination.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium!.copyWith(
                                      color: colors.onSurface,
                                      fontVariations: [
                                        FontVariation(
                                          'wght',
                                          destination == selected ? 530 : 400,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              const Spacer(),
              Tooltip(
                message: 'Personal center',
                child: ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  leading: avatar,
                  title: const Text('Profile'),
                  onTap: onProfile,
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}
