import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoSwitch;
import 'package:material_ui/material_ui.dart';

import 'activity_pages.dart';
import 'app_ui.dart';
import 'campus_photo_media.dart';
import 'campus_photos_page.dart';
import 'community_models.dart';
import 'data/school_moderation.dart';
import 'data/school_post_review.dart';
import 'moderation/text_moderation.dart';
import 'school_moderation_ui.dart';

class CommunityFeed extends StatefulWidget {
  const CommunityFeed({
    super.key,
    required this.community,
    required this.friendIds,
    required this.onAddFriend,
    this.newcomerSection,
    this.onRefreshPhotos,
    this.submitGalleryPost,
    this.gallerySubmissions,
    required this.onOpenCalendar,
    required this.onOpenContact,
    this.postReview,
    this.bottomPadding,
  });
  final CommunityController community;
  final Set<String> friendIds;
  final Future<void> Function(String)? onAddFriend;
  final Widget? newcomerSection;
  final Future<void> Function()? onRefreshPhotos;
  final Future<void> Function(CommunityPost)? submitGalleryPost;
  final Stream<List<GallerySubmission>>? gallerySubmissions;
  final VoidCallback onOpenCalendar, onOpenContact;
  final SchoolPostReview? postReview;
  final double? bottomPadding;
  @override
  State<CommunityFeed> createState() => _CommunityFeedState();
}

class _CommunityFeedState extends State<CommunityFeed> {
  String? _category;
  String _query = '';
  bool _searchOpen = false;
  Timer? _expiry;
  @override
  void initState() {
    super.initState();
    _expiry = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _expiry?.cancel();
    super.dispose();
  }

  CommunityController get c => widget.community;
  Future<void> _openCampusPhotos() => Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => CampusPhotosPage(
        community: c,
        onRefresh: widget.onRefreshPhotos,
        submissions: widget.gallerySubmissions,
        onCompose: (context) => openPostComposer(
          context,
          c,
          photoOnly: true,
          submitGalleryPost: widget.submitGalleryPost,
          postReview: widget.postReview,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final categories = c.postCategories;
    final category = categories.any((item) => item.id == _category)
        ? _category
        : null;
    final posts =
        c.visiblePosts
            .where(
              (p) =>
                  (category == null || c.schoolCategoryFor(p) == category) &&
                  '${p.title} ${p.body}'.toLowerCase().contains(_query),
            )
            .toList()
          ..sort((a, b) => b.at.compareTo(a.at));
    final important = posts.where((post) => post.important);
    final regular = posts.where((post) => !post.important);
    final showExtras = category == null && _query.isEmpty;
    return ContentColumn(
      padding: EdgeInsets.fromLTRB(
        20,
        17,
        20,
        (widget.bottomPadding ?? 84) + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Community',
                style: theme.textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                  letterSpacing: -.8,
                ),
              ),
            ),
            IconButton(
              tooltip: _searchOpen ? 'Close search' : 'Search posts',
              onPressed: () => setState(() {
                _searchOpen = !_searchOpen;
                if (!_searchOpen) _query = '';
              }),
              icon: Icon(
                _searchOpen ? CupertinoIcons.xmark : CupertinoIcons.search,
                size: 20,
              ),
            ),
            if (categories.isNotEmpty || widget.onRefreshPhotos != null)
              PopupMenuButton<String>(
                tooltip: 'Post options',
                icon: Icon(
                  CupertinoIcons.line_horizontal_3_decrease_circle,
                  size: 20,
                  color: category == null ? null : colors.primary,
                ),
                onSelected: (value) {
                  if (value == 'refresh') {
                    unawaited(widget.onRefreshPhotos?.call());
                  } else {
                    setState(
                      () => _category = value == 'all'
                          ? null
                          : value.substring(9),
                    );
                  }
                },
                itemBuilder: (_) => [
                  if (categories.isNotEmpty) ...[
                    CheckedPopupMenuItem(
                      value: 'all',
                      checked: category == null,
                      child: const Text('All posts'),
                    ),
                    for (final item in categories)
                      CheckedPopupMenuItem(
                        value: 'category:${item.id}',
                        checked: category == item.id,
                        child: Text(item.name),
                      ),
                  ],
                  if (widget.onRefreshPhotos != null)
                    const PopupMenuItem(
                      value: 'refresh',
                      child: Text('Refresh posts'),
                    ),
                ],
              ),
            IconButton(
              tooltip: 'Create a post',
              color: colors.primary,
              onPressed: () => openPostComposer(
                context,
                c,
                submitGalleryPost: widget.submitGalleryPost,
                postReview: widget.postReview,
              ),
              icon: const Icon(CupertinoIcons.square_pencil, size: 22),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            for (final (label, onTap) in [
              ('Calendar', widget.onOpenCalendar),
              ('Campus photos', _openCampusPhotos),
              ('Contact', widget.onOpenContact),
            ])
              Expanded(
                child: TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                  ),
                  onPressed: onTap,
                  child: Text(label, textAlign: TextAlign.center),
                ),
              ),
          ],
        ),
        const Divider(),
        if (_searchOpen) ...[
          const SizedBox(height: 12),
          TextField(
            autofocus: true,
            decoration: compassSearchDecoration(context, 'Search posts'),
            onChanged: (value) =>
                setState(() => _query = value.trim().toLowerCase()),
          ),
        ],
        if (important.isNotEmpty) ...[
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      CupertinoIcons.pin_fill,
                      size: 15,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 7),
                    Text('Important', style: theme.textTheme.titleMedium),
                  ],
                ),
                for (final post in important)
                  PostTile(community: c, post: post, showPriority: false),
              ],
            ),
          ),
        ],
        const SizedBox(height: 22),
        Text('Regular posts', style: theme.textTheme.titleMedium),
        if (regular.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text('No regular posts match yet.'),
          ),
        for (final post in regular) PostTile(community: c, post: post),
        if (showExtras) ...[
          const SizedBox(height: 20),
          ?widget.newcomerSection,
          if (c.school.clubs.isNotEmpty || c.school.events.isNotEmpty)
            Wrap(
              children: [
                if (c.school.clubs.isNotEmpty)
                  TextButton(
                    onPressed: () => _openActivities(clubs: true),
                    child: const Text('Clubs'),
                  ),
                if (c.school.events.isNotEmpty)
                  TextButton(
                    onPressed: () => _openActivities(clubs: false),
                    child: const Text('Events'),
                  ),
              ],
            ),
        ],
      ],
    );
  }

  Future<void> _openActivities({required bool clubs}) => openActivityDirectory(
    context,
    school: c.school,
    community: c,
    friendIds: widget.friendIds,
    onAddFriend: widget.onAddFriend,
    clubs: clubs,
  );
}

class PostTile extends StatelessWidget {
  const PostTile({
    super.key,
    required this.community,
    required this.post,
    this.open = true,
    this.showPriority = true,
  });
  final CommunityController community;
  final CommunityPost post;
  final bool open;
  final bool showPriority;
  @override
  Widget build(BuildContext context) {
    final c = community;
    final label = c.postCategoryName(post);
    final name = post.category == PostCategory.gallery
        ? galleryPostAttribution(c, post)
        : c.postAuthorName(post);
    return Padding(
      padding: EdgeInsets.only(top: open ? 22 : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              StudentAvatar(
                name: name,
                photo: post.authorId == 'me' && !post.anonymous
                    ? c.profile.avatar
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: Theme.of(context).textTheme.titleMedium),
                    if (label != null) ...[
                      const SizedBox(height: 2),
                      Text(label, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ],
                ),
              ),
              Text(
                relativeTime(post.at),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (c.canModeratePost(post))
                SchoolContentActions(
                  moderation: c.moderation!,
                  target: SchoolReportTarget.post(post.id),
                  authorId: post.anonymous ? null : post.authorId,
                  authorName: post.anonymous ? 'Anonymous student' : name,
                ),
              if (post.authorId == 'me')
                PopupMenuButton<String>(
                  tooltip: 'Post actions',
                  padding: EdgeInsets.zero,
                  onSelected: (v) async {
                    if (v == 'anonymous') {
                      await appSave(
                        context,
                        () => c.change(
                          () => c.posts = [
                            for (final p in c.posts)
                              if (p.id == post.id)
                                p.copyWith(anonymous: !p.anonymous)
                              else
                                p,
                          ],
                        ),
                      );
                    }
                    if (!context.mounted) return;
                    if (v == 'delete' &&
                        await confirmAction(
                          context,
                          title: 'Delete this post and its comments?',
                          action: 'Delete',
                        )) {
                      if (context.mounted) {
                        await appSave(
                          context,
                          () => c.change(
                            () => c.posts = c.posts
                                .where((p) => p.id != post.id)
                                .toList(),
                          ),
                        );
                      }
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'anonymous',
                      child: Text(
                        post.anonymous ? 'Show my name' : 'Post anonymously',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete post'),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: open
                ? () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => PostDetail(community: c, postId: post.id),
                    ),
                  )
                : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (post.important &&
                    (showPriority || post.priority == 'Urgent'))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Icon(
                          Icons.push_pin_outlined,
                          size: 16,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          post.priority,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                Text(post.title, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(
                  post.body,
                  style: Theme.of(context).textTheme.bodyLarge,
                  maxLines: open ? 5 : null,
                  overflow: open ? TextOverflow.ellipsis : null,
                ),
                if (post.photos.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  GalleryPostPhotos(title: post.title, photos: post.photos),
                ],
                if (post.askedPerson != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      'Asked ${c.authorName(post.askedPerson!)}',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 4,
            children: [
              _PostAction(
                tooltip: 'Comments',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => PostDetail(community: c, postId: post.id),
                  ),
                ),
                icon: CupertinoIcons.bubble_left,
                count: c.visibleReplies(post).length,
              ),
              _PostAction(
                tooltip: c.likedPosts.contains(post.id)
                    ? 'Unlike post'
                    : 'Like post',
                onPressed: () => appSave(context, () => c.toggleLiked(post.id)),
                icon: c.likedPosts.contains(post.id)
                    ? CupertinoIcons.heart_fill
                    : CupertinoIcons.heart,
                count: post.likes + (c.likedPosts.contains(post.id) ? 1 : 0),
                selected: c.likedPosts.contains(post.id),
              ),
              _PostAction(
                tooltip: c.savedPosts.contains(post.id)
                    ? 'Remove bookmark'
                    : 'Bookmark',
                onPressed: () => appSave(context, () => c.toggleSaved(post.id)),
                icon: c.savedPosts.contains(post.id)
                    ? CupertinoIcons.bookmark_fill
                    : CupertinoIcons.bookmark,
                selected: c.savedPosts.contains(post.id),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
        ],
      ),
    );
  }
}

class _PostAction extends StatelessWidget {
  const _PostAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.count,
    this.selected = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final int? count;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(42, 34),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          shape: const StadiumBorder(),
          backgroundColor: selected ? colors.primaryContainer : null,
          foregroundColor: selected ? colors.primary : colors.onSurfaceVariant,
          overlayColor: colors.primary,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [Icon(icon, size: 19), if (count != null) Text('$count')],
        ),
      ),
    );
  }
}

const _postDetailWidth = 760.0;
const _postDetailGutter = 24.0;

class PostDetail extends StatefulWidget {
  const PostDetail({super.key, required this.community, required this.postId});
  final CommunityController community;
  final String postId;
  @override
  State<PostDetail> createState() => _PostDetailState();
}

class _PostDetailState extends State<PostDetail> {
  final _reply = TextEditingController();
  bool _busy = false;
  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _sendComment(CommunityPost post) async {
    final text = _reply.text.trim();
    if (text.isEmpty || _busy) return;
    final community = widget.community;
    if (community.moderation != null && !communityTextAllowed(text)) {
      showAppError(context, communityTextWarning);
      return;
    }
    setState(() => _busy = true);
    try {
      final blocked = await TextModeration.blockReason(text);
      if (!mounted) return;
      if (blocked != null) {
        showAppError(context, blocked);
        return;
      }
      await community.change(
        () => community.posts = [
          for (final entry in community.posts)
            if (entry.id == post.id)
              entry.copyWith(
                replies: [
                  ...entry.replies,
                  PostReply(
                    id: community.newId(),
                    author: 'me',
                    body: text,
                    at: DateTime.now(),
                  ),
                ],
              )
            else
              entry,
        ],
      );
      if (mounted) _reply.clear();
    } catch (_) {
      if (mounted) showAppError(context, 'Could not save your comment.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteComment(String postId, String commentId) async {
    final confirmed = await confirmAction(
      context,
      title: 'Delete your comment?',
      action: 'Delete',
    );
    if (!mounted || !confirmed) return;
    final community = widget.community;
    await appSave(
      context,
      () => community.change(
        () => community.posts = [
          for (final post in community.posts)
            if (post.id == postId)
              post.copyWith(
                replies: post.replies.where((r) => r.id != commentId).toList(),
              )
            else
              post,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.community,
    builder: (context, _) {
      final c = widget.community;
      final p = c.visiblePosts.where((p) => p.id == widget.postId).firstOrNull;
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          centerTitle: true,
          excludeHeaderSemantics: true,
          titleSpacing: 0,
          title: SizedBox(
            width: _postDetailWidth,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: _postDetailGutter,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Semantics(header: true, child: const Text('Post')),
                  const Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: BackButton(),
                  ),
                ],
              ),
            ),
          ),
        ),
        body: p == null
            ? const Center(child: Text('This post is unavailable.'))
            : SafeArea(
                top: false,
                child: ContentColumn(
                  maxWidth: _postDetailWidth,
                  padding: const EdgeInsets.fromLTRB(
                    _postDetailGutter,
                    20,
                    _postDetailGutter,
                    32,
                  ),
                  children: [
                    PostTile(community: c, post: p, open: false),
                    const SizedBox(height: 20),
                    Text(
                      'Comments',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    for (final r in c.visibleReplies(p))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(c.replyAuthorName(r)),
                        subtitle: Text(r.body),
                        trailing: r.author == 'me'
                            ? IconButton(
                                tooltip: 'Delete my comment',
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () => _deleteComment(p.id, r.id),
                              )
                            : c.moderation == null
                            ? null
                            : SchoolContentActions(
                                moderation: c.moderation!,
                                target: SchoolReportTarget.comment(p.id, r.id),
                                authorId: r.author,
                                authorName: c.replyAuthorName(r),
                              ),
                      ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: _reply,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: 2000,
                      decoration: const InputDecoration(
                        hintText: 'Write a comment',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: FilledButton(
                        onPressed: _busy ? null : () => _sendComment(p),
                        child: const Text('Comment'),
                      ),
                    ),
                  ],
                ),
              ),
      );
    },
  );
}

Future<void> openPostComposer(
  BuildContext context,
  CommunityController c, {
  bool photoOnly = false,
  Future<void> Function(CommunityPost)? submitGalleryPost,
  SchoolPostReview? postReview,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 680),
  builder: (_) => _PostComposer(
    c: c,
    photoOnly: photoOnly,
    submitGalleryPost: submitGalleryPost,
    postReview: postReview,
  ),
);

class _PostComposer extends StatefulWidget {
  const _PostComposer({
    required this.c,
    required this.photoOnly,
    required this.submitGalleryPost,
    required this.postReview,
  });
  final CommunityController c;
  final bool photoOnly;
  final Future<void> Function(CommunityPost)? submitGalleryPost;
  final SchoolPostReview? postReview;
  @override
  State<_PostComposer> createState() => _PostComposerState();
}

class _PostComposerState extends State<_PostComposer> {
  static const _photoDraftKey = 'photoDraft';
  late final _policy = widget.postReview?.watchRequired();
  late final Map<String, dynamic> _initialDraft = widget.photoOnly
      ? Map<String, dynamic>.from(
          widget.c.composerDraft[_photoDraftKey] as Map? ?? {},
        )
      : widget.c.composerDraft;
  late final _title = TextEditingController(
    text: _initialDraft['title'] as String? ?? '',
  );
  late final _body = TextEditingController(
    text: _initialDraft['body'] as String? ?? '',
  );
  late bool _photoPost =
      widget.photoOnly || _initialDraft['category'] == 'gallery';
  late String? _categoryId = _initialDraft['categoryId'] as String?;
  PostCategory get _category =>
      _photoPost ? PostCategory.gallery : PostCategory.other;
  String get _subtag => _photoPost ? 'Campus' : '';
  late String _priority = _initialDraft['priority'] as String? ?? 'Normal';
  late String? _asked = _initialDraft['asked'] as String?;
  late String? _postId = _initialDraft['postId'] as String?;
  late bool _anonymous = _initialDraft['anonymous'] == true;
  bool _busy = false, _posted = false, _picking = false;
  late final List<String> _photos = List<String>.from(
    _initialDraft['photos'] as List? ?? [],
  );

  void _replaceDraft(Map<String, dynamic> next) {
    final current = widget.c.composerDraft;
    widget.c.composerDraft = widget.photoOnly
        ? {...current, if (next.isNotEmpty) _photoDraftKey: next}
        : {
            ...next,
            if (current.containsKey(_photoDraftKey))
              _photoDraftKey: current[_photoDraftKey],
          };
    if (widget.photoOnly && next.isEmpty) {
      widget.c.composerDraft.remove(_photoDraftKey);
    }
  }

  Future<void> _pickPhotos() async {
    setState(() => _picking = true);
    try {
      final picked = await chooseGalleryPhotos(
        galleryPhotoLimit - _photos.length,
      );
      if (mounted && _category == PostCategory.gallery && picked.isNotEmpty) {
        setState(() => _photos.addAll(picked));
        _scheduleDraft();
      }
    } catch (error) {
      if (mounted) {
        showAppError(
          context,
          error is ArgumentError
              ? error.message.toString()
              : 'Could not read the photos.',
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Timer? _draft;
  @override
  void initState() {
    super.initState();
    _title.addListener(_scheduleDraft);
    _body.addListener(_scheduleDraft);
  }

  void _scheduleDraft() {
    _draft?.cancel();
    _draft = Timer(const Duration(milliseconds: 500), () {
      _saveDraft().catchError((_) {
        if (mounted) showAppError(context, 'Could not save the draft.');
      });
    });
  }

  Future<void> _saveDraft() {
    final draft = <String, dynamic>{
      'title': _title.text,
      'body': _body.text,
      'category': _category.name,
      'categoryId': _categoryId,
      'subtag': _subtag,
      'priority': _priority,
      'asked': _asked,
      'anonymous': _anonymous,
      'photos': List<String>.of(_photos),
      if (_postId != null) 'postId': _postId,
    };
    return widget.c.change(() => _replaceDraft(draft));
  }

  @override
  void dispose() {
    _draft?.cancel();
    if (!_posted) _saveDraft().catchError((_) {});
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    final title = _title.text.trim(), body = _body.text.trim();
    if (_category == PostCategory.gallery
        ? _photos.isEmpty
        : (title.isEmpty || body.isEmpty)) {
      showAppError(
        context,
        _category == PostCategory.gallery
            ? 'Add at least one photo.'
            : 'Enter a title and a message.',
      );
      return;
    }
    if (widget.c.school.isRegistered && widget.postReview == null) {
      showAppError(
        context,
        'Connect to your school to review and send this post.',
      );
      return;
    }
    if (!postTextAllowed(title) || !postTextAllowed(body)) {
      showAppError(context, communityTextWarning);
      return;
    }
    final submit = _category == PostCategory.gallery
        ? widget.submitGalleryPost
        : null;
    if (submit != null &&
        (_photos.length > galleryPhotoLimit ||
            !_photos.every(isSharedGalleryPhoto))) {
      showAppError(
        context,
        'Reselect photos from this older draft to share up to $galleryPhotoLimit photos.',
      );
      return;
    }
    setState(() => _busy = true);
    final blocked =
        await TextModeration.blockReason(title) ??
        await TextModeration.blockReason(body);
    if (!mounted) return;
    if (blocked != null) {
      showAppError(context, blocked);
      setState(() => _busy = false);
      return;
    }
    _draft?.cancel();
    final post = CommunityPost(
      id: _postId ??= widget.c.newId(),
      authorId: 'me',
      title: title.isEmpty ? 'Photo Gallery' : title,
      body: body,
      category: _category,
      categoryId:
          !_photoPost &&
              widget.c.postCategories.any(
                (category) => category.id == _categoryId,
              )
          ? _categoryId
          : null,
      subtag: _subtag,
      at: DateTime.now(),
      anonymous: _anonymous,
      priority: _category == PostCategory.gallery ? 'Normal' : _priority,
      askedPerson: _photoPost ? null : _asked,
      photos: _photoPost ? List.of(_photos) : const [],
      sharedGalleryMedia: submit != null,
    );
    final PostPublication result;
    try {
      await _saveDraft();
      if (submit != null) {
        await submit(post);
        result = PostPublication.pending;
      } else {
        result =
            await widget.postReview?.submit(post) ?? PostPublication.published;
      }
    } catch (error) {
      if (mounted) {
        showAppError(
          context,
          'Could not confirm your post. Your draft is ready to retry.',
        );
        setState(() => _busy = false);
      }
      return;
    }
    try {
      await widget.c.change(() {
        if (result == PostPublication.published) {
          widget.c.posts = [
            post,
            ...widget.c.posts.where((previous) => previous.id != post.id),
          ];
        }
        _replaceDraft({});
      });
      _posted = true;
      if (!mounted) return;
      if (result != PostPublication.published) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                result == PostPublication.rejected
                    ? 'This post was not approved.'
                    : submit != null
                    ? 'Photos submitted for review.'
                    : 'Post submitted for review.',
              ),
            ),
          );
      }
      Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        showAppError(context, 'Could not clear this draft. You can retry.');
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final reviewing =
        _category == PostCategory.gallery && widget.submitGalleryPost != null;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .88,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Row(
              children: [
                IconButton.filledTonal(
                  tooltip: 'Close composer',
                  onPressed: _busy ? null : () => Navigator.pop(context),
                  style: IconButton.styleFrom(
                    backgroundColor: colors.surfaceContainerLow,
                    foregroundColor: colors.onSurfaceVariant,
                  ),
                  icon: const Icon(CupertinoIcons.xmark, size: 16),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.photoOnly ? 'Post photos' : 'New post',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                StreamBuilder<bool>(
                  stream: _policy,
                  builder: (context, snapshot) {
                    final needsReview = reviewing || snapshot.data == true;
                    return FilledButton(
                      onPressed: _busy || _picking ? null : _post,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      child: Text(
                        _busy
                            ? 'Checking…'
                            : needsReview
                            ? 'Submit for review'
                            : 'Post',
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  24,
                  18,
                  24,
                  MediaQuery.viewInsetsOf(context).bottom + 24,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!_photoPost && widget.c.postCategories.isNotEmpty) ...[
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue:
                            widget.c.postCategories.any(
                              (category) => category.id == _categoryId,
                            )
                            ? _categoryId
                            : '',
                        decoration: _optionDecoration('Category'),
                        items: [
                          const DropdownMenuItem(
                            value: '',
                            child: Text('Uncategorized'),
                          ),
                          for (final category in widget.c.postCategories)
                            DropdownMenuItem(
                              value: category.id,
                              child: Text(category.name),
                            ),
                        ],
                        onChanged: _busy
                            ? null
                            : (value) {
                                setState(
                                  () =>
                                      _categoryId = value == '' ? null : value,
                                );
                                _scheduleDraft();
                              },
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: _title,
                      maxLength: 140,
                      readOnly: _busy,
                      decoration: const InputDecoration(
                        labelText: 'Title',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _body,
                      minLines: 4,
                      maxLines: 10,
                      maxLength: 5000,
                      readOnly: _busy,
                      decoration: InputDecoration(
                        alignLabelWithHint: true,
                        counterText: '',
                        labelText: _category == PostCategory.gallery
                            ? 'Caption'
                            : 'Message',
                      ),
                    ),
                    if (!widget.photoOnly)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FilterChip(
                          label: const Text('Campus photos'),
                          selected: _photoPost,
                          onSelected: _busy || _picking
                              ? null
                              : (selected) {
                                  setState(() => _photoPost = selected);
                                  _scheduleDraft();
                                },
                        ),
                      ),
                    if (_photoPost) ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (var i = 0; i < _photos.length; i++)
                            Stack(
                              children: [
                                Image.memory(
                                  base64Decode(_photos[i]),
                                  width: 90,
                                  height: 90,
                                  fit: BoxFit.cover,
                                ),
                                Positioned(
                                  right: 0,
                                  top: 0,
                                  child: IconButton(
                                    tooltip: 'Remove photo',
                                    onPressed: _busy || _picking
                                        ? null
                                        : () {
                                            setState(() => _photos.removeAt(i));
                                            _scheduleDraft();
                                          },
                                    icon: const Icon(Icons.cancel),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                      OutlinedButton.icon(
                        onPressed:
                            _photos.length >= galleryPhotoLimit ||
                                _busy ||
                                _picking
                            ? null
                            : _pickPhotos,
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: Text(
                          _picking
                              ? 'Preparing photos…'
                              : 'Add photos (${_photos.length}/$galleryPhotoLimit)',
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.submitGalleryPost == null
                            ? 'Photos are saved on this device.'
                            : 'Photos will appear at ${shortSchoolName(widget.c.school)} after review. Only submit photos you have permission to share.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: _priority,
                        decoration: _optionDecoration('Priority'),
                        items: [
                          for (final p in ['Normal', 'Important', 'Urgent'])
                            DropdownMenuItem(value: p, child: Text(p)),
                        ],
                        onChanged: _busy
                            ? null
                            : (v) => setState(() => _priority = v!),
                      ),
                    ],
                    if (!_photoPost &&
                        widget.c.school.classmates.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        initialValue: _asked,
                        decoration: _optionDecoration(
                          'Ask a person (optional)',
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: null,
                            child: Text('Everyone'),
                          ),
                          for (final p in widget.c.school.classmates)
                            DropdownMenuItem(value: p.id, child: Text(p.name)),
                        ],
                        onChanged: _busy
                            ? null
                            : (v) => setState(() => _asked = v),
                      ),
                    ],
                    const SizedBox(height: 12),
                    MergeSemantics(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerLow,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 3,
                          ),
                          child: Row(
                            children: [
                              const Expanded(child: Text('Post anonymously')),
                              CupertinoSwitch(
                                value: _anonymous,
                                activeTrackColor: Theme.of(context)
                                    .colorScheme
                                    .primary,
                                onChanged: _busy
                                    ? null
                                    : (value) => setState(() {
                                        _anonymous = value;
                                        _scheduleDraft();
                                      }),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _optionDecoration(String label) => InputDecoration(
    labelText: label,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
  );
}
