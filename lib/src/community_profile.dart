import 'package:material_ui/material_ui.dart';

import 'account_deletion_ui.dart';
import 'app_ui.dart';
import 'compass_policy_links.dart';
import 'community_feed.dart';
import 'community_models.dart';
import 'moderation/text_moderation.dart';
import 'school_demo.dart';
import 'school_moderation_ui.dart';

class CommunityProfilePage extends StatefulWidget {
  const CommunityProfilePage({
    super.key,
    required this.c,
    required this.email,
    required this.themeMode,
    required this.onChangeTheme,
    required this.onLogout,
    required this.onSwitchSchool,
    this.cloudBacked = false,
    this.onOpenFriends,
    this.onRequestDeletion,
    this.schoolSignInSettings,
  });
  final CommunityController c;
  final String email;
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode) onChangeTheme;
  final Future<void> Function() onLogout;
  final VoidCallback onSwitchSchool;
  final bool cloudBacked;
  final VoidCallback? onOpenFriends;
  final Future<void> Function(String receipt)? onRequestDeletion;
  final WidgetBuilder? schoolSignInSettings;
  @override
  State<CommunityProfilePage> createState() => _CommunityProfilePageState();
}

class _CommunityProfilePageState extends State<CommunityProfilePage> {
  int _tab = 0;
  Future<void> _photo() async {
    try {
      final photo = await choosePhoto(avatar: true);
      if (photo != null) {
        await widget.c.change(
          () => widget.c.profile = CommunityProfile(
            name: widget.c.profile.name,
            grade: widget.c.profile.grade,
            bio: widget.c.profile.bio,
            avatar: photo,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        showAppError(
          context,
          e is ArgumentError
              ? e.message.toString()
              : 'Could not update the photo.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.c,
    builder: (context, _) {
      final p = widget.c.profile;
      final posts = widget.c.visiblePosts.where(
        (p) =>
            _tab == 0 ? p.authorId == 'me' : widget.c.savedPosts.contains(p.id),
      );
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: ContentColumn(
          maxWidth: 700,
          children: [
            const SizedBox(height: 16),
            Center(
              child: Stack(
                children: [
                  StudentAvatar(name: p.name, photo: p.avatar, radius: 52),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: IconButton.filledTonal(
                      tooltip: 'Change profile photo',
                      onPressed: _photo,
                      icon: const Icon(Icons.edit_outlined, size: 18),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Text(
              p.name,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Grade ${p.grade}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            if (p.bio.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(p.bio, textAlign: TextAlign.center),
            ],
            const SizedBox(height: 16),
            Center(
              child: TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  showDragHandle: true,
                  builder: (_) => _EditProfile(c: widget.c),
                ),
                child: const Text('Edit profile'),
              ),
            ),
            const SizedBox(height: 28),
            Row(
              children: [
                for (var i = 0; i < 3; i++)
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _tab = i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: _tab == i
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context)
                                        .colorScheme
                                        .outlineVariant,
                              width: _tab == i ? 2 : 1,
                            ),
                          ),
                        ),
                        child: Text(
                          ['Posts', 'Saved', 'About'][i],
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w300,
                            color: _tab == i
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_tab == 2) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('School'),
                subtitle: Text(widget.c.school.name),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Email'),
                subtitle: Text(widget.email),
              ),
              if (p.bio.isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('About'),
                  subtitle: Text(p.bio),
                ),
            ] else if (posts.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Text(
                  _tab == 0
                      ? 'Your posts will appear here.'
                      : 'No saved posts yet.',
                ),
              )
            else
              for (final post in posts)
                PostTile(community: widget.c, post: post),
            const SizedBox(height: 24),
            const Divider(),
            if (widget.onOpenFriends != null)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                leading: const Icon(Icons.people_outline),
                title: const Text('Friends and requests'),
                trailing: const Icon(Icons.chevron_right),
                onTap: widget.onOpenFriends,
              ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              leading: const Icon(Icons.settings_outlined),
              title: const Text('Settings'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => _SettingsPage(
                    school: widget.c.school,
                    email: widget.email,
                    mode: widget.themeMode,
                    onChangeTheme: widget.onChangeTheme,
                    onLogout: widget.onLogout,
                    onSwitchSchool: widget.onSwitchSchool,
                    community: widget.c,
                    cloudBacked: widget.cloudBacked,
                    onRequestDeletion: widget.onRequestDeletion,
                    schoolSignInSettings: widget.schoolSignInSettings,
                  ),
                ),
              ),
            ),
            const Divider(),
          ],
        ),
      );
    },
  );
}

class _EditProfile extends StatefulWidget {
  const _EditProfile({required this.c});
  final CommunityController c;
  @override
  State<_EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends State<_EditProfile> {
  late final _name = TextEditingController(text: widget.c.profile.name),
      _bio = TextEditingController(text: widget.c.profile.bio);
  late int _grade = widget.c.profile.grade;
  bool _busy = false;
  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        12,
        24,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Edit profile',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _name,
            maxLength: 60,
            decoration: const InputDecoration(labelText: 'Full name'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _bio,
            minLines: 2,
            maxLines: 5,
            maxLength: 500,
            decoration: const InputDecoration(labelText: 'Bio'),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            initialValue: _grade,
            decoration: const InputDecoration(labelText: 'Grade'),
            items: [
              for (var g = 9; g <= 12; g++)
                DropdownMenuItem(value: g, child: Text('Grade $g')),
            ],
            onChanged: (g) => setState(() => _grade = g!),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy
                ? null
                : () async {
                    if (_name.text.trim().length < 2) {
                      showAppError(context, 'Enter your full name.');
                      return;
                    }
                    final name = _name.text.trim();
                    final bio = _bio.text.trim();
                    final blocked =
                        await TextModeration.blockReason(name) ??
                        await TextModeration.blockReason(bio);
                    if (blocked != null) {
                      if (context.mounted) showAppError(context, blocked);
                      return;
                    }
                    setState(() => _busy = true);
                    try {
                      await widget.c.change(
                        () => widget.c.profile = CommunityProfile(
                          name: name,
                          grade: _grade,
                          bio: bio,
                          avatar: widget.c.profile.avatar,
                        ),
                      );
                      if (context.mounted) Navigator.pop(context);
                    } catch (_) {
                      if (mounted && context.mounted) {
                        showAppError(context, 'Could not save your profile.');
                        setState(() => _busy = false);
                      }
                    }
                  },
            child: const Text('Save profile'),
          ),
        ],
      ),
    ),
  );
}

class _SettingsPage extends StatefulWidget {
  const _SettingsPage({
    required this.school,
    required this.email,
    required this.mode,
    required this.onChangeTheme,
    required this.onLogout,
    required this.onSwitchSchool,
    required this.community,
    required this.cloudBacked,
    this.onRequestDeletion,
    this.schoolSignInSettings,
  });
  final DemoSchool school;
  final String email;
  final ThemeMode mode;
  final Future<void> Function(ThemeMode) onChangeTheme;
  final Future<void> Function() onLogout;
  final VoidCallback onSwitchSchool;
  final CommunityController community;
  final bool cloudBacked;
  final Future<void> Function(String receipt)? onRequestDeletion;
  final WidgetBuilder? schoolSignInSettings;
  @override
  State<_SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<_SettingsPage> {
  late ThemeMode _mode = widget.mode;
  bool _busy = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Settings')),
    body: ContentColumn(
      maxWidth: 600,
      children: [
        const SizedBox(height: 18),
        Text('Appearance', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 18),
        SegmentedButton<ThemeMode>(
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('System')),
            ButtonSegment(value: ThemeMode.light, label: Text('Light')),
            ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
          ],
          selected: {_mode},
          showSelectedIcon: false,
          onSelectionChanged: _busy
              ? null
              : (v) async {
                  setState(() => _busy = true);
                  try {
                    await widget.onChangeTheme(v.first);
                    if (mounted) setState(() => _mode = v.first);
                  } catch (_) {
                    if (context.mounted) {
                      showAppError(context, 'Could not save appearance.');
                    }
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
        ),
        const SizedBox(height: 36),
        const Divider(),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          leading: const Icon(Icons.school_outlined),
          title: Text(shortSchoolName(widget.school)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Navigator.popUntil(context, (r) => r.isFirst);
            widget.onSwitchSchool();
          },
        ),
        const Divider(),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          leading: const Icon(Icons.person_outline),
          title: const Text('Account'),
          subtitle: Text(widget.email),
        ),
        if (widget.onRequestDeletion != null)
          AccountDeletionButton(
            onRequested: (receipt) async {
              await widget.onRequestDeletion!(receipt);
              if (context.mounted) {
                Navigator.popUntil(context, (r) => r.isFirst);
              }
            },
          ),
        const Divider(),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          leading: const Icon(Icons.lock_outline),
          title: const Text('Privacy'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => _PrivacyPage(
                community: widget.community,
                cloudBacked: widget.cloudBacked,
              ),
            ),
          ),
        ),
        const Divider(),
        ?widget.schoolSignInSettings?.call(context),
        const CompassPolicyLinks(),
        const SizedBox(height: 28),
        TextButton(
          onPressed: () async {
            try {
              await widget.onLogout();
              if (context.mounted) {
                Navigator.popUntil(context, (r) => r.isFirst);
              }
            } catch (_) {
              if (context.mounted) {
                showAppError(context, 'Could not log out. Please try again.');
              }
            }
          },
          child: const Align(
            alignment: Alignment.centerLeft,
            child: Text('Log out'),
          ),
        ),
      ],
    ),
  );
}

class _PrivacyPage extends StatelessWidget {
  const _PrivacyPage({required this.community, required this.cloudBacked});

  final CommunityController community;
  final bool cloudBacked;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: community,
    builder: (context, _) {
      final blocked = community.threads.where(
        (thread) => !thread.group && thread.left,
      );
      final text = Theme.of(context).textTheme;
      return Scaffold(
        appBar: AppBar(title: const Text('Privacy')),
        body: ContentColumn(
          maxWidth: 600,
          children: [
            Text('Who can see your activity?', style: text.titleLarge),
            const SizedBox(height: 12),
            Text(
              cloudBacked
                  ? 'Posts you share are visible to Compass accounts at this school. Only you and your accepted friend can read a direct chat in Compass. Messages are stored in Firebase without end-to-end encryption.'
                  : 'Your posts and demo conversations are saved in this browser or on this device.',
              style: text.bodyLarge,
            ),
            if (community.moderation case final moderation?)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.block_outlined),
                title: const Text('Blocked people'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openBlockedPeople(context, moderation),
              ),
            if (!cloudBacked) ...[
              const SizedBox(height: 10),
              Text(
                'Chat drafts and photos you attach to a demo chat stay on this device.',
                style: text.bodyLarge,
              ),
              const SizedBox(height: 28),
              Text('Blocked demo chats', style: text.titleLarge),
              const SizedBox(height: 8),
              if (blocked.isEmpty) const Text('No blocked demo chats.'),
              for (final thread in blocked)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(thread.name),
                  trailing: TextButton(
                    onPressed: () => appSave(
                      context,
                      () => community.change(() {
                        community.threads = [
                          for (final current in community.threads)
                            if (current.id == thread.id && !current.group)
                              current.copyWith(left: false)
                            else
                              current,
                        ];
                      }),
                    ),
                    child: const Text('Unblock'),
                  ),
                ),
            ],
          ],
        ),
      );
    },
  );
}
