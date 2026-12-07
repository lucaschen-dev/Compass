import 'dart:async';

class ChatTypingPublisher {
  ChatTypingPublisher(this.publish);

  final Future<void> Function(bool typing) publish;
  Timer? _idle;
  DateTime? _lastSignal;
  Future<void> _pending = Future.value();

  void change(String draft) {
    if (draft.trim().isEmpty) {
      stop();
      return;
    }
    final now = DateTime.now();
    final lastSignal = _lastSignal;
    if (lastSignal == null || now.difference(lastSignal).inSeconds >= 3) {
      _lastSignal = now;
      _send(true);
    }
    _idle?.cancel();
    _idle = Timer(const Duration(seconds: 3), stop);
  }

  void stop() {
    _idle?.cancel();
    if (_lastSignal == null) return;
    _lastSignal = null;
    _send(false);
  }

  void _send(bool typing) {
    _pending = _pending
        .then((_) => publish(typing).timeout(const Duration(seconds: 4)))
        .catchError((Object _) {});
  }
}
