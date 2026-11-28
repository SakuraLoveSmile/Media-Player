import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/watch_together/watch_together_client.dart';
import 'player_controller.dart';

enum WatchSyncPhase { loading, waitingForPeers, aligning, reconnecting }

enum _DriftCorrection { idle, verifyingSeek, verifyingRetry, exhausted }

/// One room-bound playback instance. Local actions request a new room revision;
/// authoritative snapshots use a separate local path and can never echo back.
class WatchPlaybackCoordinator extends ChangeNotifier {
  WatchPlaybackCoordinator({
    required this.client,
    required this.controller,
    required this.roomId,
    required this.itemId,
    String? mediaSourceId,
    this.onBufferedStall,
    this.onAlignmentFailure,
    this.stallTimeout = const Duration(seconds: 15),
  }) : mediaSourceId = mediaSourceId ?? client.room?.media.mediaSourceId,
       _openedAt = client.serverNowMs,
       _lastBuffering = controller.state.buffering {
    final room = client.room;
    _handledSync = room?.playback.syncSequence ?? 0;
    final start =
        room?.playback.targetAt(client.serverNowMs, room.media.runTimeMs) ?? 0;
    _heldPosition = start; // openPaused already requested this fixed target.
    _observeStartOfFile = start == 0;
    controller.enableWatchTogether(
      startAt: Duration(milliseconds: start),
      command: _request,
      onRateRejected: () => _setNotice('一起看时播放速度固定为 1 倍'),
      canPlay: () =>
          !_closed &&
          _foreground &&
          client.connected &&
          client.room?.roomId == roomId &&
          client.room?.media.itemId == itemId &&
          client.room?.media.mediaSourceId == this.mediaSourceId &&
          (_applyingRevision == null ||
              client.room?.playback.revision == _applyingRevision) &&
          client.room?.playback.state == 'playing' &&
          client.serverNowMs >= (client.room?.playback.serverTime ?? 0),
      onSleep: () {
        setForeground(false);
        _setNotice('睡眠定时已到，本机已暂停；重新进入播放可继续一起看');
      },
    );
    client.addListener(_changed);
    controller.addListener(_playerChanged);
  }
  final WatchTogetherClient client;
  final PlayerController controller;
  final String roomId, itemId;
  final String? mediaSourceId;
  final int _openedAt;
  final VoidCallback? onBufferedStall;
  final VoidCallback? onAlignmentFailure;
  final Duration stallTimeout;
  Duration? _stallPosition;
  int _stallSince = 0;
  late bool _observeStartOfFile;
  int? _firstMediaPosition;
  Timer? _timer;
  bool _foreground = true,
      _started = false,
      _closed = false,
      _disposed = false,
      _syncing = false,
      _again = false;
  String? _notice;
  String? get notice => _notice;
  bool get active => !_closed && client.room?.roomId == roomId;
  bool _lastBuffering;
  int? _applyingRevision, _heldPosition;
  bool _playRequestedWhileBuffering = false;
  // A native seek may acknowledge the target, then render a different timestamp.
  // Keep its budget until the engine has actually advanced on the room timeline.
  var _correction = _DriftCorrection.idle;
  int _lastCorrectionAt = 0;
  int _lastSeekTarget = 0;
  int? _localResumePosition;
  int? _preparedSeekTarget;
  int _handledSync = 0;
  bool _hasStartupFrame = false;
  bool _sawDecodedFrame = false;
  WatchSyncPhase? _phase = WatchSyncPhase.loading;
  WatchSyncPhase? get phase => _phase;
  ({int revision, int position})? _lastDisplaySample;
  bool _verifyStartup = true;
  static const _landingGraceMs = 3000;
  static const _retryLeadMs = 1000;
  int _advancesNeeded = 0;
  Duration? _observedPosition;
  String? _lastStatus;
  int _lastRevision = -1, _lastStatusAt = 0;
  final Stopwatch _clock = Stopwatch()..start();
  Future<void> start() async {
    if (_closed || _started) return;
    _started = true;
    // A slow paused-open can complete without a buffering edge. Let that
    // stream render before chasing time elapsed during its initial open.
    if (client.serverNowMs - _openedAt > 2000) _waitForProgress();
    _timer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => unawaited(_sync()),
    );
    await _sync();
  }

  Future<void> _request(String action, Duration position) async {
    if (_closed || !_foreground) {
      _setNotice('当前未参与放映，请回到房间重新进入播放');
      return;
    }
    try {
      await client.command(action, positionMs: position.inMilliseconds);
    } on WatchTogetherException catch (e) {
      _setNotice(e.message);
    }
  }

  void _changed() {
    if (_started) {
      unawaited(_sync());
    } else {
      _refreshPhase();
    }
  }

  void _playerChanged() {
    // Track the actual buffering edge, independently of the last status sent.
    // Applying room state also notifies the controller; treating those repeated
    // notifications as new buffering would keep the sync microtask loop alive.
    if (_observeStartOfFile && _firstMediaPosition == null) {
      final position = controller.engineSnapshot.position.inMilliseconds;
      if (position > 0) _firstMediaPosition = position;
    }
    final buffering = controller.state.buffering;
    if (buffering == _lastBuffering) return;
    _lastBuffering = buffering;
    _playRequestedWhileBuffering = false;
    if (buffering) _waitForProgress();
    final room = client.room;
    if (_started &&
        !_closed &&
        _foreground &&
        client.connected &&
        room?.roomId == roomId &&
        room?.media.itemId == itemId &&
        room?.media.mediaSourceId == mediaSourceId) {
      unawaited(_sync());
    }
  }

  void _waitForProgress() {
    _advancesNeeded = 2;
    _observedPosition = null;
  }

  void _observeProgress() {
    if (_advancesNeeded == 0) return;
    final sample = controller.engineSnapshot;
    if (sample.buffering || !sample.playing) return;
    final previous = _observedPosition;
    _observedPosition = sample.position;
    if (previous == null) return;
    if (sample.position > previous) _advancesNeeded--;
    if (sample.position < previous) _advancesNeeded = 2;
  }

  void setForeground(bool active) {
    if (_closed || _foreground == active) return;
    _foreground = active;
    _lastStatus = null;
    _stallPosition = null;
    if (!active) {
      client.reportStatus(
        'away',
        positionMs: controller.state.position.inMilliseconds,
      );
      unawaited(
        controller.applyWatchState(
          playing: false,
          position: controller.state.position,
          seek: false,
        ),
      );
    }
    unawaited(_sync());
  }

  Future<void> _sync() async {
    if (_closed || !_started) return;
    if (_syncing) {
      _again = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _again = false;
        await _apply();
        _refreshPhase();
      } while (_again && !_closed);
    } catch (_) {
      _setNotice('一起看同步暂时失败，请检查播放与网络');
    } finally {
      _syncing = false;
    }
  }

  Future<void> _apply() async {
    final room = client.room;
    var state = controller.state;
    if (!_foreground ||
        !client.connected ||
        room == null ||
        room.roomId != roomId ||
        room.media.itemId != itemId ||
        room.media.mediaSourceId != mediaSourceId) {
      _stallPosition = null;
      _heldPosition = null;
      _playRequestedWhileBuffering = false;
      _correction = _DriftCorrection.idle;
      _localResumePosition = null;
      if (state.ready) {
        await controller.applyWatchState(
          playing: false,
          position: state.position,
          seek: false,
        );
      }
      if (!_foreground) return;
      if (room == null || room.roomId != roomId) {
        _setNotice(client.error ?? '房间已结束，播放已暂停');
      } else if (!client.connected && !client.reconnecting) {
        _setNotice('一起看连接中断，已暂停，重连后自动对齐');
      }
      return;
    }
    if (!state.ready) {
      _stallPosition = null;
      _heldPosition = null;
      _playRequestedWhileBuffering = false;
      _reportStatus(
        state.error != null ? 'error' : 'loading',
        room.playback.revision,
        state.position.inMilliseconds,
      );
      return;
    }
    final playback = room.playback;
    if (_applyingRevision != playback.revision) {
      _localResumePosition = null;
      _preparedSeekTarget = null;
    }
    _applyingRevision = playback.revision;
    final target = playback.targetAt(client.serverNowMs, room.media.runTimeMs);
    final delta = target - state.position.inMilliseconds;
    final hold =
        playback.state != 'playing' || client.serverNowMs < playback.serverTime;
    if (hold) {
      _playRequestedWhileBuffering = false;
      final seek = _heldPosition != target && delta.abs() > 100;
      _stallPosition = null;
      if (_heldPosition != target) _heldPosition = null;
      if (seek || playback.state == 'paused') {
        _correction = _DriftCorrection.idle;
      }
      if (seek) _observeStartOfFile = false;
      await controller.applyWatchState(
        playing: false,
        position: Duration(milliseconds: target),
        seek: seek,
      );
      if (_closed ||
          !_foreground ||
          !client.connected ||
          client.room?.roomId != roomId ||
          client.room?.media.itemId != itemId ||
          client.room?.media.mediaSourceId != mediaSourceId ||
          client.room?.playback.revision != playback.revision) {
        return;
      }
      if (seek) _heldPosition = target;
      state = controller.state;
      if (!state.ready) return;
    }
    final probe = controller.watchFrameProbe;
    final requestedSync =
        playback.syncSequence > _handledSync &&
        (playback.state == 'paused' || !hold);
    final preparing = playback.state == 'waiting' && probe != null;
    final verifyPlaying =
        probe != null &&
        _verifyStartup &&
        !hold &&
        _correction == _DriftCorrection.idle &&
        client.serverNowMs - playback.serverTime < 20000;
    Duration? frame;
    // A late join may first render after the room's startup window. Its next
    // refill must participate in the normal room buffering policy.
    final needsFirstFrame = probe != null && !_hasStartupFrame && !hold;
    if (probe != null && (preparing || verifyPlaying || needsFirstFrame || requestedSync) &&
        !state.buffering &&
        state.error == null) {
      frame = await probe.readWatchFramePosition();
      if (_closed ||
          !_foreground ||
          !client.connected ||
          client.room?.roomId != roomId ||
          client.room?.media.itemId != itemId ||
          client.room?.media.mediaSourceId != mediaSourceId ||
          client.room?.playback.revision != playback.revision) {
        return;
      }
      if (frame != null) _sawDecodedFrame = true;
      state = controller.state;
    }
    if (requestedSync &&
        state.ready &&
        !state.buffering &&
        state.error == null &&
        !state.completed &&
        (probe == null || frame != null)) {
      _handledSync = playback.syncSequence;
      final actual = frame ?? controller.engineSnapshot.position;
      final liveTarget = playback.targetAt(
        client.serverNowMs,
        room.media.runTimeMs,
      );
      final beforeFirstFrame = _observeStartOfFile &&
          actual.inMilliseconds > liveTarget &&
          liveTarget < (_firstMediaPosition ?? 0);
      if (!beforeFirstFrame && (actual.inMilliseconds - liveTarget).abs() > 1000) {
        if (hold) {
          _heldPosition = liveTarget;
          await controller.applyWatchState(
            playing: false,
            position: Duration(milliseconds: liveTarget),
          );
        } else {
          final landing = playback.targetAt(
            client.serverNowMs + _retryLeadMs,
            room.media.runTimeMs,
          );
          _correction = _DriftCorrection.verifyingRetry;
          _lastCorrectionAt = client.serverNowMs;
          _lastSeekTarget = landing;
          await _holdLocalUntil(landing, seek: true);
        }
        return;
      }
    }
    final atStartFrame =
        frame != null &&
        ((frame.inMilliseconds - target).abs() <= 500 ||
            (_observeStartOfFile && target == 0));
    // A paused-open snapshot can briefly return to zero while the decoder
    // attaches. Reporting that as a playing member's buffer position would
    // rewind the authoritative room to zero when the server waits for it.
    if (atStartFrame ||
        (frame != null &&
            !hold &&
            state.playing &&
            (frame.inMilliseconds - target).abs() <= 2000)) {
      _hasStartupFrame = true;
    }
    if (preparing &&
        frame != null &&
        !atStartFrame &&
        !state.buffering &&
        _preparedSeekTarget != target) {
      _preparedSeekTarget = target;
      _reportStatus(
        'loading',
        playback.revision,
        state.position.inMilliseconds,
      );
      await controller.applyWatchState(
        playing: false,
        position: Duration(milliseconds: target),
      );
      _waitForProgress();
      return;
    }
    final status = state.error != null
        ? 'error'
        : _localResumePosition != null && target < _localResumePosition!
        ? 'paused'
        : state.buffering &&
              probe != null &&
              (!_hasStartupFrame ||
                  (playback.positionMs > 2000 &&
                      state.position == Duration.zero))
        ? 'loading'
        : state.buffering
        ? 'buffering'
        : preparing && !atStartFrame
        ? 'loading'
        : playback.state == 'waiting'
        ? 'ready'
        : state.completed
        ? 'ended'
        : state.playing
        ? 'playing'
        : 'paused';
    _reportStatus(
      status,
      playback.revision,
      controller.state.position.inMilliseconds,
    );
    if (hold) return;
    if (_heldPosition == playback.positionMs) _waitForProgress();
    _heldPosition = null;
    if (state.error != null || state.completed) {
      _stallPosition = null;
      await controller.applyWatchState(
        playing: false,
        position: state.position,
        seek: false,
      );
      return;
    }
    final resumeAt = _localResumePosition;
    if (resumeAt != null) {
      if (target < resumeAt) return;
      _localResumePosition = null;
      _stallPosition = null;
      _waitForProgress();
    }
    if (_needsStallCheck() && await _checkBufferedStall(playback.revision)) {
      return;
    }
    if (state.buffering) {
      // mpv may need play intent to fill a paused-open stream. Keep the
      // request alive without restarting the decoder on every room tick.
      if (!_playRequestedWhileBuffering) {
        _waitForProgress();
        await controller.applyWatchState(
          playing: true,
          position: state.position,
          seek: false,
        );
        _playRequestedWhileBuffering =
            controller.state.buffering &&
            client.room?.playback.revision == playback.revision;
      }
      return;
    }
    _observeProgress();
    final nativeMs = controller.engineSnapshot.position.inMilliseconds;
    final nativeDelta = target - nativeMs;
    final settled =
        _advancesNeeded == 0 &&
        controller.engineSnapshot.playing &&
        client.serverNowMs - _lastCorrectionAt >= _landingGraceMs;
    if (_correction != _DriftCorrection.idle && settled) {
      if (nativeDelta.abs() <= 250) {
        _correction = _DriftCorrection.idle;
      } else if (nativeDelta < -2000 ||
          nativeMs < _lastSeekTarget - 2000 ||
          nativeDelta > 8000) {
        // A short refill can leave the decoder a few seconds behind even when
        // the seek landed correctly. Keep rate correction for that case.
        if (_correction == _DriftCorrection.verifyingSeek) {
          final fixedTarget = playback.targetAt(
            client.serverNowMs + _retryLeadMs,
            room.media.runTimeMs,
          );
          _correction = _DriftCorrection.verifyingRetry;
          _lastCorrectionAt = client.serverNowMs;
          _lastSeekTarget = fixedTarget;
          await _holdLocalUntil(fixedTarget, seek: true);
          return;
        }
        if (_correction == _DriftCorrection.verifyingRetry) {
          _correction = _DriftCorrection.exhausted;
          final withinMedia =
              room.media.runTimeMs <= 0 || nativeMs <= room.media.runTimeMs;
          if (nativeDelta < 0 && nativeDelta >= -60000 && withinMedia) {
            // Another inaccurate seek would risk moving even farther ahead.
            // Keep the already decoded frame until the room reaches it.
            await _holdLocalUntil(nativeMs, seek: false);
          } else {
            onAlignmentFailure?.call();
          }
          return;
        }
      }
    }
    // A movie can start with timestamps well above zero. Seeking backwards
    // into the gap at startup can feed the codec indefinitely without output.
    final beforeFirstSample =
        _observeStartOfFile && delta < 0 && target < (_firstMediaPosition ?? 0);
    // The first decoded frames can jump away after a paused open that
    // acknowledged the correct timestamp. Repair on this device before
    // issuing a moving seek that would restart the same decoder twice.
    if (verifyPlaying && frame != null && state.playing && !beforeFirstSample) {
      final distance = frame.inMilliseconds - target;
      if (distance > 1000 || (distance < -1000 && _advancesNeeded == 0)) {
        _verifyStartup = false;
        final fixedTarget = playback.targetAt(
          client.serverNowMs + _retryLeadMs,
          room.media.runTimeMs,
        );
        _correction = _DriftCorrection.verifyingRetry;
        _lastCorrectionAt = client.serverNowMs;
        _lastSeekTarget = fixedTarget;
        await _holdLocalUntil(fixedTarget, seek: true);
        return;
      }
    }
    final hardSeek =
        delta.abs() > 2000 &&
        _advancesNeeded == 0 &&
        _correction == _DriftCorrection.idle &&
        !beforeFirstSample;
    final rateDelta = _correction != _DriftCorrection.idle
        ? nativeDelta
        : delta;
    final rate = hardSeek || rateDelta.abs() <= 250
        ? 1.0
        : rateDelta > 0
        ? 1.05
        : 0.95;
    if (hardSeek) {
      _correction = _DriftCorrection.verifyingSeek;
      _lastCorrectionAt = client.serverNowMs;
      _lastSeekTarget = target;
      _observeStartOfFile = false;
      _waitForProgress();
    }
    await controller.applyWatchState(
      playing: true,
      position: Duration(milliseconds: target),
      rate: rate,
      seek: hardSeek,
    );
  }

  Future<void> _holdLocalUntil(int positionMs, {required bool seek}) {
    _localResumePosition = positionMs;
    _stallPosition = null;
    _waitForProgress();
    return controller.applyWatchState(
      playing: false,
      position: Duration(milliseconds: positionMs),
      seek: seek,
    );
  }

  bool _needsStallCheck() {
    if (onBufferedStall == null) return false;
    final now = _clock.elapsedMilliseconds;
    final position = controller.engineSnapshot.position;
    if (_stallPosition != position) {
      _stallPosition = position;
      _stallSince = now;
      return false;
    }
    if (now - _stallSince < stallTimeout.inMilliseconds) return false;
    _stallSince = now;
    return true;
  }

  Future<bool> _checkBufferedStall(int revision) async {
    final position = controller.engineSnapshot.position;
    final stats = await controller.readStats();
    final room = client.room;
    if (_closed ||
        !_foreground ||
        !client.connected ||
        room?.roomId != roomId ||
        room?.media.itemId != itemId ||
        room?.media.mediaSourceId != mediaSourceId ||
        room?.playback.revision != revision ||
        room?.playback.state != 'playing') {
      return true;
    }
    // Empty input is a normal refill. Reopen only a stalled local decoder
    // with media already buffered, independently of mpv's buffering flag.
    if (controller.engineSnapshot.position != position ||
        controller.state.error != null ||
        controller.state.completed ||
        (stats.cacheSeconds ?? 0) < 3) {
      return false;
    }
    onBufferedStall!();
    return true;
  }

  // Presentation only. Reuse the coordinator's verified ready report and the
  // engine's actual progress without sending another status or querying mpv.
  void _refreshPhase() {
    if (_closed || _disposed) return;
    final prior = _lastDisplaySample;
    _lastDisplaySample = null;
    final next = _displayPhase(prior);
    if (_phase == next) return;
    _phase = next;
    notifyListeners();
  }

  WatchSyncPhase? _displayPhase(({int revision, int position})? prior) {
    final room = client.room;
    final state = controller.state;
    if (!_foreground ||
        room == null ||
        room.roomId != roomId ||
        room.media.itemId != itemId ||
        room.media.mediaSourceId != mediaSourceId ||
        state.error != null ||
        state.completed) {
      return null;
    }
    if (!client.connected) {
      return client.reconnecting ? WatchSyncPhase.reconnecting : null;
    }
    if (!state.ready || state.buffering) return WatchSyncPhase.loading;
    final playback = room.playback;
    if (playback.state == 'paused') return null;
    if (playback.state == 'waiting') {
      if (_lastRevision != playback.revision || _lastStatus != 'ready') {
        return WatchSyncPhase.loading;
      }
      final self = client.memberId;
      final othersPending =
          self != null && playback.waitingMemberIds.any((id) => id != self);
      return othersPending
          ? WatchSyncPhase.waitingForPeers
          : WatchSyncPhase.aligning;
    }
    if (controller.watchFrameProbe != null && !_sawDecodedFrame) {
      return WatchSyncPhase.loading;
    }
    final sample = controller.engineSnapshot;
    if (sample.playing &&
        !sample.buffering &&
        client.serverNowMs >= playback.serverTime) {
      final position = sample.position.inMilliseconds;
      _lastDisplaySample = (revision: playback.revision, position: position);
      if (prior != null && prior.revision == playback.revision) {
        final target = playback.targetAt(
          client.serverNowMs,
          room.media.runTimeMs,
        );
        final drift = (target - position).abs();
        // Hide after observed forward progress. A settled player doing a
        // small speed correction doesn't need a new notification.
        if (_phase == null && position >= prior.position && drift <= 2000 ||
            position > prior.position && drift <= 1000) {
          return null;
        }
      }
    }
    return WatchSyncPhase.aligning;
  }

  void _reportStatus(String status, int revision, int position) {
    if (status == _lastStatus &&
        revision == _lastRevision &&
        _clock.elapsedMilliseconds - _lastStatusAt < 2000) {
      return;
    }
    _lastStatus = status;
    _lastRevision = revision;
    _lastStatusAt = _clock.elapsedMilliseconds;
    client.reportStatus(status, positionMs: position);
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    client.removeListener(_changed);
    controller.removeListener(_playerChanged);
    final room = client.room;
    if (room?.roomId == roomId &&
        room?.media.itemId == itemId &&
        room?.media.mediaSourceId == mediaSourceId) {
      client.reportStatus(
        'away',
        positionMs: controller.state.position.inMilliseconds,
      );
    }
    await controller.applyWatchState(
      playing: false,
      position: controller.state.position,
      seek: false,
    );
  }

  void _setNotice(String value) {
    if (_notice == value) return;
    _notice = value;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(close());
    super.dispose();
  }
}
