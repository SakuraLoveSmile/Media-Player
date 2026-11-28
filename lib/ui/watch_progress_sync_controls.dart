import 'dart:async';

import 'package:flutter/material.dart';

import '../data/watch_together/watch_together_client.dart';

class WatchProgressSyncControls extends StatefulWidget {
  const WatchProgressSyncControls({
    super.key,
    required this.client,
    required this.roomId,
  });

  final WatchTogetherClient client;
  final String roomId;

  @override
  State<WatchProgressSyncControls> createState() =>
      _WatchProgressSyncControlsState();
}

class _WatchProgressSyncControlsState extends State<WatchProgressSyncControls> {
  bool _busy = false;
  String? _feedback;
  bool _switchFeedback = false;
  Timer? _clearFeedback;

  @override
  void dispose() {
    _clearFeedback?.cancel();
    super.dispose();
  }

  Future<void> _send({bool? automatic}) async {
    final client = widget.client;
    if (_busy || !client.connected || client.room?.roomId != widget.roomId) {
      return;
    }
    final roomId = widget.roomId;
    _clearFeedback?.cancel();
    setState(() {
      _busy = true;
      _feedback = null;
    });
    String? message;
    try {
      if (automatic == null) {
        await client.command('syncNow');
        message = '已请求全房校准播放进度';
      } else {
        await client.setAutoSync(automatic);
      }
    } on WatchTogetherException catch (error) {
      message = error.message;
    } catch (_) {
      message = '同步请求失败，请重试';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (widget.client == client &&
          widget.roomId == roomId &&
          client.room?.roomId == roomId) {
        _feedback = message;
        _switchFeedback = automatic != null;
      }
    });
    if (_feedback != null) {
      _clearFeedback = Timer(const Duration(seconds: 5), () {
        setState(() => _feedback = null);
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.client,
    builder: (context, _) {
      final client = widget.client;
      final room = client.room;
      if (room == null || room.roomId != widget.roomId) {
        return const SizedBox.shrink();
      }
      final automatic = room.playback.autoSync;
      if (automatic == null) {
        return const ListTile(
          leading: Icon(Icons.sync),
          title: Text('播放进度同步'),
          subtitle: Text('更新一起看服务后可用'),
        );
      }
      final enabled = client.connected && !_busy;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.sync),
            title: const Text('立即同步进度'),
            subtitle: Text(
              !_switchFeedback && _feedback != null
                  ? _feedback!
                  : '让正在观看的成员对齐房间进度',
            ),
            onTap: enabled && room.playback.state != 'waiting'
                ? () => _send()
                : null,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.timer_outlined),
            title: const Text('定时同步进度'),
            subtitle: Text(
              _switchFeedback && _feedback != null
                  ? _feedback!
                  : client.isOwner
                  ? '播放时每 30 秒校准一次'
                  : '每 30 秒校准，由房主设置',
            ),
            value: automatic,
            onChanged: enabled && client.isOwner
                ? (v) => _send(automatic: v)
                : null,
          ),
        ],
      );
    },
  );
}
