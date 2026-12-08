import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'school_chat_repository.dart';
import 'school_moderation.dart';

class SchoolChatUnread extends ValueNotifier<bool> {
  SchoolChatUnread(this.chat, this.moderation, this.preferences, this.schoolId)
    : super(false) {
    moderation.addListener(_publish);
  }

  final SchoolChatRepository chat;
  final SchoolModeration moderation;
  final SharedPreferencesAsync preferences;
  final String schoolId;
  final _subscriptions = <String, StreamSubscription<SchoolChatMessage?>>{};
  final _latest = <String, SchoolChatMessage>{};
  final _readThrough = <String, int>{};
  bool _disposed = false;

  String _key(String id) => 'compass.chatRead.$schoolId.${chat.uid}.$id';

  void watch(Set<String> ids) {
    for (final id in _subscriptions.keys.toList()) {
      if (ids.contains(id)) continue;
      unawaited(_subscriptions.remove(id)?.cancel());
      _latest.remove(id);
    }
    for (final id in ids) {
      _subscriptions.putIfAbsent(id, () {
        unawaited(_loadReadPosition(id));
        return chat
            .watchLatestMessage(id)
            .listen(
              (message) {
                if (message == null || message.unsent) {
                  _latest.remove(id);
                } else if (message.senderId != chat.uid) {
                  _latest[id] = message;
                }
                _publish();
              },
              onError: (Object _) {
                _latest.remove(id);
                _publish();
              },
            );
      });
    }
    _publish();
  }

  Future<void> _loadReadPosition(String id) async {
    try {
      final saved = await preferences.getInt(_key(id)) ?? 0;
      if (_disposed) return;
      if (saved > (_readThrough[id] ?? -1)) _readThrough[id] = saved;
      _publish();
    } catch (_) {
      if (_disposed) return;
      _readThrough.putIfAbsent(id, () => 0);
      _publish();
    }
  }

  void markRead(String id, SchoolChatMessage message) {
    final next = message.createdAt.microsecondsSinceEpoch;
    if (next <= (_readThrough[id] ?? 0)) return;
    _readThrough[id] = next;
    _publish();
    unawaited(preferences.setInt(_key(id), next).catchError((Object _) {}));
  }

  void _publish() {
    if (_disposed) return;
    value = _latest.entries.any((entry) {
      final read = _readThrough[entry.key];
      return read != null &&
          entry.value.createdAt.microsecondsSinceEpoch > read &&
          !moderation.isBlocked(entry.value.senderId);
    });
  }

  @override
  void dispose() {
    _disposed = true;
    moderation.removeListener(_publish);
    for (final subscription in _subscriptions.values) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
