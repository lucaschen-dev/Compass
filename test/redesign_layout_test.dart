import 'package:compass_flutter/src/chat_components.dart';
import 'package:compass_flutter/src/chat_reply_gesture.dart';
import 'package:compass_flutter/src/school_demo.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fixtures/app_session.dart';

void main() {
  testWidgets(
    'phone navigation gives feedback and offers native attachment sources',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.view.viewPadding = const FakeViewPadding(bottom: 34);
      tester.view.padding = const FakeViewPadding(bottom: 34);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPadding);
      final previous = SharedPreferencesAsyncPlatform.instance;
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      addTearDown(() => SharedPreferencesAsyncPlatform.instance = previous);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final feedback = <Object?>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          feedback.add(call.arguments);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await seedSession(SharedPreferencesAsync(), demoSchools.first);
      await boot(tester);
      final bar = find.byKey(const ValueKey('campus-bottom-navigation'));
      final activeTab = find.descendant(
        of: bar,
        matching: find.text('Academics'),
      );
      // The navigation must paint through the home-indicator area without
      // moving its controls into that area or clipping the scroll view.
      expect(tester.getBottomLeft(bar).dy, 844);
      expect(tester.getBottomLeft(activeTab).dy, lessThan(844 - 34));
      final edge = find.byKey(const ValueKey('campus-scroll-edge'));
      expect(tester.getBottomLeft(edge).dy, tester.getTopLeft(bar).dy);
      expect(find.text('Environmental Science'), findsOneWidget);
      expect(find.text('Assignments'), findsWidgets);
      expect(find.text('Attendance'), findsWidgets);
      expect(find.text('×'), findsNothing);
      expect(
        tester.getCenter(find.byTooltip('Personal center')).dx,
        greaterThan(195),
      );
      final launcher = find.byTooltip('Open chat');
      expect(
        find.descendant(of: bar, matching: find.text('Chat')),
        findsNothing,
      );
      expect(
        tester.getRect(launcher).bottom,
        lessThan(tester.getRect(bar).top),
      );
      await tapVisible(tester, launcher);
      expect(feedback, ['HapticFeedbackType.selectionClick']);
      await tapVisible(tester, find.text('Maya Chen'));
      await tapVisible(tester, find.byTooltip('Add attachment'));
      expect(
        tester
            .getRect(find.byKey(const ValueKey('chat-attachment-menu')))
            .bottom,
        lessThan(tester.getRect(find.byTooltip('Add attachment')).top),
      );
      expect(find.text('Photo library'), findsOneWidget);
      expect(find.text('Camera'), findsOneWidget);
      expect(find.text('Browse files'), findsOneWidget);
      await tester.tapAt(const Offset(200, 140));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-attachment-menu')), findsNothing);
      expect(find.byTooltip('Add attachment'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byTooltip('Back to campus'));
      expect(find.text('Environmental Science'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: const TargetPlatformVariant({TargetPlatform.iOS}),
  );

  testWidgets('Mac opens chat from its floating button and returns to campus', (
    tester,
  ) async {
    final media = tester.view;
    media.physicalSize = const Size(872, 630);
    media.devicePixelRatio = 1;
    addTearDown(media.resetPhysicalSize);
    addTearDown(media.resetDevicePixelRatio);
    final platform = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = platform);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const titleBar = MethodChannel('compass/macos_title_bar_inset');
    messenger.setMockMethodCallHandler(titleBar, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(titleBar, null));

    await seedSession(SharedPreferencesAsync(), demoSchools.first);
    await boot(tester);
    await destination(tester, 'Resources');
    expect(find.text('Chat'), findsNothing);
    final launcher = find.byTooltip('Open chat');
    final position = tester.getCenter(launcher);
    expect(position.dx, greaterThan(436));
    expect(position.dy, greaterThan(315));

    await tapVisible(tester, launcher);
    final composer = find.widgetWithText(TextField, 'Message');
    final send = find.byTooltip('Send message');
    expect(composer, findsOneWidget);
    expect(find.text('Resources'), findsNothing);
    final sidebar = find
        .ancestor(
          of: find.byType(ChatInboxHeader),
          matching: find.byType(ColoredBox),
        )
        .first;
    expect(tester.getTopLeft(sidebar).dy, 0);
    expect(tester.getTopLeft(find.byType(ChatInboxHeader)).dy, greaterThan(0));
    void expectSendCentered() => expect(
      tester.getCenter(send).dy,
      closeTo(tester.getCenter(composer).dy, .01),
    );
    double sendOpacity() => tester
        .widget<AnimatedOpacity>(
          find.ancestor(of: send, matching: find.byType(AnimatedOpacity)).first,
        )
        .opacity;
    expectSendCentered();
    expect(sendOpacity(), 0);
    await tester.enterText(composer, 'Two\nlines');
    await tester.pumpAndSettle();
    expectSendCentered();
    expect(sendOpacity(), 1);
    await tester.enterText(composer, '');
    await tester.pumpAndSettle();

    final original = find.descendant(
      of: find.byType(SwipeReply),
      matching: find.text(
        'The Student Commons. I’ll be by the club noticeboard.',
      ),
    );
    await tester.longPress(original);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byTooltip('Thumbs up'));
    expect(
      tester.getCenter(find.text('👍')).dy,
      lessThan(tester.getTopLeft(original).dy),
    );
    await tester.longPress(original);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Reply'));
    expect(find.text('Replying to Maya Chen'), findsOneWidget);
    await tester.enterText(composer, 'See you there.');
    await tester.pumpAndSettle();
    await tapVisible(tester, send);
    final reply = find.descendant(
      of: find.byType(SwipeReply),
      matching: find.text('See you there.'),
    );
    expect(
      tester.getRect(find.byType(ChatQuote)).bottom,
      lessThan(tester.getTopLeft(reply).dy),
    );
    expect(find.byTooltip('Cancel reply'), findsNothing);

    final jordan = find.descendant(
      of: find.byType(ChatThreadRow),
      matching: find.text('Jordan Ellis'),
    );
    await tester.tap(jordan);
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.widgetWithText(TextField, 'Message'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Dress code'), findsOneWidget);

    await tapVisible(tester, launcher);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Jordan Ellis'),
      ),
      findsOneWidget,
    );
    await tapVisible(tester, find.byTooltip('Back to campus'));
    expect(find.text('Dress code'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: const TargetPlatformVariant({TargetPlatform.macOS}));

  for (final brightness in Brightness.values) {
    for (final size in [
      const Size(320, 740),
      const Size(390, 844),
      const Size(872, 630),
      const Size(1440, 900),
    ]) {
      testWidgets('new app surfaces ${brightness.name} at ${size.width}', (
        tester,
      ) async {
        final original = SharedPreferencesAsyncPlatform.instance;
        SharedPreferencesAsyncPlatform.instance =
            InMemorySharedPreferencesAsync.empty();
        addTearDown(() => SharedPreferencesAsyncPlatform.instance = original);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        final prefs = SharedPreferencesAsync();
        await seedSession(prefs, demoSchools.first);
        await prefs.setString('compass.preview.theme', brightness.name);
        await boot(tester);
        expect(find.text('Environmental Science'), findsOneWidget);
        final heading = find.byKey(const ValueKey('campus-page-title'));
        final studentHeading = tester.widget<Text>(heading);
        final studentHeadingRect = tester.getRect(heading);
        expect(studentHeading.data, 'Student');
        void expectAlignedHeading(String title) {
          final pageHeading = tester.widget<Text>(heading);
          final pageHeadingRect = tester.getRect(heading);
          expect(pageHeading.data, title);
          expect(pageHeading.style, studentHeading.style);
          expect(pageHeadingRect.topLeft, studentHeadingRect.topLeft);
          expect(pageHeadingRect.height, studentHeadingRect.height);
        }

        await destination(tester, 'Community');
        expectAlignedHeading('Community');
        expect(find.text('Anyone up for a match?'), findsOneWidget);
        expect(find.text('For you'), findsNothing);
        expect(find.text('Latest'), findsNothing);
        expect(find.text('School links'), findsNothing);
        expect(find.text('People'), findsNothing);
        expect(find.text('Important'), findsOneWidget);
        expect(find.text('Regular posts'), findsOneWidget);
        expect(
          tester.getRect(find.byTooltip('Like post').first).right,
          lessThan(tester.getRect(find.byTooltip('Open chat')).left),
        );
        final contact = find.text('Contact');
        expect(
          tester.getCenter(contact).dx,
          greaterThan(tester.getCenter(find.text('Campus photos')).dx),
        );
        await tapVisible(tester, find.byTooltip('Post options'));
        await tapVisible(
          tester,
          find.widgetWithText(CheckedPopupMenuItem<String>, 'After school'),
        );
        expect(find.text('Anyone up for a match?'), findsOneWidget);
        expect(find.text('Where is the art studio?'), findsNothing);
        await destination(tester, 'Resources');
        expectAlignedHeading('Resources');
        expect(find.text('Faculty & classrooms'), findsNothing);
        await destination(tester, 'Community');
        await tapVisible(tester, find.text('First week'));
        await tapVisible(tester, find.text('Find an adviser or classroom'));
        expect(find.text('Morgan Lee'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tapVisible(tester, find.byTooltip('Open chat'));
        final splitChat = size.width >= chatSplitWidth;
        if (splitChat) {
          expect(
            find.byKey(const ValueKey('desktop-navigation')),
            findsNothing,
          );
          expect(find.widgetWithText(TextField, 'Message'), findsOneWidget);
        }
        await tapVisible(
          tester,
          find.descendant(
            of: find.byType(ChatThreadRow),
            matching: find.text(
              demoSchools.first
                  .classmate(demoSchools.first.conversations.first.personId)
                  .name,
            ),
          ),
        );
        final messageField = find.widgetWithText(TextField, 'Message');
        Finder messageText(String text) => find.descendant(
          of: find.byType(SwipeReply),
          matching: find.text(text),
        );
        await tester.enterText(messageField, 'A local test message');
        await tester.pump();
        await tapVisible(tester, find.byTooltip('Send message'));
        expect(messageText('A local test message'), findsOneWidget);
        await tester.longPress(messageText('A local test message'));
        await tester.pumpAndSettle();
        await tapVisible(tester, find.text('Reply'));
        await tester.enterText(messageField, 'Reply in this conversation');
        await tester.pump();
        await tapVisible(tester, find.byTooltip('Send message'));
        expect(messageText('Reply in this conversation'), findsOneWidget);
        await tester.longPress(messageText('Reply in this conversation'));
        await tester.pumpAndSettle();
        await tapVisible(tester, find.text('Undo Send'));
        expect(messageText('Message unsent'), findsOneWidget);
        if (!splitChat) {
          await tester.pageBack();
          await tester.pumpAndSettle();
        }
        await tapVisible(tester, find.byTooltip('Back to campus'));
        await destination(tester, 'Academics');
        expect(find.text('Environmental Science'), findsOneWidget);
        expect(find.text('English'), findsNothing);
        expect(find.text('School calendar'), findsNothing);
        await destination(tester, 'Community');
        await tapVisible(tester, find.text('Calendar'));
        await tapVisible(tester, find.text('Week'));
        await tapVisible(tester, find.text('Day'));
        await tapVisible(tester, find.text('Month'));
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tapVisible(tester, find.byTooltip('Personal center'));
        expect(find.text('Alex Chen'), findsOneWidget);
        await tapVisible(tester, find.text('Edit profile'));
        await tester.enterText(find.byType(TextField).first, 'Alex Updated');
        await tapVisible(tester, find.text('Save profile'));
        expect(find.text('Alex Updated'), findsOneWidget);
        await tapVisible(tester, find.text('Settings'));
        expect(find.text('Appearance'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      });
    }
  }
}
