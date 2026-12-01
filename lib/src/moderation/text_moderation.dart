import 'package:safe_text/safe_text.dart';

/// Client-side text gate for student-authored content (posts, replies, chat).
///
/// Product behavior: **block** submit when [SafeTextFilter.containsBadWord] or
/// [PhoneNumberChecker.containsPhoneNumber] hits. Nothing is written locally or
/// synced until the text passes. Masking is intentionally not used so the demo
/// surfaces a clear school-appropriate rule.
class TextModeration {
  TextModeration._();

  static const blockedMessage =
      "That message can't be sent because it includes language or a phone "
      "number that isn't allowed.";

  static bool _ready = false;

  /// Builds the English word trie once so the first submit stays snappy.
  static void ensureReady() {
    if (_ready) return;
    SafeTextFilter.init(language: Language.english);
    _ready = true;
  }

  /// Returns null when [text] may be published; otherwise a short UI reason.
  ///
  /// Empty / whitespace-only input is treated as allowed so existing empty
  /// validation can own that UX.
  static Future<String?> blockReason(String text) async {
    ensureReady();
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    if (SafeTextFilter.containsBadWord(text: trimmed)) {
      return blockedMessage;
    }
    if (await PhoneNumberChecker.containsPhoneNumber(text: trimmed)) {
      return blockedMessage;
    }
    return null;
  }

  static Future<bool> isAllowed(String text) async =>
      await blockReason(text) == null;
}
