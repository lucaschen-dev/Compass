import 'package:compass_flutter/src/moderation/text_moderation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(TextModeration.ensureReady);

  test('allows clean school-appropriate text', () async {
    expect(
      await TextModeration.blockReason(
        'Anyone free to study in the library after school?',
      ),
      isNull,
    );
    expect(await TextModeration.isAllowed('Hello classmates'), isTrue);
  });

  test('allows empty or whitespace-only input for existing empty UX', () async {
    expect(await TextModeration.blockReason(''), isNull);
    expect(await TextModeration.blockReason('   \n\t  '), isNull);
  });

  test('blocks obvious profanity', () async {
    expect(
      await TextModeration.blockReason('What the fuck is going on'),
      TextModeration.blockedMessage,
    );
  });

  test('blocks common leet-speak variants when the filter catches them', () async {
    final reason = await TextModeration.blockReason('That was f@cking wild');
    expect(reason, TextModeration.blockedMessage);
  });

  test('blocks phone-like content', () async {
    expect(
      await TextModeration.blockReason('Call me at 978-344-4444 tonight'),
      TextModeration.blockedMessage,
    );
  });
}
