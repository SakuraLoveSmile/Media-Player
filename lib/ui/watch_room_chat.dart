import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../data/watch_together/watch_together_client.dart';
import '../data/watch_together/watch_voice.dart';
import 'player_tool_pill.dart';
import 'theme/app_theme.dart';

class WatchChatButton extends StatelessWidget {
  const WatchChatButton({
    super.key,
    required this.client,
    required this.roomId,
    this.compact = false,
    this.controlsVisible = true,
    this.onOpen,
  });
  final WatchTogetherClient client;
  final String roomId;
  final bool compact, controlsVisible;
  final VoidCallback? onOpen;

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
      void open() {
        final callback = onOpen;
        if (callback != null) {
          callback();
          return;
        }
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => _ChatPanel(client: client, roomId: roomId),
        );
      }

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

class _ChatPanel extends StatelessWidget {
  const _ChatPanel({required this.client, required this.roomId});
  final WatchTogetherClient client;
  final String roomId;

  @override
  Widget build(BuildContext context) {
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
            listenable: Listenable.merge(<Listenable>[
              client,
              client.voice,
              client.chat,
            ]),
            builder: (context, _) {
              final room = client.room;
              if (room == null || room.roomId != roomId) {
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
                    children: <Widget>[
                      if (!compact)
                        Row(
                          children: <Widget>[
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
                            CloseButton(
                              onPressed: () => Navigator.pop(context),
                            ),
                          ],
                        ),
                      Expanded(
                        child: _RoomChatBody(
                          client: client,
                          roomId: roomId,
                          compact: compact,
                          inlineInput: true,
                        ),
                      ),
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
          ? '说点什么…'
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
              tooltip: '发送',
              onPressed: sending || !enabled ? null : send,
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      );
    },
  );
}

const List<Color> watchMemberPalette = <Color>[
  Color(0xFF5DCAA5),
  Color(0xFFF0997B),
  Color(0xFFAFA9EC),
  Color(0xFFEF9F27),
  Color(0xFF85B7EB),
  Color(0xFFED93B1),
];

/// 32-bit FNV-1a over UTF-16 code units, modulo the member palette length.
int watchMemberColorIndex(String memberId) {
  var h = 0x811C9DC5;
  for (final int c in memberId.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h % watchMemberPalette.length;
}

Color watchMemberColor(String memberId) =>
    watchMemberPalette[watchMemberColorIndex(memberId)];

String watchChatDisplayLabel(WatchChatDisplay display) => switch (display) {
  WatchChatDisplay.flow => '消息流',
  WatchChatDisplay.fly => '飘屏',
  WatchChatDisplay.badge => '只显示角标',
};

bool _roomChatAvailable(WatchTogetherClient client, String roomId) =>
    client.room?.roomId == roomId && client.room?.chatEnabled == true;

String _memberName(WatchTogetherClient client, WatchChatMessage message) =>
    message.memberId == client.memberId ? '我' : message.name;

InlineSpan _messageSpan(
  WatchTogetherClient client,
  WatchChatMessage message, {
  required bool overlay,
  TextStyle? style,
}) => TextSpan(
  style: style,
  children: <InlineSpan>[
    TextSpan(
      text: _memberName(client, message),
      style: TextStyle(
        color: watchMemberColor(message.memberId),
        fontWeight: FontWeight.w600,
      ),
    ),
    TextSpan(text: '${overlay ? '：' : '  '}${message.text}'),
  ],
);

class _WatchMessageText extends StatelessWidget {
  const _WatchMessageText({
    required this.client,
    required this.message,
    required this.overlay,
    this.style,
    this.maxLines,
    this.overflow,
    this.softWrap,
  });

  final WatchTogetherClient client;
  final WatchChatMessage message;
  final bool overlay;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;

  @override
  Widget build(BuildContext context) => Text.rich(
    _messageSpan(client, message, overlay: overlay, style: style),
    style: style,
    maxLines: maxLines,
    overflow: overflow,
    softWrap: softWrap,
  );
}

/// Tracks messages that arrive while their room messages are not visible.
class WatchRoomMessages extends ChangeNotifier {
  WatchRoomMessages(this.client, {required bool Function() isOnScreen})
    // The public callback name and private field intentionally differ.
    // ignore: prefer_initializing_formals
    : _isOnScreen = isOnScreen {
    _subscription = client.liveChat.listen(_receive);
  }

  final WatchTogetherClient client;
  final bool Function() _isOnScreen;
  StreamSubscription<WatchChatMessage>? _subscription;
  int _unread = 0;
  bool _disposed = false;

  int get unread => _unread;

  void _receive(WatchChatMessage message) {
    if (_disposed || message.memberId == client.memberId || _isOnScreen()) {
      return;
    }
    _unread++;
    notifyListeners();
  }

  void markRead() {
    if (_disposed || _unread == 0) return;
    _unread = 0;
    notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _subscription?.cancel();
    _subscription = null;
    super.dispose();
  }
}

class _FlowMessage {
  _FlowMessage(this.message);

  final WatchChatMessage message;
  bool exiting = false;
  Timer? expiry;
  Timer? removal;

  void cancelTimers() {
    expiry?.cancel();
    removal?.cancel();
    expiry = null;
    removal = null;
  }
}

class _FlyMessage {
  _FlyMessage(this.message, this.width);

  final WatchChatMessage message;
  final double width;
  double x = 0;
}

const TextStyle _flyMessageStyle = TextStyle(
  color: Colors.white,
  fontSize: 15,
  fontWeight: FontWeight.w600,
);

/// Wall-clock room messages, independent of playback state and control locking.
class WatchRoomMessageLayer extends StatefulWidget {
  const WatchRoomMessageLayer({
    super.key,
    required this.client,
    required this.display,
    required this.chromeVisible,
  });

  final WatchTogetherClient client;
  final WatchChatDisplay display;
  final bool chromeVisible;

  @override
  State<WatchRoomMessageLayer> createState() => _WatchRoomMessageLayerState();
}

class _WatchRoomMessageLayerState extends State<WatchRoomMessageLayer>
    with SingleTickerProviderStateMixin {
  StreamSubscription<WatchChatMessage>? _subscription;
  late final Ticker _flyTicker;
  final List<_FlowMessage> _flow = <_FlowMessage>[];
  final List<List<_FlyMessage>> _flyLanes = <List<_FlyMessage>>[
    <_FlyMessage>[],
    <_FlyMessage>[],
  ];
  final Queue<_FlyMessage> _flyQueue = Queue<_FlyMessage>();
  double _videoWidth = 0;
  Duration _lastFlyElapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _subscription = widget.client.liveChat.listen(_receive);
    _flyTicker = createTicker(_advanceFly);
  }

  @override
  void didUpdateWidget(WatchRoomMessageLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client) {
      _subscription?.cancel();
      _subscription = widget.client.liveChat.listen(_receive);
      _clearMessages();
    } else if (oldWidget.display != widget.display) {
      _clearMessages();
    }
  }

  void _receive(WatchChatMessage message) {
    if (!mounted) return;
    switch (widget.display) {
      case WatchChatDisplay.flow:
        setState(() {
          if (_flow.length >= 3) {
            _flow.removeAt(0).cancelTimers();
          }
          final entry = _FlowMessage(message);
          _flow.add(entry);
          entry.expiry = Timer(const Duration(seconds: 6), () {
            if (!mounted || !_flow.contains(entry)) return;
            setState(() => entry.exiting = true);
            entry.removal = Timer(const Duration(milliseconds: 300), () {
              if (!mounted || !_flow.contains(entry)) return;
              setState(() => _flow.remove(entry));
              entry.cancelTimers();
            });
          });
        });
      case WatchChatDisplay.fly:
        final entry = _FlyMessage(message, _measureFlyWidth(message));
        setState(() {
          if (_flyQueue.length >= 20) {
            _flyQueue.removeFirst();
          }
          _flyQueue.add(entry);
          _launchQueuedFly();
          _syncFlyTicker();
        });
      case WatchChatDisplay.badge:
        break;
    }
  }

  double _measureFlyWidth(WatchChatMessage message) {
    final painter = TextPainter(
      text: _messageSpan(
        widget.client,
        message,
        overlay: true,
        style: _flyMessageStyle,
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width + 18;
    painter.dispose();
    return width;
  }

  int? _availableFlyLane() {
    for (var lane = 0; lane < _flyLanes.length; lane++) {
      final messages = _flyLanes[lane];
      if (messages.isEmpty ||
          messages.last.x + messages.last.width <= _videoWidth - 24) {
        return lane;
      }
    }
    return null;
  }

  void _launchQueuedFly() {
    if (_videoWidth <= 0) return;
    while (_flyQueue.isNotEmpty) {
      final lane = _availableFlyLane();
      if (lane == null) return;
      final entry = _flyQueue.removeFirst()..x = _videoWidth;
      _flyLanes[lane].add(entry);
    }
  }

  void _syncFlyTicker() {
    final hasWork =
        _flyLanes.any((lane) => lane.isNotEmpty) || _flyQueue.isNotEmpty;
    final shouldRun =
        widget.display == WatchChatDisplay.fly && hasWork && _videoWidth > 0;
    if (shouldRun && !_flyTicker.isActive) {
      _lastFlyElapsed = Duration.zero;
      _flyTicker.start();
    } else if (!shouldRun && _flyTicker.isActive) {
      _flyTicker.stop();
      _lastFlyElapsed = Duration.zero;
    }
  }

  void _advanceFly(Duration elapsed) {
    if (!mounted || widget.display != WatchChatDisplay.fly) return;
    if (_videoWidth <= 0) return;
    final Duration delta = elapsed - _lastFlyElapsed;
    _lastFlyElapsed = elapsed;
    if (delta <= Duration.zero) return;
    final seconds = delta.inMicroseconds / Duration.microsecondsPerSecond;
    final speed = _videoWidth / 6;
    setState(() {
      for (final lane in _flyLanes) {
        for (final entry in lane) {
          entry.x -= speed * seconds;
        }
        lane.removeWhere((entry) => entry.x <= -entry.width);
      }
      _launchQueuedFly();
    });
    _syncFlyTicker();
  }

  void _clearMessages() {
    for (final entry in _flow) {
      entry.cancelTimers();
    }
    _flow.clear();
    for (final lane in _flyLanes) {
      lane.clear();
    }
    _flyQueue.clear();
    _syncFlyTicker();
  }

  Widget _buildFlow(BoxConstraints box) {
    final height = math.max(84.0, box.maxHeight * .24);
    return AnimatedPositioned(
      key: const ValueKey<String>('watch-message-flow'),
      left: 12,
      bottom: widget.chromeVisible ? math.max(124.0, height) : height,
      width: box.maxWidth * .4,
      duration: const Duration(milliseconds: 200),
      child: ClipRect(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < _flow.length; i++)
              Padding(
                padding: EdgeInsets.only(bottom: i == _flow.length - 1 ? 0 : 4),
                child: TweenAnimationBuilder<double>(
                  key: ValueKey<String>(
                    'watch-flow-enter-${_flow[i].message.id}',
                  ),
                  tween: Tween<double>(begin: 6, end: 0),
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutCubic,
                  builder: (context, offset, child) => Transform.translate(
                    offset: Offset(0, offset),
                    child: child,
                  ),
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey<String>(
                      'watch-flow-fade-${_flow[i].message.id}',
                    ),
                    tween: Tween<double>(
                      begin: 0,
                      end: _flow[i].exiting ? 0 : 1,
                    ),
                    duration: Duration(
                      milliseconds: _flow[i].exiting ? 300 : 250,
                    ),
                    curve: Curves.easeOutCubic,
                    builder: (context, opacity, child) =>
                        Opacity(opacity: opacity, child: child),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x8C000000),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: _WatchMessageText(
                        client: widget.client,
                        message: _flow[i].message,
                        overlay: true,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFlyMessage(_FlyMessage entry, int lane) => Positioned(
    top: 8 + lane * 26,
    left: entry.x,
    child: Container(
      width: entry.width,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0x66000000),
        border: Border.all(color: watchMemberColor(entry.message.memberId)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: _WatchMessageText(
        client: widget.client,
        message: entry.message,
        overlay: true,
        style: _flyMessageStyle,
        maxLines: 1,
        softWrap: false,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ClipRect(
      child: LayoutBuilder(
        builder: (context, box) {
          _videoWidth = box.maxWidth;
          if (widget.display == WatchChatDisplay.fly) {
            _launchQueuedFly();
            _syncFlyTicker();
          }
          return Stack(
            children: <Widget>[
              if (widget.display == WatchChatDisplay.flow) _buildFlow(box),
              if (widget.display == WatchChatDisplay.fly)
                for (var lane = 0; lane < _flyLanes.length; lane++)
                  for (final entry in _flyLanes[lane])
                    _buildFlyMessage(entry, lane),
            ],
          );
        },
      ),
    ),
  );

  @override
  void dispose() {
    _subscription?.cancel();
    _subscription = null;
    _clearMessages();
    _flyTicker.dispose();
    super.dispose();
  }
}

Future<void> _showQuickComposer(
  BuildContext context,
  WatchTogetherClient client,
  String roomId,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  barrierColor: Colors.black26,
  showDragHandle: false,
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: _MessageInput(client: client, roomId: roomId, quick: true),
    ),
  ),
);

class WatchComposeButton extends StatelessWidget {
  const WatchComposeButton({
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
      if (!_roomChatAvailable(client, roomId)) {
        return const SizedBox.shrink();
      }
      return PlayerToolPill(
        key: const ValueKey<String>('watch-compose'),
        label: '说点什么…',
        width: 200,
        foreground: Colors.white.withValues(alpha: 0.7),
        onPressed: () => _showQuickComposer(context, client, roomId),
      );
    },
  );
}

String _voicePhaseLabel(WatchVoicePhase phase) => switch (phase) {
  WatchVoicePhase.incoming => '语音来电',
  WatchVoicePhase.outgoing => '等待接听',
  WatchVoicePhase.connecting => '语音连接中',
  WatchVoicePhase.talking => '通话中',
  WatchVoicePhase.idle => '房间聊天',
};

class WatchChatToggle extends StatelessWidget {
  const WatchChatToggle({
    super.key,
    required this.client,
    required this.roomId,
    required this.messages,
    required this.onPressed,
    this.open = false,
    this.showIdle = true,
  });

  final WatchTogetherClient client;
  final String roomId;
  final WatchRoomMessages messages;
  final VoidCallback onPressed;
  final bool open, showIdle;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[client, client.voice, messages]),
    builder: (context, _) {
      if (!_roomChatAvailable(client, roomId)) {
        return const SizedBox.shrink();
      }
      final phase = client.voice.phase;
      if (phase == WatchVoicePhase.idle && !showIdle) {
        return const SizedBox.shrink();
      }
      final Widget button;
      if (phase == WatchVoicePhase.idle) {
        button = SizedBox(
          width: 48,
          height: 48,
          child: IconButton(
            onPressed: onPressed,
            icon: Icon(
              open ? Icons.chat_bubble : Icons.chat_bubble_outline,
              size: 22,
              color: Colors.white,
            ),
            tooltip: '房间聊天',
          ),
        );
      } else {
        button = PlayerToolPill(
          icon: Icons.call,
          label: _voicePhaseLabel(phase),
          onPressed: onPressed,
        );
      }
      return Badge(
        key: const ValueKey<String>('watch-chat-toggle'),
        isLabelVisible: messages.unread > 0,
        label: Text(messages.unread > 99 ? '99+' : '${messages.unread}'),
        child: button,
      );
    },
  );
}

class WatchChatDisplayMenu extends StatelessWidget {
  const WatchChatDisplayMenu({super.key, required this.client});

  final WatchTogetherClient client;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<WatchChatDisplay>(
        valueListenable: client.chatDisplay,
        builder: (context, display, _) => PopupMenuButton<WatchChatDisplay>(
          key: const ValueKey<String>('watch-chat-display'),
          tooltip: '房间消息显示方式',
          onSelected: (value) => client.chatDisplay.value = value,
          itemBuilder: (context) => <PopupMenuEntry<WatchChatDisplay>>[
            for (final value in WatchChatDisplay.values)
              CheckedPopupMenuItem<WatchChatDisplay>(
                value: value,
                checked: display == value,
                child: Text(watchChatDisplayLabel(value)),
              ),
          ],
          child: SizedBox(
            height: 48,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    watchChatDisplayLabel(display),
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xCCFFFFFF),
                    ),
                  ),
                  const Icon(
                    Icons.arrow_drop_down,
                    size: 18,
                    color: Color(0xCCFFFFFF),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class WatchChatPanel extends StatelessWidget {
  const WatchChatPanel({
    super.key,
    required this.client,
    required this.roomId,
    required this.onClose,
  });

  final WatchTogetherClient client;
  final String roomId;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Theme(
    data: buildAppTheme(Brightness.dark),
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListenableBuilder(
        listenable: client,
        builder: (context, _) => LayoutBuilder(
          builder: (context, box) {
            final compact = box.maxHeight < 200;
            final room = client.room;
            final count = room?.members
                .where((member) => member.connected)
                .length;
            final title = count == null || count == 0
                ? '房间聊天'
                : '房间聊天 · $count 人';
            return Column(
              children: <Widget>[
                if (!compact)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        WatchChatDisplayMenu(client: client),
                        IconButton(
                          key: const ValueKey<String>('watch-chat-close'),
                          onPressed: onClose,
                          icon: const Icon(Icons.close, color: Colors.white),
                          tooltip: '关闭',
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: _RoomChatBody(
                    client: client,
                    roomId: roomId,
                    compact: compact,
                    inlineInput: true,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class WatchChatPane extends StatelessWidget {
  const WatchChatPane({super.key, required this.client, required this.roomId});

  final WatchTogetherClient client;
  final String roomId;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: Column(
      children: <Widget>[
        Expanded(
          child: _RoomChatBody(client: client, roomId: roomId),
        ),
        InkWell(
          key: const ValueKey<String>('watch-pane-compose'),
          onTap: () => _showQuickComposer(context, client, roomId),
          borderRadius: BorderRadius.circular(20),
          child: Container(
            height: 40,
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: const Color(0x1AFFFFFF),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  '说点什么…',
                  style: TextStyle(fontSize: 14, color: Colors.white60),
                ),
                ExcludeSemantics(
                  child: Icon(Icons.send, size: 20, color: Colors.white60),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// Shared room transcript body for the landscape panel and portrait pane.
class _RoomChatBody extends StatefulWidget {
  const _RoomChatBody({
    required this.client,
    required this.roomId,
    this.compact,
    this.inlineInput = false,
  });

  final WatchTogetherClient client;
  final String roomId;
  final bool? compact;
  final bool inlineInput;

  @override
  State<_RoomChatBody> createState() => _RoomChatBodyState();
}

class _RoomChatBodyState extends State<_RoomChatBody> {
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
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[
      widget.client,
      widget.client.voice,
      widget.client.chat,
    ]),
    builder: (context, _) {
      final room = widget.client.room;
      return LayoutBuilder(
        builder: (context, box) {
          final compact = widget.compact ?? box.maxHeight < 200;
          return Column(
            children: <Widget>[
              if (!compact &&
                  room != null &&
                  room.roomId == widget.roomId &&
                  Platform.isAndroid &&
                  room.voiceEnabled)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: voiceControls(room),
                ),
              Expanded(
                child: room == null || room.roomId != widget.roomId
                    ? Center(child: Text('房间已结束'))
                    : ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: widget.client.chat.value.length,
                        itemBuilder: (_, i) {
                          final message = widget
                              .client
                              .chat
                              .value[widget.client.chat.value.length - 1 - i];
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: _WatchMessageText(
                              client: widget.client,
                              message: message,
                              overlay: false,
                            ),
                          );
                        },
                      ),
              ),
              if (error != null && !compact)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (widget.inlineInput)
                _MessageInput(client: widget.client, roomId: widget.roomId),
            ],
          );
        },
      );
    },
  );
}
