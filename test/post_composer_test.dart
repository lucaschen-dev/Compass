import 'package:compass_flutter/src/community_feed.dart';
import 'package:compass_flutter/src/community_models.dart';
import 'package:compass_flutter/src/data/school_post_categories.dart';
import 'package:compass_flutter/src/local_accounts.dart';
import 'package:compass_flutter/src/preview_theme.dart';
import 'package:compass_flutter/src/school_demo.dart';
import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fixtures/app_session.dart';

void main() {
  testWidgets('school post passes the text check and waits for approval', (
    tester,
  ) async {
    final previous = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = previous);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await seedSession(SharedPreferencesAsync(), demoSchools.first);
    await boot(tester);

    Future<void> openReview() async {
      await tapVisible(tester, find.byTooltip('Personal center'));
      await tapVisible(tester, find.text('Settings'));
      await tapVisible(tester, find.text('Post review (Demo)'));
    }

    Future<void> back(int count) async {
      for (var index = 0; index < count; index++) {
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    }

    await openReview();
    await tapVisible(tester, find.text('Require approval for school posts'));
    expect(find.text('Nothing is waiting for review.'), findsOneWidget);
    await back(3);
    await destination(tester, 'Community');
    await tapVisible(tester, find.byTooltip('Create a post'));
    final title = find.widgetWithText(TextField, 'Title');
    final message = find.widgetWithText(TextField, 'Message');
    await tester.enterText(title, 'Friday rehearsal');
    await tester.enterText(message, '你去死');
    await tapVisible(tester, find.text('Submit for review'));
    expect(
      find.text('Remove threatening or abusive language before sending.'),
      findsOneWidget,
    );
    await tester.enterText(message, 'Meet in the music room after school.');
    await tapVisible(tester, find.text('Submit for review'));
    expect(find.text('Post submitted for review.'), findsOneWidget);
    expect(find.text('Friday rehearsal'), findsNothing);
    await tapVisible(tester, find.byTooltip('Personal center'));
    expect(find.widgetWithText(ListTile, 'Pending review'), findsOneWidget);
    await back(1);
    await openReview();
    await tapVisible(tester, find.text('Friday rehearsal'));
    await tapVisible(tester, find.text('Approve'));
    expect(find.text('Nothing is waiting for review.'), findsOneWidget);
    await back(3);
    expect(find.text('Friday rehearsal'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'composer restores a closed draft, posts its tags and saves comments',
    (tester) async {
      const account = LocalAccount(
        email: 'alex@alderline.example',
        name: 'Alex Chen',
        grade: 11,
        salt: '',
        passwordHash: '',
      );
      final c = CommunityController(
        school: demoSchools.first,
        account: account,
        write: (_) async {},
      )..postCategories = const [SchoolPostCategory('sports', 'Sports teams')];
      await tester.pumpWidget(
        MaterialApp(
          theme: localCompassTheme(Brightness.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => openPostComposer(context, c),
                child: const Text('Compose'),
              ),
            ),
          ),
        ),
      );
      await tapVisible(tester, find.text('Compose'));
      final anonymous = find.byType(CupertinoSwitch);
      await tester.ensureVisible(anonymous);
      await tester.tap(anonymous);
      await tester.pumpAndSettle();
      expect(tester.widget<CupertinoSwitch>(anonymous).value, isTrue);
      await tester.tap(anonymous);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.widgetWithText(TextField, 'Title'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Title'),
        'Badminton after class',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Message'),
        'Meet us at the gym at four.',
      );
      // Dismiss before the debounce fires: closing still flushes the final draft.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(c.composerDraft['title'], 'Badminton after class');
      await tapVisible(tester, find.text('Compose'));
      expect(find.text('Badminton after class'), findsOneWidget);
      await tapVisible(
        tester,
        find.widgetWithText(DropdownButtonFormField<String>, 'Category'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sports teams').last);
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Post').last);
      final post = c.posts.first;
      expect(post.authorId, 'me');
      expect(post.categoryId, 'sports');
      expect(c.postCategoryName(post), 'Sports teams');
      expect(c.composerDraft, isEmpty);
      await tester.pumpWidget(
        MaterialApp(
          theme: localCompassTheme(Brightness.light),
          home: PostDetail(community: c, postId: post.id),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'I will be there.');
      await tapVisible(tester, find.text('Comment'));
      expect(c.posts.first.replies.single.body, 'I will be there.');
      expect(tester.takeException(), isNull);
    },
  );
}
