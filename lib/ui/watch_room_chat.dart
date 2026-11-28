import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/watch_together/watch_together_client.dart';
import '../data/watch_together/watch_voice.dart';

class WatchChatButton extends StatelessWidget {
  const WatchChatButton({
    super.key,
    required this.client,
    required this.roomId,
    this.compact = false,
    this.controlsVisible = true,
  });
  final WatchTogetherClient client;
  final String roomId;
  final bool compact, controlsVisible;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([client, client.voice]),
    builder: (context, _) {
      final room = client.room;
      if (room?.roomId != roomId || room?.chatEnabled != true) {
        return const SizedBox.shrink();
      }
      final phase = client.voice.phase;
      final incoming = phase == WatchVoicePhase.incoming;
      if (compact && !controlsVisible && !incoming) {
        return const SizedBox.shrink();
      }
      final label = switch (phase) {
        WatchVoicePhase.incoming => '语音来电',
        WatchVoicePhase.outgoing => '等待接听',
        WatchVoicePhase.connecting => '语音连接中',
        WatchVoicePhase.talking => '通话中',
        _ => '房间聊天',
      };
      void open() => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _ChatPanel(client: client, roomId: roomId),
      );
      final icon = Icon(
        phase == WatchVoicePhase.idle ? Icons.chat_bubble_outline : Icons.call,
      );
      if (compact) {
        return Material(
          color: Colors.black54,
          borderRadius: BorderRadius.circular(20),
          child: TextButton.icon(
            onPressed: open,
            icon: icon,
            label: Text(label),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              minimumSize: const Size(64, 36),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
          ),
        );
      }
      return TextButton.icon(onPressed: open, icon: icon, label: Text(label));
    },
  );
}

class _ChatPanel extends StatefulWidget {
  const _ChatPanel({required this.client, required this.roomId});
  final WatchTogetherClient client;
  final String roomId;
  @override
  State<_ChatPanel> createState() => _ChatPanelState();
}

class _ChatPanelState extends State<_ChatPanel> {
  bool calling = false;
  String? error;

  Future<void> call(Future<void> Function() action) async {
    if (calling || widget.client.room?.roomId != widget.roomId) return;
    setState(() {
      calling = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        error = e is WatchTogetherException ? e.message : '语音操作失败，请重试';
      }
    } finally {
      if (mounted) setState(() => calling = false);
    }
  }

  Widget voiceControls(WatchRoom room) {
    final client = widget.client, voice = client.voice;
    final phase = voice.phase;
    final peers = room.members
        .where((m) => m.memberId != client.memberId && m.connected && m.voice)
        .toList();
    final name =
        room.members.where((m) => m.memberId == voice.peer).firstOrNull?.name ??
        '对方';
    if (phase == WatchVoicePhase.idle) {
      return Row(
        children: [
          Expanded(
            child: Text(
              voice.notice ?? (peers.isEmpty ? '等待可通话的成员' : '双人语音'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (peers.length <= 1)
            TextButton.icon(
              icon: const Icon(Icons.call_outlined),
              label: const Text('发起语音'),
              onPressed: peers.isEmpty || calling || !client.connected
                  ? null
                  : () => call(() => voice.invite(peers.single.memberId)),
            )
          else
            PopupMenuButton<String>(
              tooltip: '选择通话成员',
              onSelected: (id) => call(() => voice.invite(id)),
              itemBuilder: (_) => [
                for (final p in peers)
                  PopupMenuItem(value: p.memberId, child: Text(p.name)),
              ],
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Text('发起语音'),
              ),
            ),
        ],
      );
    }
    final status = switch (phase) {
      WatchVoicePhase.incoming => '$name 邀请你通话',
      WatchVoicePhase.outgoing => '等待 $name 接听',
      WatchVoicePhase.connecting => '正在连接语音…',
      _ =>
        voice.peerSpeaking
            ? '$name 正在说话'
            : voice.receiving
            ? '通话中 · 正在接收语音'
            : '通话中',
    };
    return Row(
      children: [
        Expanded(
          child: Text(status, maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
        if (phase == WatchVoicePhase.incoming)
          TextButton(
            onPressed: calling ? null : () => call(voice.accept),
            child: const Text('接听'),
          ),
        if (phase == WatchVoicePhase.talking)
          TextButton(
            onPressed: voice.mute,
            child: Text(voice.muted ? '取消静音' : '静音'),
          ),
        TextButton(
          onPressed: calling ? null : () => call(voice.hangup),
          child: Text(phase == WatchVoicePhase.incoming ? '谢绝' : '挂断'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.client;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: math.max(
              60,
              math.min(480, MediaQuery.sizeOf(context).height * .86 - keyboard),
            ),
          ),
          child: ListenableBuilder(
            listenable: Listenable.merge([c, c.voice, c.chat, c.showChat]),
            builder: (context, _) {
              final room = c.room;
              if (room == null || room.roomId != widget.roomId) {
                return ListTile(
                  title: const Text('房间已结束'),
                  trailing: CloseButton(
                    onPressed: () => Navigator.pop(context),
                  ),
                );
              }
              return LayoutBuilder(
                builder: (context, box) {
                  final compact = box.maxHeight < 200;
                  return Column(
                    children: [
                      if (!compact)
                        Row(
                          children: [
                            const SizedBox(width: 16),
                            const Expanded(
                              child: Text(
                                '房间聊天',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: c.showChat.value ? '隐藏聊天弹幕' : '显示聊天弹幕',
                              onPressed: () =>
                                  c.showChat.value = !c.showChat.value,
                              icon: Icon(
                                c.showChat.value
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                              ),
                            ),
                            CloseButton(
                              onPressed: () => Navigator.pop(context),
                            ),
                          ],
                        ),
                      if (!compact && Platform.isAndroid && room.voiceEnabled)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: voiceControls(room),
                        ),
                      Expanded(
                        child: ListView.builder(
                          reverse: true,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: c.chat.value.length,
                          itemBuilder: (_, i) {
                            final msg =
                                c.chat.value[c.chat.value.length - 1 - i];
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Text('${msg.name}  ${msg.text}'),
                            );
                          },
                        ),
                      ),
                      if (error != null && !compact)
                        Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      _MessageInput(client: c, roomId: widget.roomId),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The player opens directly into a focused, single-line composer.
class WatchDanmakuButton extends StatelessWidget {
  const WatchDanmakuButton({
    super.key,
    required this.client,
    required this.roomId,
  });

  final WatchTogetherClient client;
  final String roomId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: client,
    builder: (context, _) {
      final room = client.room;
      if (room?.roomId != roomId || room?.chatEnabled != true) {
        return const SizedBox.shrink();
      }
      return TextButton.icon(
        icon: const Icon(Icons.subtitles_outlined, size: 18),
        label: const Text('发弹幕'),
        style: TextButton.styleFrom(
          alignment: Alignment.centerLeft,
          backgroundColor: Colors.white12,
          foregroundColor: Colors.white,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 14),
        ),
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          barrierColor: Colors.black26,
          showDragHandle: false,
          builder: (context) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: SafeArea(
              top: false,
              child: _MessageInput(client: client, roomId: roomId, quick: true),
            ),
          ),
        ),
      );
    },
  );
}

class _MessageInput extends StatefulWidget {
  const _MessageInput({
    required this.client,
    required this.roomId,
    this.quick = false,
  });
  final WatchTogetherClient client;
  final String roomId;
  final bool quick;

  @override
  State<_MessageInput> createState() => _MessageInputState();
}

class _MessageInputState extends State<_MessageInput> {
  final input = TextEditingController();
  bool sending = false;
  String? error;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final value = input.text.trim();
    final client = widget.client;
    if (sending ||
        value.isEmpty ||
        !client.connected ||
        client.room?.roomId != widget.roomId) {
      return;
    }
    setState(() {
      sending = true;
      error = null;
    });
    try {
      await client.sendChat(value);
      if (!mounted || input.text.trim() != value) return;
      input.clear();
      if (widget.quick && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) error = e is WatchTogetherException ? e.message : '发送失败，请重试';
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.client,
    builder: (context, _) {
      final inRoom = widget.client.room?.roomId == widget.roomId;
      final enabled = inRoom && widget.client.connected;
      final hint = !inRoom
          ? '房间已结束'
          : enabled
          ? '发条房间弹幕'
          : '正在重新连接…';
      return Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 12,
          vertical: widget.quick ? 6 : 0,
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: input,
                autofocus: widget.quick,
                enabled: enabled,
                maxLength: 160,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => send(),
                decoration: InputDecoration(
                  hintText: hint,
                  errorText: error,
                  counterText: '',
                  isDense: true,
                ),
              ),
            ),
            IconButton(
              tooltip: '发送弹幕',
              onPressed: sending || !enabled ? null : send,
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      );
    },
  );
}

/// Live messages follow arrival time, including while the movie is paused.
class WatchLiveDanmaku extends StatefulWidget {
  const WatchLiveDanmaku({
    super.key,
    required this.client,
    required this.roomId,
  });
  final WatchTogetherClient client;
  final String roomId;
  @override
  State<WatchLiveDanmaku> createState() => _WatchLiveDanmakuState();
}

class _WatchLiveDanmakuState extends State<WatchLiveDanmaku> {
  StreamSubscription<WatchChatMessage>? sub;
  final lanes = <int, WatchChatMessage>{};
  void listen() {
    sub = widget.client.liveChat.listen((m) {
      if (!mounted ||
          widget.client.room?.roomId != widget.roomId ||
          !widget.client.showChat.value) {
        return;
      }
      final lane = [0, 1, 2].where((n) => !lanes.containsKey(n)).firstOrNull;
      if (lane != null) setState(() => lanes[lane] = m);
    });
    widget.client.showChat.addListener(visibility);
  }

  void visibility() {
    setState(lanes.clear);
  }

  @override
  void initState() {
    super.initState();
    listen();
  }

  @override
  void didUpdateWidget(WatchLiveDanmaku old) {
    super.didUpdateWidget(old);
    if (old.client != widget.client || old.roomId != widget.roomId) {
      sub?.cancel();
      old.client.showChat.removeListener(visibility);
      lanes.clear();
      listen();
    }
  }

  @override
  void dispose() {
    sub?.cancel();
    widget.client.showChat.removeListener(visibility);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ClipRect(
      child: LayoutBuilder(
        builder: (_, box) => Stack(
          children: [
            for (final entry in lanes.entries)
              Positioned(
                top: box.maxHeight * .20 + entry.key * 22,
                left: 0,
                right: 0,
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(entry.value.id),
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(seconds: 6),
                  onEnd: () {
                    if (mounted && lanes[entry.key]?.id == entry.value.id) {
                      setState(() => lanes.remove(entry.key));
                    }
                  },
                  builder: (_, v, child) => Transform.translate(
                    offset: Offset(box.maxWidth * (1 - v), 0),
                    child: FractionalTranslation(
                      translation: Offset(-v, 0),
                      child: child,
                    ),
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${entry.value.name}：${entry.value.text}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        shadows: [
                          Shadow(color: Colors.black, blurRadius: 4),
                          Shadow(color: Colors.black, offset: Offset(1, 1)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
