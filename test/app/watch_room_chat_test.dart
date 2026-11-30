import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_player/data/storage/key_value_store.dart';
import 'package:media_player/data/watch_together/watch_together_client.dart';
import 'package:media_player/data/watch_together/watch_voice.dart';
import 'package:media_player/ui/watch_room_chat.dart';

import '../data/offline/offline_test_session.dart';

class _ChatClient extends WatchTogetherClient {
  _ChatClient({this.selfId, this.members})
    : super(
        session: OfflineTestSession('https://emby.example'),
        store: InMemoryKeyValueStore(),
      );
  final String? selfId;
  final List<WatchMember>? members;
  @override
  String? get memberId => selfId;
  final incoming = StreamController<WatchChatMessage>.broadcast(sync: true);
  @override
  Stream<WatchChatMessage> get liveChat => incoming.stream;
  @override
  bool get connected => true;
  @override
  WatchRoom get room => WatchRoom(
    roomId: 'room',
    code: 'test',
    capacity: 4,
    ownerMemberId: 'a',
    media: WatchMedia(
      itemId: 'm',
      mediaSourceId: 's',
      title: 'test',
      type: 'Movie',
      runTimeMs: 10000,
    ),
    playback: WatchPlayback(
      revision: 0,
      state: 'paused',
      positionMs: 0,
      serverTime: 0,
      waitingMemberIds: [],
    ),
    members: members ?? const <WatchMember>[],
    chatEnabled: true,
  );
  void deliver(String text) {
    final entry = WatchChatMessage.fromJson({
      'id': chat.value.length + 1,
      'memberId': 'a',
      'name': '甲',
      'text': text,
    });
    chat.value = [...chat.value, entry];
    incoming.add(entry);
  }

  @override
  Future<void> sendChat(String text) async {
    if (failNextSend) {
      failNextSend = false;
      throw const WatchTogetherException('DISCONNECTED', '连接中断');
    }
    deliver(text);
  }

  bool failNextSend = false;
  @override
  void dispose() {
    unawaited(incoming.close());
    super.dispose();
  }
}

void main() {
  testWidgets('messages stay in the transcript whatever the display mode', (
    tester,
  ) async {
    final c = _ChatClient();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: ValueListenableBuilder<WatchChatDisplay>(
                  valueListenable: c.chatDisplay,
                  builder: (context, display, _) => WatchRoomMessageLayer(
                    client: c,
                    display: display,
                    chromeVisible: false,
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  width: 304,
                  height: 500,
                  child: WatchChatPanel(
                    client: c,
                    roomId: 'room',
                    onClose: () {},
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    c.deliver('你好');
    await tester.pump();
    expect(find.text('甲：你好'), findsOneWidget);
    expect(find.text('甲  你好'), findsOneWidget);
    await tester.tap(find.byKey(const Key('watch-chat-display')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.ancestor(
        of: find.text('只显示角标'),
        matching: find.byType(CheckedPopupMenuItem<WatchChatDisplay>),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '暂停也能聊');
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    expect(find.text('甲  暂停也能聊'), findsOneWidget);
    expect(find.text('甲：暂停也能聊'), findsNothing);
    await tester.tap(find.byKey(const Key('watch-chat-display')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.ancestor(
        of: find.text('消息流'),
        matching: find.byType(CheckedPopupMenuItem<WatchChatDisplay>),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('甲：暂停也能聊'), findsNothing);
    expect(find.text('甲  暂停也能聊'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });

  testWidgets(
    'room messages flow over the video, expire after 6 s and stay in the transcript',
    (tester) async {
      final c = _ChatClient();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: WatchRoomMessageLayer(
                    client: c,
                    display: WatchChatDisplay.flow,
                    chromeVisible: false,
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: SizedBox(
                    width: 304,
                    height: 500,
                    child: WatchChatPanel(
                      client: c,
                      roomId: 'room',
                      onClose: () {},
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      c.deliver('你好');
      await tester.pump();
      expect(find.text('甲：你好'), findsOneWidget);
      expect(find.text('甲  你好'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.text('甲：你好'), findsNothing);
      expect(find.text('甲  你好'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    },
  );

  testWidgets('the flow uses the specified geometry and bubble styling', (
    tester,
  ) async {
    final c = _ChatClient();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 800,
              height: 300,
              child: WatchRoomMessageLayer(
                client: c,
                display: WatchChatDisplay.flow,
                chromeVisible: false,
              ),
            ),
          ),
        ),
      ),
    );
    c.deliver('消息');
    await tester.pump();
    final Finder flow = find.byKey(const Key('watch-message-flow'));
    final AnimatedPositioned positioned = tester.widget<AnimatedPositioned>(
      flow,
    );
    expect(positioned.left, 12);
    expect(positioned.bottom, 84);
    expect(positioned.width, 320);
    expect(positioned.duration, const Duration(milliseconds: 200));
    final Finder text = find.text('甲：消息');
    final Container bubble = tester.widget<Container>(
      find
          .ancestor(
            of: text,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Container &&
                  widget.decoration is BoxDecoration &&
                  (widget.decoration! as BoxDecoration).color ==
                      const Color(0x8C000000),
            ),
          )
          .first,
    );
    final BoxDecoration decoration = bubble.decoration! as BoxDecoration;
    expect(decoration.color, const Color(0x8C000000));
    expect(decoration.borderRadius, BorderRadius.circular(12));
    expect(
      bubble.padding,
      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    );
    final Text message = tester.widget<Text>(text);
    expect(message.style?.fontSize, 13);
    expect(message.style?.color, Colors.white);
    expect(message.maxLines, 2);
    expect(message.overflow, TextOverflow.ellipsis);
    final Finder enter = find
        .ancestor(
          of: text,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is TweenAnimationBuilder<double> &&
                widget.duration == const Duration(milliseconds: 250),
          ),
        )
        .first;
    expect(
      tester.widget<TweenAnimationBuilder<double>>(enter).curve,
      Curves.easeOutCubic,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });

  testWidgets('fly messages use the specified lanes, bubble and text styling', (
    tester,
  ) async {
    final c = _ChatClient();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 800,
              height: 450,
              child: WatchRoomMessageLayer(
                client: c,
                display: WatchChatDisplay.fly,
                chromeVisible: false,
              ),
            ),
          ),
        ),
      ),
    );
    c.deliver('消息1');
    c.deliver('消息2');
    await tester.pump();
    final Finder first = find.text('甲：消息1');
    final Finder second = find.text('甲：消息2');
    expect(
      tester
          .widget<Positioned>(
            find.ancestor(of: first, matching: find.byType(Positioned)).first,
          )
          .top,
      8,
    );
    expect(
      tester
          .widget<Positioned>(
            find.ancestor(of: second, matching: find.byType(Positioned)).first,
          )
          .top,
      34,
    );
    final Finder firstBubble = find
        .ancestor(
          of: first,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Container &&
                widget.decoration is BoxDecoration &&
                (widget.decoration! as BoxDecoration).color ==
                    const Color(0x66000000),
          ),
        )
        .first;
    final Container bubble = tester.widget<Container>(firstBubble);
    final BoxDecoration decoration = bubble.decoration! as BoxDecoration;
    expect(decoration.color, const Color(0x66000000));
    expect(decoration.borderRadius, BorderRadius.circular(10));
    expect(decoration.border, Border.all(color: watchMemberColor('a')));
    expect(
      bubble.padding,
      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    );
    final Text message = tester.widget<Text>(first);
    final painter = TextPainter(
      text: message.textSpan,
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      maxLines: 1,
    )..layout();
    expect(tester.getSize(firstBubble).width, painter.width + 18);
    painter.dispose();
    expect(message.style?.fontSize, 15);
    expect(message.style?.fontWeight, FontWeight.w600);
    expect(message.maxLines, 1);
    expect(message.softWrap, false);
    expect(
      find.descendant(
        of: find.byType(WatchRoomMessageLayer),
        matching: find.byType(IgnorePointer),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });

  testWidgets('the flow keeps the three newest messages', (tester) async {
    final c = _ChatClient();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WatchRoomMessageLayer(
            client: c,
            display: WatchChatDisplay.flow,
            chromeVisible: false,
          ),
        ),
      ),
    );
    for (var i = 1; i <= 4; i++) {
      c.deliver('消息$i');
    }
    await tester.pump();
    expect(find.text('甲：消息1'), findsNothing);
    for (var i = 2; i <= 4; i++) {
      expect(find.text('甲：消息$i'), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });

  testWidgets('the flow keeps all three two-line messages inside its clip', (
    tester,
  ) async {
    final c = _ChatClient();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 800,
              height: 300,
              child: WatchRoomMessageLayer(
                client: c,
                display: WatchChatDisplay.flow,
                chromeVisible: false,
              ),
            ),
          ),
        ),
      ),
    );
    final texts = List<String>.generate(
      3,
      (i) => '第${i + 1}条${List<String>.filled(10, '长内容').join()}',
    );
    for (final text in texts) {
      c.deliver(text);
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    final Rect flow = tester.getRect(
      find.byKey(const Key('watch-message-flow')),
    );
    for (final text in texts) {
      final Rect message = tester.getRect(find.text('甲：$text'));
      expect(message.bottom, lessThanOrEqualTo(flow.bottom + 0.5));
    }
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });

  testWidgets('changing display clears messages without replaying them', (
    tester,
  ) async {
    final c = _ChatClient();
    var display = WatchChatDisplay.flow;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return WatchRoomMessageLayer(
                client: c,
                display: display,
                chromeVisible: false,
              );
            },
          ),
        ),
      ),
    );
    c.deliver('旧消息');
    await tester.pump();
    expect(find.text('甲：旧消息'), findsOneWidget);
    update(() => display = WatchChatDisplay.badge);
    await tester.pump();
    expect(find.text('甲：旧消息'), findsNothing);
    expect(find.byKey(const Key('watch-message-flow')), findsNothing);
    update(() => display = WatchChatDisplay.flow);
    await tester.pump();
    expect(find.byKey(const Key('watch-message-flow')), findsOneWidget);
    expect(find.text('甲：旧消息'), findsNothing);
    c.deliver('新消息');
    await tester.pump();
    expect(find.text('甲：新消息'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });

  testWidgets('changing the message client clears and resubscribes', (
    tester,
  ) async {
    final first = _ChatClient();
    final second = _ChatClient();
    Widget layer(WatchTogetherClient client) => MaterialApp(
      home: Scaffold(
        body: WatchRoomMessageLayer(
          client: client,
          display: WatchChatDisplay.flow,
          chromeVisible: false,
        ),
      ),
    );
    await tester.pumpWidget(layer(first));
    first.deliver('旧消息');
    await tester.pump();
    expect(find.text('甲：旧消息'), findsOneWidget);
    await tester.pumpWidget(layer(second));
    await tester.pump();
    expect(find.text('甲：旧消息'), findsNothing);
    first.deliver('迟到消息');
    await tester.pump();
    expect(find.text('甲：迟到消息'), findsNothing);
    second.deliver('新消息');
    await tester.pump();
    expect(find.text('甲：新消息'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    first.dispose();
    second.dispose();
  });

  testWidgets('the chat pill labels every non-idle voice phase', (
    tester,
  ) async {
    final c = _ChatClient();
    final messages = WatchRoomMessages(c, isOnScreen: () => false);
    var opens = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WatchChatToggle(
            client: c,
            roomId: 'room',
            messages: messages,
            showIdle: false,
            onPressed: () => opens++,
          ),
        ),
      ),
    );
    expect(find.text('房间聊天'), findsNothing);
    const labels = <WatchVoicePhase, String>{
      WatchVoicePhase.incoming: '语音来电',
      WatchVoicePhase.outgoing: '等待接听',
      WatchVoicePhase.connecting: '语音连接中',
      WatchVoicePhase.talking: '通话中',
    };
    for (final entry in labels.entries) {
      c.voice.phase = entry.key;
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      c.voice.notifyListeners();
      await tester.pump();
      expect(find.text(entry.value), findsOneWidget);
      await tester.tap(find.text(entry.value));
      await tester.pump();
    }
    expect(opens, labels.length);
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });

  testWidgets('fly mode queues messages instead of dropping them', (
    tester,
  ) async {
    final c = _ChatClient();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 800,
              height: 450,
              child: WatchRoomMessageLayer(
                client: c,
                display: WatchChatDisplay.fly,
                chromeVisible: false,
              ),
            ),
          ),
        ),
      ),
    );
    for (var i = 1; i <= 5; i++) {
      c.deliver('消息$i');
    }
    await tester.pump();
    final initiallyVisible = <int>{
      for (var i = 1; i <= 5; i++)
        if (find.text('甲：消息$i').evaluate().isNotEmpty) i,
    };
    expect(initiallyVisible.length, lessThanOrEqualTo(2));
    final seen = <int>{};
    for (var frame = 0; frame < 300; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 1; i <= 5; i++) {
        if (find.text('甲：消息$i').evaluate().isNotEmpty) {
          seen.add(i);
        }
      }
    }
    expect(seen, <int>{1, 2, 3, 4, 5});
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });

  testWidgets('fly waiting queue keeps only the newest twenty messages', (
    tester,
  ) async {
    final c = _ChatClient();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 800,
              height: 450,
              child: WatchRoomMessageLayer(
                client: c,
                display: WatchChatDisplay.fly,
                chromeVisible: false,
              ),
            ),
          ),
        ),
      ),
    );
    for (var i = 1; i <= 23; i++) {
      c.deliver('消息$i');
    }
    await tester.pump();
    final seen = <int>{};
    for (var frame = 0; frame < 360; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 1; i <= 23; i++) {
        if (find.text('甲：消息$i').evaluate().isNotEmpty) {
          seen.add(i);
        }
      }
    }
    expect(seen, isNot(contains(3)));
    for (var i = 1; i <= 23; i++) {
      if (i != 3) {
        expect(seen, contains(i), reason: 'message $i should still be shown');
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });

  testWidgets('fly lanes preserve the 24 dp gap and prefer lane zero', (
    tester,
  ) async {
    final c = _ChatClient();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 800,
              height: 450,
              child: WatchRoomMessageLayer(
                client: c,
                display: WatchChatDisplay.fly,
                chromeVisible: false,
              ),
            ),
          ),
        ),
      ),
    );
    c.deliver('消息1');
    c.deliver('消息2');
    c.deliver('消息3');
    await tester.pump();
    final Finder first = find.text('甲：消息1');
    final Finder second = find.text('甲：消息2');
    final Finder third = find.text('甲：消息3');
    expect(first, findsOneWidget);
    expect(second, findsOneWidget);
    expect(third, findsNothing);
    expect(tester.getTopLeft(second).dy - tester.getTopLeft(first).dy, 26);
    final Finder firstBubble = find
        .ancestor(of: first, matching: find.byType(Container))
        .first;
    await tester.pump(const Duration(milliseconds: 500));
    expect(third, findsNothing);
    for (var frame = 0; frame < 1000 && third.evaluate().isEmpty; frame++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(third, findsOneWidget);
    final Finder thirdBubble = find
        .ancestor(of: third, matching: find.byType(Container))
        .first;
    final Rect firstRect = tester.getRect(firstBubble);
    final Rect thirdRect = tester.getRect(thirdBubble);
    expect(thirdRect.left - firstRect.right, closeTo(24, .1));
    expect(thirdRect.top, firstRect.top);
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });

  testWidgets('fly mode advances at a constant width per second', (
    tester,
  ) async {
    final c = _ChatClient();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 800,
              height: 450,
              child: WatchRoomMessageLayer(
                client: c,
                display: WatchChatDisplay.fly,
                chromeVisible: false,
              ),
            ),
          ),
        ),
      ),
    );
    c.deliver('匀速');
    await tester.pump();
    final Finder message = find.text('甲：匀速');
    final double start = tester.getTopLeft(message).dx;
    await tester.pump(const Duration(milliseconds: 100));
    final double first = tester.getTopLeft(message).dx;
    await tester.pump(const Duration(milliseconds: 100));
    final double second = tester.getTopLeft(message).dx;
    const double step = 800 / 6 * .1;
    expect(start - first, closeTo(step, .1));
    expect(first - second, closeTo(step, .1));
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });

  testWidgets('badge mode counts unread until the chat opens', (tester) async {
    final c = _ChatClient();
    final messages = WatchRoomMessages(c, isOnScreen: () => false);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WatchChatToggle(
            client: c,
            roomId: 'room',
            messages: messages,
            onPressed: () {},
          ),
        ),
      ),
    );
    c.deliver('第一条');
    c.deliver('第二条');
    await tester.pump();
    expect(messages.unread, 2);
    expect(
      find.descendant(
        of: find.byKey(const Key('watch-chat-toggle')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    messages.markRead();
    await tester.pump();
    expect(messages.unread, 0);
    expect(
      find.descendant(
        of: find.byKey(const Key('watch-chat-toggle')),
        matching: find.text('2'),
      ),
      findsNothing,
    );
    for (var i = 0; i < 100; i++) {
      c.deliver('消息$i');
    }
    await tester.pump();
    expect(messages.unread, 100);
    expect(
      find.descendant(
        of: find.byKey(const Key('watch-chat-toggle')),
        matching: find.text('99+'),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    messages.dispose();
    c.dispose();
  });

  testWidgets('own messages read as 我 and never count as unread', (
    tester,
  ) async {
    final c = _ChatClient(selfId: 'a');
    final messages = WatchRoomMessages(c, isOnScreen: () => false);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: WatchRoomMessageLayer(
                  client: c,
                  display: WatchChatDisplay.flow,
                  chromeVisible: false,
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  width: 304,
                  height: 500,
                  child: WatchChatPanel(
                    client: c,
                    roomId: 'room',
                    onClose: () {},
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    c.deliver('你好');
    await tester.pump();
    expect(messages.unread, 0);
    expect(find.text('我：你好'), findsOneWidget);
    expect(find.text('我  你好'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    messages.dispose();
    c.dispose();
  });

  testWidgets('chat panel counts only connected members in its title', (
    tester,
  ) async {
    const members = <WatchMember>[
      WatchMember(
        memberId: 'a',
        name: '甲',
        role: 'owner',
        connected: true,
        status: 'playing',
        lagging: false,
      ),
      WatchMember(
        memberId: 'b',
        name: '乙',
        role: 'member',
        connected: true,
        status: 'paused',
        lagging: false,
      ),
      WatchMember(
        memberId: 'c',
        name: '丙',
        role: 'member',
        connected: false,
        status: 'offline',
        lagging: false,
      ),
    ];
    final c = _ChatClient(members: members);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 304,
            height: 500,
            child: WatchChatPanel(client: c, roomId: 'room', onClose: () {}),
          ),
        ),
      ),
    );
    final Finder title = find.text('房间聊天 · 2 人');
    expect(title, findsOneWidget);
    final TextStyle style = tester.widget<Text>(title).style!;
    expect(style.fontSize, 16);
    expect(style.fontWeight, FontWeight.w600);
    expect(style.color, Colors.white);
    expect(tester.widget<Text>(title).maxLines, 1);
    expect(tester.widget<Text>(title).overflow, TextOverflow.ellipsis);
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();

    final disconnected = _ChatClient(members: <WatchMember>[members.last]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 304,
            height: 500,
            child: WatchChatPanel(
              client: disconnected,
              roomId: 'room',
              onClose: () {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('房间聊天'), findsOneWidget);
    expect(find.text('房间聊天 · 0 人'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    disconnected.dispose();
  });

  testWidgets('chat panel hides its header below 200 dp', (tester) async {
    final c = _ChatClient();
    Future<void> pumpPanel(double height) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 304,
              height: height,
              child: WatchChatPanel(client: c, roomId: 'room', onClose: () {}),
            ),
          ),
        ),
      );
    }

    await pumpPanel(200);
    expect(find.text('房间聊天'), findsOneWidget);
    expect(find.byKey(const Key('watch-chat-close')), findsOneWidget);
    expect(find.byKey(const Key('watch-chat-display')), findsOneWidget);

    await pumpPanel(199);
    expect(find.text('房间聊天'), findsNothing);
    expect(find.byKey(const Key('watch-chat-close')), findsNothing);
    expect(find.byKey(const Key('watch-chat-display')), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });

  testWidgets('the display menu switches modes', (tester) async {
    final c = _ChatClient();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WatchChatDisplayMenu(client: c)),
      ),
    );
    final Finder menuKey = find.byKey(const Key('watch-chat-display'));
    final PopupMenuButton<WatchChatDisplay> menu = tester.widget(menuKey);
    expect(menu.tooltip, '房间消息显示方式');
    expect(tester.getSize(menuKey).height, 48);
    final SizedBox menuChild = menu.child! as SizedBox;
    expect(menuChild.height, 48);
    final Padding menuPadding = tester.widget<Padding>(
      find.descendant(of: menuKey, matching: find.byType(Padding)).first,
    );
    expect(menuPadding.padding, const EdgeInsets.symmetric(horizontal: 8));
    final Text menuLabel = tester.widget<Text>(find.text('消息流'));
    expect(menuLabel.style?.fontSize, 13);
    expect(menuLabel.style?.color, const Color(0xCCFFFFFF));
    final Icon menuIcon = tester.widget<Icon>(
      find.descendant(
        of: menuKey,
        matching: find.byIcon(Icons.arrow_drop_down),
      ),
    );
    expect(menuIcon.size, 18);
    expect(menuIcon.color, const Color(0xCCFFFFFF));
    await tester.tap(menuKey);
    await tester.pumpAndSettle();
    final items = find.byType(CheckedPopupMenuItem<WatchChatDisplay>);
    expect(items, findsNWidgets(3));
    expect(
      tester
          .widgetList<CheckedPopupMenuItem<WatchChatDisplay>>(items)
          .map((item) => (item.value, item.checked)),
      <(WatchChatDisplay, bool)>[
        (WatchChatDisplay.flow, true),
        (WatchChatDisplay.fly, false),
        (WatchChatDisplay.badge, false),
      ],
    );
    await tester.tap(
      find.ancestor(
        of: find.text('飘屏'),
        matching: find.byType(CheckedPopupMenuItem<WatchChatDisplay>),
      ),
    );
    await tester.pumpAndSettle();
    expect(c.chatDisplay.value, WatchChatDisplay.fly);
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });

  testWidgets(
    'the composer button opens the quick composer and closes after delivery',
    (tester) async {
      final c = _ChatClient();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WatchComposeButton(client: c, roomId: 'room'),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('watch-compose')));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      expect(find.byType(TextField), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TextField),
          matching: find.text('说点什么…'),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('发送'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '房间消息');
      c.failNextSend = true;
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
      expect(find.text('连接中断'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(c.chat.value.single.text, '房间消息');
      expect(find.byType(TextField), findsNothing);
      expect(find.text('说点什么…'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    },
  );

  testWidgets('chat button onOpen replaces the legacy bottom sheet', (
    tester,
  ) async {
    final c = _ChatClient();
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WatchChatButton(
            client: c,
            roomId: 'room',
            onOpen: () => opened = true,
          ),
        ),
      ),
    );
    await tester.tap(find.text('房间聊天'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    expect(find.byType(TextField), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });

  testWidgets(
    'the lobby chat panel lists coloured rows without the overlay toggle',
    (tester) async {
      final c = _ChatClient();
      c.deliver('你好');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WatchChatButton(client: c, roomId: 'room'),
          ),
        ),
      );
      await tester.tap(find.text('房间聊天'));
      await tester.pumpAndSettle();
      final row = find.text('甲  你好');
      expect(row, findsOneWidget);
      expect(find.byTooltip('隐藏聊天弹幕'), findsNothing);
      final text = tester.widget<Text>(row);
      final span = text.textSpan! as TextSpan;
      final name = span.children!.first as TextSpan;
      expect(name.style?.color, watchMemberColor('a'));
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    },
  );

  testWidgets('portrait pane compose opens the shared quick composer', (
    tester,
  ) async {
    final c = _ChatClient();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WatchChatPane(client: c, roomId: 'room'),
        ),
      ),
    );
    final Finder compose = find.byKey(const Key('watch-pane-compose'));
    final Finder bar = find.descendant(
      of: compose,
      matching: find.byType(Container),
    );
    expect(tester.getSize(bar).height, 60);
    final Container container = tester.widget<Container>(bar);
    final BoxDecoration decoration = container.decoration! as BoxDecoration;
    expect(container.constraints?.maxHeight, 40);
    final Finder paintedBar = find.byWidgetPredicate(
      (widget) => widget is DecoratedBox && widget.decoration == decoration,
    );
    expect(tester.getSize(paintedBar).height, 40);
    expect(container.margin, const EdgeInsets.fromLTRB(12, 8, 12, 12));
    expect(container.padding, const EdgeInsets.symmetric(horizontal: 16));
    expect(decoration.color, const Color(0x1AFFFFFF));
    expect(decoration.borderRadius, BorderRadius.circular(20));
    final TextStyle hintStyle = tester.widget<Text>(find.text('说点什么…')).style!;
    expect(hintStyle.fontSize, 14);
    expect(hintStyle.color, Colors.white60);
    final Icon send = tester.widget<Icon>(
      find.descendant(of: compose, matching: find.byIcon(Icons.send)),
    );
    expect(send.size, 20);
    expect(send.color, Colors.white60);
    await tester.tap(compose);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    expect(find.byType(TextField), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });

  test('member colours are stable', () {
    const vectors = <String, int>{
      'a': 4,
      'self': 1,
      'other': 3,
      'm1': 3,
      'm2': 2,
      'member-3': 5,
    };
    for (final entry in vectors.entries) {
      expect(watchMemberColorIndex(entry.key), entry.value);
      expect(watchMemberColor(entry.key), watchMemberPalette[entry.value]);
    }
    expect(watchMemberColorIndex('a'), 4);
    expect(watchChatDisplayLabel(WatchChatDisplay.flow), '消息流');
    expect(watchChatDisplayLabel(WatchChatDisplay.fly), '飘屏');
    expect(watchChatDisplayLabel(WatchChatDisplay.badge), '只显示角标');
  });

  test('chat display defaults to flow and is disposed with the client', () {
    final c = _ChatClient();
    final display = c.chatDisplay;
    expect(display.value, WatchChatDisplay.flow);
    c.dispose();
    expect(() => display.addListener(() {}), throwsFlutterError);
  });
}
