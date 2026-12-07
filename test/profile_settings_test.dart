import 'package:compass_flutter/src/school_demo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fixtures/app_session.dart';

void main() {
  testWidgets(
    'student Profile and Settings omit old preferences and school switching',
    (tester) async {
      final previous = SharedPreferencesAsyncPlatform.instance;
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      addTearDown(() => SharedPreferencesAsyncPlatform.instance = previous);
      await seedSession(SharedPreferencesAsync(), demoSchools.first);
      await boot(tester);
      await tapVisible(tester, find.byTooltip('Personal center'));
      expect(find.text('Interests'), findsNothing);
      expect(find.text('Your preferences'), findsNothing);
      await tapVisible(tester, find.text('Bookmarks'));
      expect(find.text('No bookmarked posts yet.'), findsOneWidget);
      await tapVisible(tester, find.text('Settings'));
      expect(find.text('Switch school'), findsNothing);
      expect(find.text('Log out'), findsOneWidget);
    },
  );
}
