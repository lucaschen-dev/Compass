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
    const windowChrome = MethodChannel('compass/macos_window_chrome');
    final toolbarStates = <bool>[];
    messenger.setMockMethodCallHandler(windowChrome, (call) async {
      expect(call.method, 'setChatToolbar');
      toolbarStates.add((call.arguments as Map)['enabled'] as bool);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(windowChrome, null));

    await seedSession(SharedPreferencesAsync(), demoSchools.first);
    await boot(tester);
    await destination(tester, 'Guide');
    expect(find.text('Chat'), findsNothing);
    final launcher = find.byTooltip('Open chat');
    final position = tester.getCenter(launcher);
    expect(position.dx, greaterThan(436));
    expect(position.dy, greaterThan(315));

    await tapVisible(tester, launcher);
    expect(toolbarStates, [true]);
    final composer = find.widgetWithText(TextField, 'Message');
    final send = find.byTooltip('Send message');
    expect(composer, findsOneWidget);
    expect(find.text('Guide'), findsNothing);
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
    expect(toolbarStates, [true, false]);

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
    expect(toolbarStates, [true, false, true, false]);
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
        expect(find.text('Anyone up for a match?'), findsOneWidget);
        await tapVisible(tester, find.text('For you'));
        await tapVisible(tester, find.byTooltip('Choose post topics'));
        await tapVisible(tester, find.text('Badminton'));
        await tapVisible(tester, find.text('Save topics'));
        expect(find.text('Anyone up for a match?'), findsOneWidget);
        expect(find.text('Where is the art studio?'), findsNothing);
        await destination(tester, 'Guide');
        await tapVisible(tester, find.text('Faculty & classrooms'));
        expect(find.text('Morgan Lee'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await destination(tester, 'Chat');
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
        await destination(tester, 'Courses');
        expect(find.text('Academics'), findsNothing);
        expect(find.text('English'), findsNothing);
        await tapVisible(tester, find.text('Week'));
        await tapVisible(tester, find.text('Day'));
        await tapVisible(tester, find.text('Month'));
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
