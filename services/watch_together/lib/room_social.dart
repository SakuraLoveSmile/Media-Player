part of 'watch_server.dart';

/// Short-lived TURN REST credentials are delivered only to accepted callers.
class WatchTurnConfig {
  WatchTurnConfig(this.urls, this._secret);
  final List<String> urls;
  final String _secret;

  static WatchTurnConfig? fromEnvironment(Map<String, String> env) {
    final urls = env['WATCH_TURN_URLS'];
    final file = env['WATCH_TURN_SECRET_FILE'];
    if (urls == null && file == null) return null;
    if (urls == null || file == null) {
      throw ArgumentError('Incomplete TURN configuration');
    }
    final endpoints = urls.split(',').map((u) => u.trim()).toList();
    final secret = File(file).readAsStringSync().trim();
    if (secret.length < 32 ||
        endpoints.any(
          (u) => !RegExp(
            r'^turns?:[a-zA-Z0-9.-]+:\d+(\?transport=(udp|tcp))?$',
          ).hasMatch(u),
        )) {
      throw ArgumentError('Invalid TURN configuration');
    }
    return WatchTurnConfig(endpoints, secret);
  }

  Map<String, dynamic> ice(String memberId, int now) {
    final user = '${now ~/ 1000 + 3600}:$memberId';
    return {
      'urls': urls,
      'username': user,
      'credential': base64.encode(
        Hmac(sha1, utf8.encode(_secret)).convert(utf8.encode(user)).bytes,
      ),
    };
  }
}

class _VoiceCall {
  _VoiceCall(this.id, this.caller, this.callee, this.created);
  final String id, caller, callee;
  final int created;
  bool accepted = false;
  String? peer(String id) => id == caller
      ? callee
      : id == callee
      ? caller
      : null;
}

extension _RoomSocial on WatchServer {
  void _finishCall(_Room room, String reason, {String? participant}) {
    final call = room.call;
    if (call == null || (participant != null && call.peer(participant) == null)) {
      return;
    }
    room.call = null;
    for (final id in [call.caller, call.callee]) {
      final socket = room.members[id]?.socket;
      if (socket != null) {
        _send(socket, {
          'type': 'voice',
          'event': 'ended',
          'id': call.id,
          'reason': reason,
        });
      }
    }
  }

  void _social(_Room room, _Member member, Map data) {
    final id = _string(data, 'requestId');
    final action = data['action'];
    final socket = member.socket!;
    if (!member.social) throw const WatchFailure('INVALID_REQUEST', '客户端需要更新');
    if (action == 'chat') {
      final raw = data['text'];
      final message = raw is String ? raw.trim() : '';
      if (message.isEmpty || message.runes.length > 160 ||
          RegExp(r'[\x00-\x1f\x7f]').hasMatch(message)) {
        throw const WatchFailure('INVALID_CHAT', '弹幕限单行 160 字');
      }
      if (!room.chat.any(
        (entry) => entry['requestId'] == id && entry['memberId'] == member.id,
      )) {
        if (!_allow(member.socialRates, 'chat', 5, 5000)) {
          throw const WatchFailure('RATE_LIMITED', '发送太快');
        }
        final entry = {
          'id': ++room.chatSequence,
          'requestId': id,
          'memberId': member.id,
          'name': member.identity.name,
          'text': message,
        };
        room.chat.add(entry);
        if (room.chat.length > 40) room.chat.removeAt(0);
        for (final peer in room.members.values) {
          if (peer.socket != null && peer.social) {
            _send(peer.socket!, {'type': 'chat', 'message': entry});
          }
        }
      }
    } else if (action == 'invite') {
      final peer = room.members[_string(data, 'peer')];
      if (turn == null ||
          !member.voice ||
          peer == null ||
          peer.socket == null ||
          !peer.voice ||
          peer == member) {
        throw const WatchFailure('VOICE_UNAVAILABLE', '对方暂时无法接听');
      }
      if (room.call != null) throw const WatchFailure('VOICE_BUSY', '房间已有通话');
      if (!_allow(member.socialRates, 'invite', 4, 30000)) {
        throw const WatchFailure('RATE_LIMITED', '邀请太频繁');
      }
      final call = _VoiceCall(_randomKey(16), member.id, peer.id, _now());
      room.call = call;
      _send(socket, {
        'type': 'voice',
        'event': 'outgoing',
        'id': call.id,
        'peer': peer.id,
      });
      _send(peer.socket!, {
        'type': 'voice',
        'event': 'incoming',
        'id': call.id,
        'peer': member.id,
      });
    } else {
      final call = room.call;
      if (call == null ||
          call.id != data['id'] ||
          call.peer(member.id) == null) {
        throw const WatchFailure('VOICE_ENDED', '通话已结束');
      }
      switch (action) {
        case 'accept':
          if (member.id != call.callee || call.accepted) {
            throw const WatchFailure('INVALID_REQUEST', '通话状态已变化');
          }
          call.accepted = true;
          for (final target in [call.caller, call.callee]) {
            _send(room.members[target]!.socket!, {
              'type': 'voice',
              'event': 'accepted',
              'id': call.id,
              'peer': call.peer(target),
              'caller': target == call.caller,
              'ice': turn!.ice(target, _now()),
            });
          }
        case 'hangup':
          _finishCall(
            room,
            call.accepted
                ? 'hangup'
                : member.id == call.callee
                ? 'declined'
                : 'cancelled',
          );
        case 'signal':
          if (!call.accepted) {
            throw const WatchFailure('INVALID_REQUEST', '等待对方接听');
          }
          final kind = data['kind'];
          final body = data['body'];
          if (body is! Map) {
            throw const WatchFailure('INVALID_REQUEST', '信令格式无效');
          }
          Map<String, dynamic> clean;
          if (kind == 'offer' || kind == 'answer') {
            final sdp = body['sdp'];
            if ((kind == 'offer') != (member.id == call.caller) ||
                sdp is! String ||
                sdp.length > 20000 ||
                !RegExp(r'^m=audio ', multiLine: true).hasMatch(sdp) ||
                RegExp(r'^m=(?!audio )', multiLine: true).hasMatch(sdp)) {
              throw const WatchFailure('INVALID_REQUEST', '仅支持语音通话');
            }
            clean = {'sdp': sdp};
          } else if (kind == 'candidate') {
            final c = body['candidate'],
                mid = body['sdpMid'],
                line = body['sdpMLineIndex'];
            if (c is! String ||
                c.length > 2048 ||
                mid is! String ||
                mid.length > 64 ||
                line is! int ||
                line < 0 ||
                line > 16) {
              throw const WatchFailure('INVALID_REQUEST', '候选地址无效');
            }
            clean = {'candidate': c, 'sdpMid': mid, 'sdpMLineIndex': line};
          } else {
            throw const WatchFailure('INVALID_REQUEST', '未知信令');
          }
          _send(room.members[call.peer(member.id)]!.socket!, {
            'type': 'voice',
            'event': 'signal',
            'id': call.id,
            'kind': kind,
            'body': clean,
          });
        default:
          throw const WatchFailure('INVALID_REQUEST', '未知房间操作');
      }
    }
    _send(socket, {'type': 'ack', 'requestId': id});
  }
}
