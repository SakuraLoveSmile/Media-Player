import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

enum WatchVoicePhase { idle, outgoing, incoming, connecting, talking }

class WatchVoice extends ChangeNotifier with WidgetsBindingObserver {
  WatchVoice(this._send);
  final Future<void> Function(String, Map<String, dynamic>) _send;
  _Call? _current;
  WatchVoicePhase phase = WatchVoicePhase.idle;
  String? notice;
  String? get peer => _current?.peer;
  bool get muted => _current?.muted ?? false;
  bool get peerSpeaking => _current?.speaking ?? false;
  bool get receiving => _current?.receiving ?? false;

  Future<void> invite(String member) => _send('invite', {'peer': member});
  Future<void> accept() async {
    final c = _current;
    if (c != null && phase == WatchVoicePhase.incoming) {
      await _send('accept', {'id': c.id});
    }
  }

  Future<void> hangup() async {
    final c = _current;
    if (c == null) return;
    reset('语音已结束');
    await _send('hangup', {'id': c.id});
  }

  void mute() {
    final c = _current;
    if (c == null || c.audio == null) return;
    c.muted = !c.muted;
    for (final track in c.audio!.getAudioTracks()) {
      track.enabled = !c.muted;
    }
    notifyListeners();
  }

  void receive(Map<String, dynamic> event) {
    if (!Platform.isAndroid) return;
    final kind = event['event'], id = event['id'] as String;
    if (kind == 'outgoing' || kind == 'incoming') {
      reset();
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (lifecycle == AppLifecycleState.paused ||
          lifecycle == AppLifecycleState.hidden ||
          lifecycle == AppLifecycleState.detached) {
        unawaited(_send('hangup', {'id': id}).catchError((_) {}));
        return;
      }
      _current = _Call(id, event['peer'] as String);
      phase = kind == 'outgoing'
          ? WatchVoicePhase.outgoing
          : WatchVoicePhase.incoming;
      notice = null;
      WidgetsBinding.instance.addObserver(this);
      notifyListeners();
      return;
    }
    final c = _current;
    if (c == null || c.id != id) return;
    if (kind == 'ended') {
      reset(switch (event['reason']) {
        'declined' => '对方已谢绝通话',
        'timeout' => '对方未接听',
        'disconnected' => '语音连接已断开',
        _ => '语音已结束',
      });
      return;
    }
    if (kind == 'accepted') {
      phase = WatchVoicePhase.connecting;
      c.deadline = Timer(
        const Duration(seconds: 40),
        () => _failed(c, '语音连接超时，请重试'),
      );
      notifyListeners();
    }
    // Serialize SDP and ICE, but let hangup revoke ownership immediately.
    c.pending = c.pending
        .then((_) async {
          if (_current != c) return;
          if (kind == 'accepted') {
            await _open(
              c,
              event['caller'] == true,
              Map<String, dynamic>.from(event['ice'] as Map),
            );
          } else if (kind == 'signal') {
            await _signal(c, event['kind'] as String, event['body'] as Map);
          }
        })
        .catchError((Object e) {
          _failed(c, e is _MicFailure ? '麦克风未就绪，请检查麦克风权限后重试' : '语音连接失败，请重试');
        });
  }

  Future<void> _open(_Call c, bool caller, Map<String, dynamic> ice) async {
    await Helper.setAndroidAudioConfiguration(
      AndroidAudioConfiguration(
        manageAudioFocus: false,
        androidAudioMode: AndroidAudioMode.inCommunication,
        androidAudioStreamType: AndroidAudioStreamType.voiceCall,
        androidAudioAttributesUsageType:
            AndroidAudioAttributesUsageType.voiceCommunication,
        androidAudioAttributesContentType:
            AndroidAudioAttributesContentType.speech,
      ),
    );
    if (_current != c) return;
    late final MediaStream stream;
    try {
      stream = await navigator.mediaDevices.getUserMedia({
        'video': false,
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
      });
    } catch (_) {
      throw _MicFailure();
    }
    if (_current != c) {
      await _stopAudio(stream);
      return;
    }
    c.audio = stream;
    final pc = await createPeerConnection({
      'sdpSemantics': 'unified-plan',
      'iceServers': [ice],
    });
    if (_current != c) {
      await pc.dispose();
      return;
    }
    c.pc = pc;
    pc.onIceCandidate = (candidate) {
      if (_current != c || candidate.candidate?.isNotEmpty != true) return;
      unawaited(
        _send('signal', {
          'id': c.id,
          'kind': 'candidate',
          'body': candidate.toMap(),
        }).catchError((_) {
          _failed(c, '语音网络连接中断');
        }),
      );
    };
    pc.onConnectionState = (state) {
      if (_current != c) return;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        c.deadline?.cancel();
        phase = WatchVoicePhase.talking;
        c.stats ??= Timer.periodic(
          const Duration(seconds: 1),
          (_) => unawaited(_sample(c)),
        );
        notifyListeners();
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        _failed(c, '语音网络连接中断');
      } else if (state ==
          RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        c.deadline?.cancel();
        c.deadline = Timer(
          const Duration(seconds: 8),
          () => _failed(c, '语音网络连接中断'),
        );
        phase = WatchVoicePhase.connecting;
        notifyListeners();
      }
    };
    for (final track in stream.getAudioTracks()) {
      if (_current != c) return;
      await pc.addTrack(track, stream);
    }
    if (_current != c) return;
    await Helper.setSpeakerphoneOnButPreferBluetooth();
    if (caller && _current == c) await _description(c, true);
  }

  Future<void> _sample(_Call c) async {
    if (c.sampling || _current != c || c.pc == null) return;
    c.sampling = true;
    try {
      final stats = await c.pc!.getStats();
      if (_current != c) return;
      final inbound = stats
          .where(
            (s) =>
                s.type == 'inbound-rtp' &&
                (s.values['kind'] == 'audio' ||
                    s.values['mediaType'] == 'audio'),
          )
          .firstOrNull;
      final count = (inbound?.values['packetsReceived'] as num?)?.toInt() ?? 0;
      final receiving = count > c.packets;
      final speaking =
          receiving && ((inbound?.values['audioLevel'] as num?) ?? 0) > 0.025;
      c.packets = count;
      if (c.receiving != receiving || c.speaking != speaking) {
        c.receiving = receiving;
        c.speaking = speaking;
        notifyListeners();
      }
    } catch (_) {
      // Statistics are optional on some devices.
    } finally {
      c.sampling = false;
    }
  }

  Future<void> _description(_Call c, bool offer) async {
    final pc = c.pc!;
    // flutter_webrtc requests a video receiver by default, even for an
    // audio-only MediaStream. Both descriptions must match the room protocol.
    const constraints = {
      'mandatory': {'OfferToReceiveAudio': true, 'OfferToReceiveVideo': false},
      'optional': [],
    };
    final sdp = offer
        ? await pc.createOffer(constraints)
        : await pc.createAnswer(constraints);
    if (_current != c) return;
    await pc.setLocalDescription(sdp);
    if (_current == c) {
      await _send('signal', {
        'id': c.id,
        'kind': offer ? 'offer' : 'answer',
        'body': {'sdp': sdp.sdp},
      });
    }
  }

  Future<void> _signal(_Call c, String kind, Map body) async {
    final pc = c.pc;
    if (pc == null) return;
    if (kind == 'candidate') {
      final ice = RTCIceCandidate(
        body['candidate'] as String,
        body['sdpMid'] as String,
        body['sdpMLineIndex'] as int,
      );
      if (c.remote) {
        await pc.addCandidate(ice);
      } else if (c.ice.length < 64) {
        c.ice.add(ice);
      }
      return;
    }
    await pc.setRemoteDescription(
      RTCSessionDescription(body['sdp'] as String, kind),
    );
    if (_current != c) return;
    c.remote = true;
    for (final ice in c.ice) {
      if (_current != c) return;
      await pc.addCandidate(ice);
    }
    c.ice.clear();
    if (kind == 'offer' && _current == c) await _description(c, false);
  }

  void _failed(_Call c, String message) {
    if (_current != c) return;
    reset(message);
    unawaited(_send('hangup', {'id': c.id}).catchError((_) {}));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      unawaited(hangup().catchError((_) {}));
    }
  }

  static Future<void> _stopAudio(MediaStream audio) async {
    for (final track in audio.getTracks()) {
      track.enabled = false;
      try {
        await track.stop();
      } catch (_) {}
    }
    await audio.dispose();
  }

  void reset([String? message]) {
    final c = _current;
    if (c == null) return;
    _current = null;
    c.stats?.cancel();
    c.deadline?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    phase = WatchVoicePhase.idle;
    notice = message;
    if (c.audio != null) unawaited(_stopAudio(c.audio!).catchError((_) {}));
    if (c.pc != null) unawaited(c.pc!.dispose().catchError((_) {}));
    if (c.audio != null) {
      unawaited(Helper.clearAndroidCommunicationDevice().catchError((_) {}));
    }
    notifyListeners();
  }

  @override
  void dispose() {
    reset();
    super.dispose();
  }
}

class _MicFailure implements Exception {}

class _Call {
  _Call(this.id, this.peer);
  final String id, peer;
  Future<void> pending = Future.value();
  RTCPeerConnection? pc;
  MediaStream? audio;
  Timer? deadline, stats;
  bool muted = false,
      remote = false,
      receiving = false,
      speaking = false,
      sampling = false;
  int packets = 0;
  final ice = <RTCIceCandidate>[];
}
