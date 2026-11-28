import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_player/data/storage/key_value_store.dart';
import 'package:media_player/data/watch_together/watch_together_client.dart';
import 'package:media_player/ui/watch_room_chat.dart';

import '../data/offline/offline_test_session.dart';

class _ChatClient extends WatchTogetherClient {
  _ChatClient()
    : super(
        session: OfflineTestSession('https://emby.example'),
        store: InMemoryKeyValueStore(),
      );
  final incoming = StreamController<WatchChatMessage>.broadcast(sync: true);
  @override
  Stream<WatchChatMessage> get liveChat => incoming.stream;
  @override
  bool get connected => true;
  @override
  WatchRoom get room => const WatchRoom(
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
    members: [],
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
  Future<void> sendChat(String text) async => deliver(text);
  @override
  void dispose() {
    unawaited(incoming.close());
    super.dispose();
  }
}

void main() {
  testWidgets(
    'live chat arrives while paused; hidden and earlier messages stay in the transcript',
    (tester) async {
      final c = _ChatClient();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: WatchLiveDanmaku(client: c, roomId: 'room'),
                ),
                WatchChatButton(client: c, roomId: 'room'),
              ],
            ),
          ),
        ),
      );
      c.deliver('你好');
      await tester.pump();
      expect(find.text('甲：你好'), findsOneWidget);
      await tester.tap(find.text('房间聊天'));
      await tester.pumpAndSettle();
      expect(find.text('甲  你好'), findsOneWidget);
      await tester.tap(find.byTooltip('隐藏聊天弹幕'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '暂停也能聊');
      await tester.tap(find.byTooltip('发送弹幕'));
      await tester.pump();
      expect(find.text('甲  暂停也能聊'), findsOneWidget);
      expect(find.text('甲：暂停也能聊'), findsNothing);
      await tester.tap(find.byTooltip('显示聊天弹幕'));
      await tester.pump();
      expect(find.text('甲：暂停也能聊'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    },
  );
}
