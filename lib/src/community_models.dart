import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'chat_message_rules.dart';
import 'data/school_post_categories.dart';
import 'data/school_moderation.dart';
import 'local_accounts.dart';
import 'school_demo.dart';

enum PostCategory {
  question('Q&A'),
  club('Clubs'),
  event('School Events'),
  lost('Lost & Found'),
  gallery('Photo Gallery'),
  other('Other');

  const PostCategory(this.label);
  final String label;
  List<String> get subtags => switch (this) {
    club => ['Badminton', 'Robotics', 'Music', 'Art', 'Volunteering'],
    event => ['Sports', 'Arts', 'Campus', 'Volunteering'],
    question => ['Classes', 'Campus', 'Student life'],
    lost => ['Found', 'Lost'],
    gallery => ['Campus', 'Sports', 'Arts'],
    other => ['Student life', 'Study', 'Resources'],
  };
}

enum GallerySubmissionStatus {
  pending('Pending review'),
  approved('Published'),
  rejected('Not approved');

  const GallerySubmissionStatus(this.label);
  final String label;
}

class GallerySubmission {
  const GallerySubmission({required this.title, required this.status});
  final String title;
  final GallerySubmissionStatus status;
}

class CommunityProfile {
  const CommunityProfile({
    required this.name,
    required this.grade,
    this.bio = '',
    this.avatar,
  });
  final String name;
  final int grade;
  final String bio;
  final String? avatar;
  String get initials => name
      .trim()
      .split(RegExp(r'\s+'))
      .take(2)
      .map((s) => s.isEmpty ? '' : s[0])
      .join()
      .toUpperCase();
  Map<String, Object?> toJson() => {
    'name': name,
    'grade': grade,
    'bio': bio,
    'avatar': avatar,
  };
  factory CommunityProfile.fromJson(Map<String, dynamic> j) => CommunityProfile(
    name: j['name'] as String,
    grade: j['grade'] as int,
    bio: j['bio'] as String? ?? '',
    avatar: j['avatar'] as String?,
  );
}

class PostReply {
  const PostReply({
    required this.id,
    required this.author,
    required this.body,
    required this.at,
    this.authorName,
  });
  final String id;
  final String author;
  final String? authorName;
  final String body;
  final DateTime at;
  Map<String, Object> toJson() => {
    'id': id,
    'author': author,
    'authorName': ?authorName,
    'body': body,
    'at': at.toIso8601String(),
  };
  factory PostReply.fromJson(Map<String, dynamic> j) => PostReply(
    id: j['id'] as String,
    author: j['author'] as String,
    authorName: j['authorName'] as String?,
    body: j['body'] as String,
    at: DateTime.parse(j['at'] as String),
  );
}

class CommunityPost {
  const CommunityPost({
    required this.id,
    required this.authorId,
    required this.title,
    required this.body,
    required this.category,
    required this.subtag,
    required this.at,
    this.authorName,
    this.categoryId,
    this.anonymous = false,
    this.priority = 'Normal',
    this.askedPerson,
    this.photos = const [],
    this.sharedGalleryMedia = false,
    this.replies = const [],
    this.likes = 0,
  });
  final String id, authorId, title, body, subtag, priority;
  final PostCategory category;
  final DateTime at;
  final bool anonymous;
  final String? askedPerson, authorName, categoryId;
  final List<String> photos;
  final bool sharedGalleryMedia;
  final List<PostReply> replies;
  final int likes;
  bool get important =>
      priority != 'Normal' &&
      !DateTime.now().isBefore(at) &&
      DateTime.now().difference(at) < const Duration(hours: 24);
  CommunityPost copyWith({bool? anonymous, List<PostReply>? replies}) =>
      CommunityPost(
        id: id,
        authorId: authorId,
        title: title,
        body: body,
        category: category,
        categoryId: categoryId,
        subtag: subtag,
        at: at,
        anonymous: anonymous ?? this.anonymous,
        authorName: (anonymous ?? this.anonymous) ? null : authorName,
        priority: priority,
        askedPerson: askedPerson,
        photos: photos,
        sharedGalleryMedia: sharedGalleryMedia,
        replies: replies ?? this.replies,
        likes: likes,
      );
  Map<String, Object?> toJson() => {
    'id': id,
    'authorId': authorId,
    if (!anonymous && authorName != null) 'authorName': authorName,
    'title': title,
    'body': body,
    'category': category.name,
    if (categoryId != null) 'categoryId': categoryId,
    'subtag': subtag,
    'at': at.toIso8601String(),
    'anonymous': anonymous,
    'priority': priority,
    'askedPerson': askedPerson,
    'photos': photos,
    if (sharedGalleryMedia) 'sharedGalleryMedia': true,
    'replies': replies.map((r) => r.toJson()).toList(),
    'likes': likes,
  };
  factory CommunityPost.fromJson(Map<String, dynamic> j) => CommunityPost(
    id: j['id'] as String,
    authorId: j['authorId'] as String,
    authorName: j['anonymous'] == true ? null : j['authorName'] as String?,
    title: j['title'] as String,
    body: j['body'] as String,
    category: PostCategory.values.byName(j['category'] as String),
    categoryId: j['categoryId'] as String?,
    subtag: j['subtag'] as String? ?? '',
    at: DateTime.parse(j['at'] as String),
    anonymous: j['anonymous'] == true,
    priority: j['priority'] as String? ?? 'Normal',
    askedPerson: j['askedPerson'] as String?,
    photos: List<String>.from(j['photos'] as List? ?? []),
    sharedGalleryMedia: j['sharedGalleryMedia'] == true,
    replies: (j['replies'] as List? ?? [])
        .map((r) => PostReply.fromJson(r as Map<String, dynamic>))
        .toList(),
    likes: j['likes'] as int? ?? 0,
  );
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.authorId,
    required this.text,
    required this.at,
    this.replyTo,
    this.photo,
    this.unsent = false,
    this.edited = false,
    this.reaction,
    this.editHistory = const [],
  });
  final String id, authorId, text;
  final DateTime at;
  final String? replyTo, photo, reaction;
  final bool unsent, edited;
  final List<String> editHistory;
  bool canEdit(DateTime now) =>
      authorId == 'me' &&
      !unsent &&
      text.isNotEmpty &&
      editHistory.length < chatEditLimit &&
      withinChatWindow(at, now, chatEditWindow);
  bool canUnsend(DateTime now) =>
      authorId == 'me' && !unsent && withinChatWindow(at, now, chatUndoWindow);
  ChatMessage copyWith({
    String? text,
    bool? unsent,
    bool? edited,
    String? reaction,
    List<String>? editHistory,
  }) => ChatMessage(
    id: id,
    authorId: authorId,
    text: text ?? this.text,
    at: at,
    replyTo: (unsent ?? this.unsent) ? null : replyTo,
    photo: (unsent ?? this.unsent) ? null : photo,
    unsent: unsent ?? this.unsent,
    edited: (unsent ?? this.unsent) ? false : (edited ?? this.edited),
    reaction: reaction ?? this.reaction,
    editHistory: (unsent ?? this.unsent)
        ? []
        : (editHistory ?? this.editHistory),
  );
  Map<String, Object?> toJson() => {
    'id': id,
    'authorId': authorId,
    'text': text,
    'at': at.toIso8601String(),
    'replyTo': replyTo,
    'photo': photo,
    'unsent': unsent,
    'edited': edited,
    'reaction': reaction,
    if (editHistory.isNotEmpty) 'editHistory': editHistory,
  };
  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
    id: j['id'] as String,
    authorId: j['authorId'] as String,
    text: j['text'] as String,
    at: DateTime.parse(j['at'] as String),
    replyTo: j['replyTo'] as String?,
    photo: j['photo'] as String?,
    unsent: j['unsent'] == true,
    edited: j['edited'] == true,
    reaction: j['reaction'] as String?,
    editHistory: List<String>.from(j['editHistory'] as List? ?? []),
  );
}

class ChatThread {
  const ChatThread({
    required this.id,
    required this.name,
    required this.members,
    required this.messages,
    this.group = false,
    this.unread = 0,
    this.archived = false,
    this.muted = false,
    this.pinned = false,
    this.left = false,
    this.draft = '',
    this.ownerId,
  });
  final String id, name, draft;
  final String? ownerId;
  final List<String> members;
  final List<ChatMessage> messages;
  final bool group, archived, muted, pinned, left;
  final int unread;
  ChatThread copyWith({
    String? name,
    List<ChatMessage>? messages,
    int? unread,
    bool? archived,
    bool? muted,
    bool? pinned,
    bool? left,
    String? draft,
  }) => ChatThread(
    id: id,
    name: name ?? this.name,
    members: members,
    messages: messages ?? this.messages,
    group: group,
    unread: unread ?? this.unread,
    archived: archived ?? this.archived,
    muted: muted ?? this.muted,
    pinned: pinned ?? this.pinned,
    left: left ?? this.left,
    draft: draft ?? this.draft,
    ownerId: ownerId,
  );
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'members': members,
    'messages': messages.map((m) => m.toJson()).toList(),
    'group': group,
    'unread': unread,
    'archived': archived,
    'muted': muted,
    'pinned': pinned,
    'left': left,
    'draft': draft,
    'ownerId': ?ownerId,
  };
  factory ChatThread.fromJson(Map<String, dynamic> j) => ChatThread(
    id: j['id'] as String,
    name: j['name'] as String,
    members: List<String>.from(j['members'] as List),
    messages: (j['messages'] as List)
        .map((m) => ChatMessage.fromJson(m as Map<String, dynamic>))
        .toList(),
    group: j['group'] == true,
    unread: j['unread'] as int? ?? 0,
    archived: j['archived'] == true,
    muted: j['muted'] == true,
    pinned: j['pinned'] == true,
    left: j['left'] == true,
    draft: j['draft'] as String? ?? '',
    ownerId:
        j['ownerId'] as String? ??
        (j['group'] == true && (j['id'] as String).startsWith('group-')
            ? 'me'
            : null),
  );
}

String communityStoreKey(DemoSchool school, LocalAccount account) =>
    'compass.preview.${school.id}.community.${Uri.encodeComponent(account.sessionKey)}';

const _privateChatCacheVersion = 2;

class CommunityController extends ChangeNotifier {
  CommunityController({
    required this.school,
    required LocalAccount account,
    required this.write,
    Object? saved,
  }) : profile = CommunityProfile(name: account.name, grade: account.grade) {
    posts = samplePosts(school);
    threads = sampleThreads(school, currentName: account.name);
    if (saved is String) {
      try {
        final j = jsonDecode(saved) as Map<String, dynamic>;
        profile = CommunityProfile.fromJson(
          j['profile'] as Map<String, dynamic>,
        );
        posts = (j['posts'] as List)
            .map((p) => CommunityPost.fromJson(p as Map<String, dynamic>))
            .toList();
        final cachedThreads = (j['threads'] as List)
            .map((t) => ChatThread.fromJson(t as Map<String, dynamic>))
            .toList();
        final uid = account.uid;
        threads = uid != null && j['version'] != _privateChatCacheVersion
            ? _recoverPrivateChats(threads, cachedThreads, uid)
            : cachedThreads;
        savedPosts = Set<String>.from(j['saved'] as List? ?? []);
        likedPosts = Set<String>.from(j['liked'] as List? ?? []);
        followedTags = Set<String>.from(j['tags'] as List? ?? []);
        clubApplies = Set<String>.from(j['clubApplies'] as List? ?? []);
        composerDraft = Map<String, dynamic>.from(
          j['composerDraft'] as Map? ?? {},
        );
      } catch (_) {
        posts = samplePosts(school);
        threads = sampleThreads(school, currentName: account.name);
      }
    }
  }
  final DemoSchool school;
  final Future<void> Function(String) write;
  late CommunityProfile profile;
  late List<CommunityPost> posts;
  late List<ChatThread> threads;
  Set<String> savedPosts = {},
      likedPosts = {},
      followedTags = {},
      clubApplies = {};
  Map<String, dynamic> composerDraft = {};
  Future<void> _tail = Future.value();
  bool _disposed = false;
  SchoolModeration? _moderation;

  SchoolModeration? get moderation => _moderation;

  set moderation(SchoolModeration? next) {
    if (_disposed || _moderation == next) return;
    _moderation?.removeListener(notifyListeners);
    _moderation = next;
    _moderation?.addListener(notifyListeners);
    notifyListeners();
  }

  List<SchoolPostCategory> _postCategories = const [];

  List<SchoolPostCategory> get postCategories => _postCategories;

  set postCategories(List<SchoolPostCategory> value) {
    if (_disposed) return;
    _postCategories = List.unmodifiable(value);
    notifyListeners();
  }

  String? schoolCategoryFor(CommunityPost post) {
    if (post.categoryId != null || school.isRegistered) return post.categoryId;
    if (post.id == '${school.id}-badminton') return 'after-school';
    if (post.id == '${school.id}-question' ||
        post.id.startsWith('${school.id}-notice-')) {
      return 'campus-life';
    }
    return null;
  }

  String? postCategoryName(CommunityPost post) {
    final id = schoolCategoryFor(post);
    return _postCategories
        .where((category) => category.id == id)
        .firstOrNull
        ?.name;
  }

  bool hidesAuthor(String uid) => _moderation?.isBlocked(uid) ?? false;

  Iterable<CommunityPost> get visiblePosts =>
      posts.where((post) => !hidesAuthor(post.authorId));

  Iterable<PostReply> visibleReplies(CommunityPost post) =>
      post.replies.where((reply) => !hidesAuthor(reply.author));

  bool canModeratePost(CommunityPost post) =>
      _moderation != null &&
      post.authorId != 'me' &&
      !post.id.startsWith('${school.id}-');

  @override
  void dispose() {
    _disposed = true;
    _moderation?.removeListener(notifyListeners);
    super.dispose();
  }

  int _nonce = 0;
  String newId() => '${DateTime.now().microsecondsSinceEpoch}-${_nonce++}';
  String authorName(String id) => id == 'me'
      ? profile.name
      : id.startsWith('staff:')
      ? id.substring(6)
      : school.classmates.where((p) => p.id == id).firstOrNull?.name ??
            'Student life';
  String postAuthorName(CommunityPost post) {
    if (post.anonymous) return 'Anonymous student';
    return post.authorId == 'me'
        ? profile.name
        : post.authorName ?? authorName(post.authorId);
  }

  String replyAuthorName(PostReply reply) => reply.author == 'me'
      ? profile.name
      : reply.authorName ?? authorName(reply.author);

  String encode() => jsonEncode({
    'version': _privateChatCacheVersion,
    'profile': profile.toJson(),
    'posts': posts.map((p) => p.toJson()).toList(),
    'threads': threads.map((t) => t.toJson()).toList(),
    'saved': savedPosts.toList(),
    'liked': likedPosts.toList(),
    'tags': followedTags.toList(),
    'clubApplies': clubApplies.toList(),
    'composerDraft': composerDraft,
  });
  Future<void> change(VoidCallback apply) {
    final next = _tail.catchError((_) {}).then((_) async {
      final previous = encode();
      apply();
      try {
        await write(encode());
        if (!_disposed) notifyListeners();
      } catch (_) {
        final j = jsonDecode(previous) as Map<String, dynamic>;
        profile = CommunityProfile.fromJson(
          j['profile'] as Map<String, dynamic>,
        );
        posts = (j['posts'] as List)
            .map((p) => CommunityPost.fromJson(p as Map<String, dynamic>))
            .toList();
        threads = (j['threads'] as List)
            .map((t) => ChatThread.fromJson(t as Map<String, dynamic>))
            .toList();
        savedPosts = Set<String>.from(j['saved'] as List);
        likedPosts = Set<String>.from(j['liked'] as List);
        followedTags = Set<String>.from(j['tags'] as List);
        clubApplies = Set<String>.from(j['clubApplies'] as List? ?? []);
        composerDraft = Map<String, dynamic>.from(j['composerDraft'] as Map);
        rethrow;
      }
    });
    _tail = next;
    return next;
  }

  Future<void> replaceLists({
    List<CommunityPost>? posts,
    List<ChatThread>? threads,
    Set<String>? savedPosts,
    Set<String>? likedPosts,
    Set<String>? followedTags,
    Set<String>? clubApplies,
  }) => change(() {
    if (posts != null) this.posts = posts;
    if (threads != null) this.threads = threads;
    if (savedPosts != null) this.savedPosts = savedPosts;
    if (likedPosts != null) this.likedPosts = likedPosts;
    if (followedTags != null) this.followedTags = followedTags;
    if (clubApplies != null) this.clubApplies = clubApplies;
  });

  Future<void> toggleSaved(String id) => change(
    () => savedPosts.contains(id) ? savedPosts.remove(id) : savedPosts.add(id),
  );
  Future<void> toggleLiked(String id) => change(
    () => likedPosts.contains(id) ? likedPosts.remove(id) : likedPosts.add(id),
  );
  Future<void> toggleClubApply(String clubId) => change(
    () => clubApplies.contains(clubId)
        ? clubApplies.remove(clubId)
        : clubApplies.add(clubId),
  );
  Future<void> updateThread(ChatThread thread) => change(
    () => threads = [
      for (final t in threads)
        if (t.id == thread.id) thread else t,
    ],
  );
  Future<void> patchThread(String id, {String? draft, int? unread}) =>
      change(() {
        threads = [
          for (final t in threads)
            if (t.id == id) t.copyWith(draft: draft, unread: unread) else t,
        ];
      });
  Future<void> send(
    String threadId, {
    required String text,
    String? replyTo,
    String? photo,
  }) => change(() {
    final thread = threads.where((t) => t.id == threadId).firstOrNull;
    if (thread == null || thread.left) {
      throw StateError('This conversation is unavailable.');
    }
    if (replyTo != null && !thread.messages.any((m) => m.id == replyTo)) {
      throw ArgumentError('Reply to a message in this conversation.');
    }
    if (text.trim().isEmpty && photo == null) {
      throw ArgumentError('Enter a message.');
    }
    if (text.trim().length > 2000) {
      throw ArgumentError('Use at most 2,000 characters.');
    }
    threads = [
      for (final t in threads)
        if (t.id != threadId)
          t
        else if (t.left)
          throw StateError('You left this group.')
        else
          t.copyWith(
            messages: [
              ...t.messages,
              ChatMessage(
                id: newId(),
                authorId: 'me',
                text: text.trim(),
                at: DateTime.now(),
                replyTo: replyTo,
                photo: photo,
              ),
            ],
            draft: '',
            unread: 0,
          ),
    ];
  });
  Future<void> retract(String threadId, String messageId, DateTime now) =>
      change(() {
        threads = [
          for (final t in threads)
            if (t.id != threadId)
              t
            else
              t.copyWith(
                messages: [
                  for (final m in t.messages)
                    if (m.id != messageId)
                      m
                    else if (!m.canUnsend(now))
                      throw StateError(
                        'Messages can be unsent for two minutes.',
                      )
                    else
                      m.copyWith(text: '', unsent: true, reaction: ''),
                ],
              ),
        ];
      });
}

List<CommunityPost> samplePosts(DemoSchool school) {
  if (school.isRegistered) return [];
  final now = DateTime.now();
  final people = school.classmates;
  final first = people.first.id;
  final second = people.length > 1 ? people[1].id : first;
  return [
    CommunityPost(
      id: '${school.id}-badminton',
      authorId: first,
      title: 'Anyone up for a match?',
      body: 'Open gym after school. Bring a racket or borrow one of ours. All levels welcome.',
      category: PostCategory.club,
      subtag: 'Badminton',
      at: now.subtract(const Duration(minutes: 12)),
      likes: 8,
    ),
    CommunityPost(
      id: '${school.id}-question',
      authorId: second,
      title: school.id == 'alderline'
          ? 'Where is the art studio?'
          : 'Where does stage crew meet?',
      body: 'First week here. Which building should I head to?',
      category: PostCategory.question,
      subtag: 'Campus',
      at: now.subtract(const Duration(minutes: 38)),
      likes: 3,
    ),
    for (var i = 0; i < school.announcements.length; i++)
      CommunityPost(
        id: '${school.id}-notice-$i',
        authorId: 'staff:${school.announcements[i].author}',
        title: school.announcements[i].title,
        body: school.announcements[i].message,
        category: school.announcements[i].title.toLowerCase().contains('robot')
            ? PostCategory.club
            : PostCategory.event,
        subtag: school.announcements[i].title.toLowerCase().contains('robot')
            ? 'Robotics'
            : 'Campus',
        at: now.subtract(Duration(hours: i + 2)),
        priority: i == 0 ? 'Important' : 'Normal',
      ),
  ];
}

List<ChatThread> _recoverPrivateChats(
  List<ChatThread> sampleThreads,
  List<ChatThread> cachedThreads,
  String uid,
) {
  final safe = {for (final thread in sampleThreads) thread.id: thread};
  for (final thread in cachedThreads) {
    final sample = safe[thread.id];
    final ownMessages = thread.messages.where(
      (message) => message.authorId == 'me' || message.authorId == uid,
    );
    if (sample == null && ownMessages.isEmpty && thread.draft.isEmpty) continue;

    final messages = {
      for (final message in sample?.messages ?? const <ChatMessage>[])
        message.id: message,
      for (final message in ownMessages) message.id: message,
    }.values.toList()..sort((a, b) => a.at.compareTo(b.at));
    safe[thread.id] = (sample ?? thread).copyWith(
      messages: messages,
      draft: thread.draft,
    );
  }
  return safe.values.toList();
}

List<ChatThread> sampleThreads(DemoSchool school, {String? currentName}) {
  if (school.isRegistered) return [];
  final now = DateTime.now();
  return [
    for (final c in school.conversations)
      ChatThread(
        id: 'direct-${c.personId}',
        name: school.classmate(c.personId).name,
        members: [c.personId, 'me'],
        unread: 1,
        messages: [
          for (var i = 0; i < c.messages.length; i++)
            ChatMessage(
              id: '${c.personId}-$i',
              authorId: c.messages[i].senderId == school.student.id
                  ? 'me'
                  : c.messages[i].senderId,
              text: c.messages[i].text.replaceAll(
                RegExp(
                  r'\b' +
                      RegExp.escape(school.student.name.split(' ').first) +
                      r'\b',
                ),
                (currentName ?? school.student.name).split(' ').first,
              ),
              at: now.subtract(Duration(minutes: 20 - i)),
            ),
        ],
      ),
    ChatThread(
      id: '${school.id}-badminton-group',
      name: 'Badminton Club',
      members: ['me', ...school.classmates.take(3).map((p) => p.id)],
      group: true,
      messages: [
        ChatMessage(
          id: 'club-welcome',
          authorId: school.classmates.first.id,
          text: 'Training is at 4 today. Meet at the gym!',
          at: now.subtract(const Duration(hours: 1)),
        ),
      ],
    ),
  ];
}
