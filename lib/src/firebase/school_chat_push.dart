import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SchoolChatPush {
  SchoolChatPush(this.firestore, this.preferences, this.schoolId, this.uid);

  final FirebaseFirestore firestore;
  final SharedPreferencesAsync preferences;
  final String schoolId, uid;
  static const _webKey = String.fromEnvironment('COMPASS_WEB_PUSH_KEY');
  StreamSubscription<String>? _updates;
  StreamSubscription<RemoteMessage>? _foreground;
  StreamSubscription<RemoteMessage>? _opened;
  DocumentReference<Map<String, dynamic>>? _device;
  bool _disposed = false;
  bool _acceptRegistration = false;
  String get _key => 'compass.push.$schoolId.$uid';

  static bool get supported => kIsWeb
      ? _webKey.isNotEmpty
      : const [
          TargetPlatform.iOS,
          TargetPlatform.macOS,
          TargetPlatform.android,
        ].contains(defaultTargetPlatform);

  Future<bool> get enabled async =>
      await preferences.getBool('$_key.enabled') ?? false;

  void listen({
    required ValueChanged<String> onMessage,
    required VoidCallback onOpen,
  }) {
    if (!supported || _disposed) return;
    _foreground = FirebaseMessaging.onMessage.listen((event) {
      if (event.data['schoolId'] == schoolId &&
          event.data['recipientId'] == uid) {
        onMessage(event.notification?.body ?? 'You have a new message.');
      }
    });
    void opened(RemoteMessage? event) {
      if (!_disposed &&
          event?.data['schoolId'] == schoolId &&
          event?.data['recipientId'] == uid) {
        onOpen();
      }
    }

    _opened = FirebaseMessaging.onMessageOpenedApp.listen(opened);
    unawaited(
      FirebaseMessaging.instance
          .getInitialMessage()
          .then(opened)
          .catchError((Object _) {}),
    );
    unawaited(_resume());
  }

  Future<void> _resume() async {
    try {
      if (await enabled) await _register();
    } catch (_) {
      // Settings can retry after the OS or network becomes available.
    }
  }

  Future<void> setEnabled(bool enable) async {
    if (!supported || _disposed) {
      throw StateError('Push is unavailable on this device.');
    }
    if (!enable) {
      await _clearDevice();
      await preferences.setBool('$_key.enabled', false);
      return;
    }
    final messaging = FirebaseMessaging.instance;
    final result = await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    if (result.authorizationStatus != AuthorizationStatus.authorized &&
        result.authorizationStatus != AuthorizationStatus.provisional) {
      throw StateError('Allow notifications in your device settings.');
    }
    await _register();
    await preferences.setBool('$_key.enabled', true);
  }

  Future<void> _register() async {
    final messaging = FirebaseMessaging.instance;
    if (!kIsWeb &&
        const [
          TargetPlatform.iOS,
          TargetPlatform.macOS,
        ].contains(defaultTargetPlatform)) {
      for (var attempt = 0; attempt < 8 && !_disposed; attempt++) {
        if (await messaging.getAPNSToken() != null) break;
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }
      if (await messaging.getAPNSToken() == null) {
        throw StateError(
          'Apple push registration is unavailable on this install.',
        );
      }
    }
    if (_disposed) return;
    await _updates?.cancel();
    if (_disposed) return;
    _acceptRegistration = true;
    final firstRegistration = Completer<String>();
    _updates = messaging.onRegistered.listen((fid) {
      if (!firstRegistration.isCompleted) {
        firstRegistration.complete(fid);
      } else {
        unawaited(_saveRegistration(fid).catchError((Object _) {}));
      }
    });
    try {
      await Future.wait([
        messaging.register(vapidKey: kIsWeb ? _webKey : null),
        firstRegistration.future.then(_saveRegistration),
      ], eagerError: true).timeout(const Duration(seconds: 15));
    } catch (_) {
      _acceptRegistration = false;
      await _updates?.cancel();
      rethrow;
    }
  }

  Future<void> _saveRegistration(String fid) async {
    final devices = firestore.collection(
      'users/$uid/schools/$schoolId/pushDevices',
    );
    final remembered = await preferences.getString('$_key.device');
    final device = _device ??= devices.doc(remembered);
    await preferences.setString('$_key.device', device.id);
    if (_disposed || !_acceptRegistration) return;
    await device
        .set({'fid': fid, 'updatedAt': FieldValue.serverTimestamp()})
        .timeout(const Duration(seconds: 12));
  }

  Future<void> _clearDevice() async {
    _acceptRegistration = false;
    await _updates?.cancel();
    final saved = await preferences.getString('$_key.device');
    if (saved != null) {
      await firestore
          .doc('users/$uid/schools/$schoolId/pushDevices/$saved')
          .delete()
          .timeout(const Duration(seconds: 8));
    }
    _device = null;
  }

  Future<void> disconnect() async {
    if (!supported) return;
    try {
      await _clearDevice();
    } catch (_) {
      // Invalidate the client token even if the device record could not be removed.
      try {
        await FirebaseMessaging.instance.unregister();
      } catch (_) {}
    }
  }

  void dispose() {
    _disposed = true;
    unawaited(_updates?.cancel());
    unawaited(_foreground?.cancel());
    unawaited(_opened?.cancel());
  }
}
