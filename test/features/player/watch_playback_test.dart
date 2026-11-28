import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_player/data/models/media_item.dart';
import 'package:media_player/data/models/playback_plan.dart';
import 'package:media_player/data/playback/playback_engine.dart';
import 'package:media_player/data/storage/key_value_store.dart';
import 'package:media_player/data/watch_together/watch_together_client.dart';
import 'package:media_player/features/player/player_controller.dart';
import 'package:media_player/features/player/watch_playback_coordinator.dart';

import '../../data/offline/offline_test_session.dart';
import '../../support/fake_library_service.dart';
import '../../support/fake_playback_engine.dart';
import '../../support/fake_playback_reporter.dart';
import '../../support/fake_playback_service.dart';

WatchRoom makeRoom({
  int revision = 1,
  String state = 'paused',
  int position = 10000,
  int anchor = 100000,
  int sequence = 0,
  String source = 'source',
  List<String> waiting = const [],
}) => WatchRoom(
  roomId: 'room',
  code: 'ABC123',
  capacity: 8,
  ownerMemberId: 'member',
  media: WatchMedia(
    itemId: 'movie',
    mediaSourceId: source,
    title: 'Movie',
    type: 'Movie',
    runTimeMs: 600000,
  ),
  playback: WatchPlayback(
    revision: revision,
    state: state,
    positionMs: position,
    serverTime: anchor,
    syncSequence: sequence,
    waitingMemberIds: waiting,
  ),
  members: const [],
);

class RoomClient extends WatchTogetherClient {
  RoomClient()
    : super(
        session: OfflineTestSession('https://emby.example'),
        store: InMemoryKeyValueStore(),
      );
  WatchRoom? current = makeRoom();
  bool online = true;
  @override
  bool get reconnecting => !online;
  @override
  String get memberId => 'self';
  int now = 100000;
  final commands = <String>[];
  final statuses = <({String status, int position})>[];
  bool echoStatus = false;
  @override
  WatchRoom? get room => current;
  @override
  bool get connected => online;
  @override
  int get serverNowMs => now;
  @override
  Future<void> command(String action, {int? positionMs}) async {
    commands.add(action);
  }

  @override
  void reportStatus(String status, {int positionMs = 0}) {
    statuses.add((status: status, position: positionMs));
    if (echoStatus) notifyListeners();
  }

  void update(WatchRoom? value) {
    current = value;
    notifyListeners();
  }

  void disconnect() {
    online = false;
    notifyListeners();
  }
}

class RoomEngine extends FakePlaybackEngine implements PausedOpenEngine {
  int pausedOpens = 0;
  Completer<void>? seekGate;
  Completer<void>? seekStarted;
  Completer<PlaybackStats>? pendingStats;

  @override
  Future<PlaybackStats> readStats() async {
    final current = await super.readStats();
    return pendingStats?.future ?? current;
  }

  bool bufferOnSeek = false;
  bool playRequested = false;
  @override
  Future<void> play() async {
    playRequested = true;
    await super.play();
  }

  @override
  Future<void> pause() async {
    playRequested = false;
    await super.pause();
  }

  @override
  Future<void> openPaused(PlaybackPlan plan) async {
    pausedOpens++;
    await super.open(plan);
  }

  @override
  Future<void> seekTo(Duration position) async {
    await super.seekTo(position);
    if (bufferOnSeek) {
      emit(PlaybackSnapshot(position: position, buffering: true));
      await Future<void>.delayed(Duration.zero);
    }
    if (seekStarted?.isCompleted == false) seekStarted!.complete();
    await seekGate?.future;
  }
}

// Cap unexpected repeated applications so a regression fails with evidence
// instead of starving the test runner's event queue indefinitely.
class StartupFrameProbe implements WatchFrameProbe {
  Duration? frame;
  Completer<Duration?>? pending;
  @override
  Future<Duration?> readWatchFramePosition() async => pending?.future ?? frame;
}

class BoundedWatchPlayer extends PlayerController {
  @override
  WatchFrameProbe? watchFrameProbe;

  BoundedWatchPlayer({
    required super.itemId,
    required super.library,
    required super.playback,
    required super.engine,
    required super.reporter,
    super.delay,
  });

  int watchApplications = 0;
  int? watchApplicationLimit;

  @override
  Future<void> applyWatchState({
    required bool playing,
    required Duration position,
    double rate = 1,
    bool seek = true,
  }) {
    watchApplications++;
    if (watchApplicationLimit != null &&
        watchApplications > watchApplicationLimit!) {
      throw StateError(
        'Repeated room-state applications starved the event queue',
      );
    }
    return super.applyWatchState(
      playing: playing,
      position: position,
      rate: rate,
      seek: seek,
    );
  }
}

Future<void> settle([bool Function()? condition]) async {
  for (var i = 0; i < 100; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    if (condition == null || condition()) return;
  }
  fail('Playback did not settle');
}

void main() {
  late RoomClient client;
  late RoomEngine engine;
  late FakePlaybackReporter reporter;
  late BoundedWatchPlayer player;
  WatchPlaybackCoordinator? coordinator;
  setUp(() {
    client = RoomClient();
    engine = RoomEngine();
    reporter = FakePlaybackReporter();
    final library = FakeLibraryService()
      ..itemsByView = {
        fakeMoviesView.id: [
          MediaItem(
            id: 'movie',
            name: 'Movie',
            type: 'Movie',
            runTimeTicks: 6000000000,
            userData: const UserItemData(positionTicks: 900000000),
          ),
        ],
      };
    player = BoundedWatchPlayer(
      itemId: 'movie',
      library: library,
      playback: FakePlaybackService(),
      engine: engine,
      reporter: reporter,
      delay: (_) async {},
    );
  });
  tearDown(() async {
    await coordinator?.close();
    coordinator?.dispose();
    coordinator = null;
    player.dispose();
    client.dispose();
  });
  WatchPlaybackCoordinator bind() => coordinator = WatchPlaybackCoordinator(
    client: client,
    controller: player,
    roomId: 'room',
    itemId: 'movie',
  );

  test(
    'room start overrides personal resume and opens paused before ready',
    () async {
      bind();
      await player.load();
      expect(engine.pausedOpens, 1);
      expect(engine.openedPlans.single.startAt, const Duration(seconds: 10));
      expect(player.state.resumedFrom, isNull);
      expect(player.state.playing, isFalse);
      expect(engine.playCalls, 0);
      expect(reporter.startedAt, const Duration(seconds: 10));
    },
  );

  test('user controls issue commands; remote apply never echoes and reports locally', () async {
    bind();
    await player.load();
    await player.togglePlayPause();
    await player.seekTo(const Duration(seconds: 20));
    expect(client.commands, ['play', 'seek']);
    expect(engine.playCalls, 0);
    expect(engine.seeks, isEmpty);
    await player.setRate(1.5);
    expect(coordinator!.notice, contains('固定'));
    expect(engine.rates, isNot(contains(1.5)));
    client.current = makeRoom(state: 'playing');
    await player.applyWatchState(
      playing: true,
      position: const Duration(seconds: 30),
    );
    expect(engine.playCalls, 1);
    expect(engine.seeks.last, const Duration(seconds: 30));
    expect(client.commands, ['play', 'seek']);
    expect(reporter.progressReports.last.paused, isFalse);
  });

  test(
    'drift uses a small rate correction and hard seeks past two seconds',
    () async {
      final sync = bind();
      await player.load();
      client.current = makeRoom(state: 'playing', position: 11000);
      await sync.start();
      expect(engine.rates.last, 1.05);
      expect(engine.seeks, isEmpty);
      client.update(makeRoom(revision: 2, state: 'playing', position: 15000));
      await settle(() => engine.seeks.isNotEmpty);
      expect(engine.seeks.last, const Duration(seconds: 15));
      expect(engine.rates.last, 1);
      expect(client.commands, isEmpty);
    },
  );

  test('a target acknowledged before decoded output stays loading', () async {
    final probe = StartupFrameProbe();
    player.watchFrameProbe = probe;
    client.current = makeRoom(state: 'waiting', position: 224484);
    final sync = bind();
    await player.load();
    await sync.start();
    expect(client.statuses.last.status, 'loading');
    expect(engine.seeks, isEmpty);
    probe.frame = const Duration(milliseconds: 248749);
    client.notifyListeners();
    await settle(() => engine.seeks.isNotEmpty);
    client.notifyListeners();
    await settle();
    expect(engine.seeks, [const Duration(milliseconds: 224484)]);
    expect(client.statuses.map((s) => s.status), isNot(contains('ready')));
    probe.frame = const Duration(milliseconds: 224480);
    client.notifyListeners();
    await settle(() => client.statuses.last.status == 'ready');
    expect(engine.playCalls, 0);
    expect(client.commands, isEmpty);
  });

  test(
    'a decoded jump on release gets a single local paused correction',
    () async {
      final probe = StartupFrameProbe()..frame = const Duration(seconds: 10);
      player.watchFrameProbe = probe;
      client.current = makeRoom(state: 'waiting');
      final sync = bind();
      await player.load();
      await sync.start();
      expect(client.statuses.last.status, 'ready');
      client.update(makeRoom(state: 'playing', revision: 2));
      await settle(() => engine.playRequested);
      client.now += 500;
      probe.frame = const Duration(seconds: 33);
      engine.emit(PlaybackSnapshot(position: probe.frame!, playing: true));
      client.notifyListeners();
      await settle(() => engine.seeks.isNotEmpty);
      expect(engine.playRequested, isFalse);
      expect(engine.seeks.single, const Duration(milliseconds: 11500));
      client.notifyListeners();
      await settle();
      expect(engine.seeks, hasLength(1));
      expect(client.commands, isEmpty);
    },
  );

  test('manual check leaves aligned playback running and fixes a late frame once', () async {
    final probe = StartupFrameProbe()..frame = const Duration(seconds: 10);
    player.watchFrameProbe = probe;
    client.current = makeRoom(state: 'playing');
    final sync = bind();
    await player.load();
    await sync.start();
    final pauses = engine.pauseCalls;
    client.update(makeRoom(state: 'playing', sequence: 1));
    await settle();
    expect(engine.seeks, isEmpty);
    expect(engine.pauseCalls, pauses);
    probe.frame = const Duration(milliseconds: 8500);
    client.update(makeRoom(state: 'playing', sequence: 2));
    await settle(() => engine.seeks.isNotEmpty);
    expect(engine.seeks, [const Duration(seconds: 11)]);
    client.update(makeRoom(state: 'playing', sequence: 2));
    await settle();
    expect(engine.seeks, hasLength(1));
    expect(client.commands, isEmpty);
  });

  test('paused check defers during refill and preserves pause when it corrects', () async {
    final probe = StartupFrameProbe()..frame = const Duration(seconds: 8);
    player.watchFrameProbe = probe;
    final sync = bind();
    await player.load();
    await sync.start();
    engine.emit(const PlaybackSnapshot(position: Duration(seconds: 10), buffering: true));
    await settle();
    client.update(makeRoom(sequence: 1));
    await settle();
    expect(engine.seeks, isEmpty);
    engine.emit(const PlaybackSnapshot(position: Duration(seconds: 10)));
    client.update(makeRoom(sequence: 1));
    await settle(() => engine.seeks.isNotEmpty);
    client.update(makeRoom(sequence: 1));
    await settle();
    expect(engine.seeks, [const Duration(seconds: 10)]);
    expect(engine.playCalls, 0);
  });

  test('a stale frame read cannot report ready after a newer pause', () async {
    final probe = StartupFrameProbe()..pending = Completer<Duration?>();
    player.watchFrameProbe = probe;
    client.current = makeRoom(state: 'waiting');
    final sync = bind();
    await player.load();
    final checking = sync.start();
    await settle();
    client.update(makeRoom(state: 'paused', revision: 2));
    probe.pending!.complete(const Duration(seconds: 10));
    await checking;
    expect(client.statuses.map((s) => s.status), isNot(contains('ready')));
    expect(engine.playCalls, 0);
  });

  test(
    'an empty decoder at the start deadline cannot rewind the room',
    () async {
      player.watchFrameProbe = StartupFrameProbe();
      client.current = makeRoom(state: 'waiting', position: 223313);
      final sync = bind();
      await player.load();
      await sync.start();
      engine.emit(const PlaybackSnapshot(buffering: true));
      await settle(() => player.state.buffering);
      client.now += 15000;
      client.update(
        makeRoom(
          state: 'playing',
          position: 223313,
          revision: 2,
          anchor: client.now,
        ),
      );
      await settle(() => engine.playRequested);
      expect(client.statuses.last.status, 'loading');
      expect(
        client.statuses.where(
          (s) => s.status == 'buffering' && s.position == 0,
        ),
        isEmpty,
      );
      expect(client.commands, isEmpty);
    },
  );

  test('a late join reports a real refill after its first aligned frame', () async {
    final probe = StartupFrameProbe()..frame = const Duration(seconds: 40);
    player.watchFrameProbe = probe;
    client.now += 30000;
    client.current = makeRoom(state: 'playing');
    final sync = bind();
    await player.load();
    engine.emit(PlaybackSnapshot(position: probe.frame!, playing: true));
    await settle(() => player.state.playing);
    await sync.start();
    engine.emit(PlaybackSnapshot(position: probe.frame!, buffering: true));
    await settle(() => client.statuses.last.status != 'playing');
    expect(client.statuses.last, (status: 'buffering', position: 40000));
  });

  test(
    'sync indicator follows local frames, pending peers and real progress',
    () async {
      final probe = StartupFrameProbe();
      player.watchFrameProbe = probe;
      client.current = makeRoom(state: 'waiting', waiting: ['self', 'peer']);
      final sync = bind();
      await player.load();
      await sync.start();
      expect(sync.phase, WatchSyncPhase.loading);
      probe.frame = const Duration(seconds: 10);
      client.update(makeRoom(state: 'waiting', waiting: ['peer']));
      await settle(() => sync.phase == WatchSyncPhase.waitingForPeers);
      client.update(makeRoom(state: 'waiting', waiting: ['self']));
      await settle(() => sync.phase == WatchSyncPhase.aligning);
      client.update(makeRoom(revision: 2, state: 'playing'));
      await settle(() => engine.playRequested);
      engine.emit(
        const PlaybackSnapshot(position: Duration(seconds: 10), playing: true),
      );
      client.notifyListeners();
      await settle();
      expect(sync.phase, WatchSyncPhase.aligning);
      client.now += 500;
      engine.emit(
        const PlaybackSnapshot(
          position: Duration(milliseconds: 10500),
          playing: true,
        ),
      );
      client.notifyListeners();
      await settle(() => sync.phase == null);
      client.now += 1100;
      client.notifyListeners();
      await settle();
      expect(sync.phase, isNull); // ordinary rate correction stays silent
      client.disconnect();
      await settle(() => sync.phase == WatchSyncPhase.reconnecting);
      client.online = true;
      client.update(makeRoom(revision: 3, state: 'paused'));
      await settle(() => sync.phase == null);
      expect(client.commands, isEmpty);
    },
  );

  test('future anchors remain paused', () async {
    final sync = bind();
    await player.load();
    client.current = makeRoom(state: 'playing', anchor: 100500);
    await sync.start();
    expect(engine.playCalls, 0);
    expect(player.state.playing, isFalse);
  });

  test(
    'a slow paused-open can play before its first drift correction',
    () async {
      final sync = bind();
      await player.load();
      client.now += 18000;
      client.current = makeRoom(state: 'playing');
      await sync.start();
      expect(engine.playRequested, isTrue);
      expect(engine.seeks, isEmpty);
    },
  );

  test(
    'a paused open at zero preserves the first playable timestamp',
    () async {
      client.current = makeRoom(state: 'waiting', position: 0);
      final sync = bind();
      await player.load();
      const first = Duration(seconds: 12);
      engine.emit(const PlaybackSnapshot(position: first));
      await settle(() => player.state.position == first);
      await sync.start();
      expect(engine.seeks, isEmpty);
      client.update(makeRoom(state: 'playing', position: 0, revision: 2));
      for (var i = 1; i <= 4; i++) {
        client.now += 500;
        engine.emit(
          PlaybackSnapshot(
            position: first + Duration(milliseconds: i * 500),
            playing: true,
          ),
        );
        client.notifyListeners();
        await settle();
      }
      expect(engine.seeks, isEmpty);
      client.now += 12000;
      engine.emit(
        const PlaybackSnapshot(position: Duration(seconds: 26), playing: true),
      );
      await settle(() => player.state.position.inSeconds == 26);
      client.notifyListeners();
      await settle(() => engine.seeks.isNotEmpty);
      expect(engine.seeks, [const Duration(seconds: 14)]);
    },
  );

  test(
    'only confirmed cached media with stalled output requests a local retry',
    () async {
      var retries = 0;
      final sync = coordinator = WatchPlaybackCoordinator(
        client: client,
        controller: player,
        roomId: 'room',
        itemId: 'movie',
        stallTimeout: Duration.zero,
        onBufferedStall: () {
          retries++;
        },
      );
      await player.load();
      client.current = makeRoom(state: 'playing');
      await sync.start();
      client.notifyListeners();
      await settle(() => engine.statsCalls > 0);
      expect(retries, 0);
      engine.stats = const PlaybackStats(cacheSeconds: 30);
      sync.setForeground(false);
      client.notifyListeners();
      await settle();
      expect(retries, 0);
      sync.setForeground(true);
      await settle();
      client.notifyListeners();
      await settle(() => retries == 1);
      expect(client.commands, isEmpty);
    },
  );

  test('a newer pause supersedes a pending cached-stall check', () async {
    var retries = 0;
    final sync = coordinator = WatchPlaybackCoordinator(
      client: client,
      controller: player,
      roomId: 'room',
      itemId: 'movie',
      stallTimeout: Duration.zero,
      onBufferedStall: () {
        retries++;
      },
    );
    await player.load();
    client.current = makeRoom(state: 'playing');
    await sync.start();
    engine.pendingStats = Completer<PlaybackStats>();
    client.notifyListeners();
    await settle(() => engine.statsCalls > 0);
    client.update(makeRoom(revision: 2));
    engine.pendingStats!.complete(const PlaybackStats(cacheSeconds: 30));
    await settle(() => !player.state.playing);
    expect(retries, 0);
    expect(client.commands, isEmpty);
  });

  for (final refill in [1000, 4000]) {
    test('a moving room allows a ${refill}ms refill and catches up', () async {
      final sync = bind();
      await player.load();
      var position = 10000;
      var readyAt = refill;
      var seeksSeen = 0;
      var firstAdvance = 0;
      final seeksDuringRefill = <int>[];
      engine.bufferOnSeek = true;
      engine.emit(
        PlaybackSnapshot(
          position: Duration(milliseconds: position),
          buffering: true,
        ),
      );
      await settle(() => player.state.buffering);
      client.current = makeRoom(state: 'playing');
      await sync.start();
      for (var elapsed = 500; elapsed <= 120000; elapsed += 500) {
        client.now = 100000 + elapsed;
        final buffering = elapsed < readyAt;
        if (!buffering && engine.playRequested) {
          position += (500 * player.state.rate).round();
          if (firstAdvance == 0) firstAdvance = elapsed;
        }
        engine.emit(
          PlaybackSnapshot(
            position: Duration(milliseconds: position),
            playing: engine.playRequested,
            buffering: buffering,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        client.notifyListeners();
        await Future<void>.delayed(Duration.zero);
        if (engine.seeks.length > seeksSeen) {
          if (buffering) seeksDuringRefill.add(elapsed);
          position = engine.seeks.last.inMilliseconds;
          readyAt = elapsed + refill;
          seeksSeen = engine.seeks.length;
        }
        if (elapsed == 12000) {
          expect(seeksDuringRefill, isEmpty);
          expect(firstAdvance, inInclusiveRange(1, 12000));
        }
      }
      expect(engine.seeks.length, refill == 4000 ? 1 : 0);
      expect((130000 - position).abs(), lessThanOrEqualTo(250));
      expect(client.commands, isEmpty);
      expect(client.statuses.map((s) => s.status), contains('buffering'));
    });
  }

  // Production captured both native players acknowledging a 232.5 s seek and
  // resuming near 250.4 s and 272.7 s respectively, on the same room revision.
  for (final (firstLanding, retryError) in [
    (250417, 0),
    (272731, 22000),
    (210000, 0),
  ]) {
    test(
      'a native landing at $firstLanding ms converges after a bounded local correction',
      () async {
        client.current = makeRoom(position: 224484);
        final sync = bind();
        await player.load();
        client.current = makeRoom(state: 'playing', position: 232538);
        await sync.start();
        expect(engine.seeks.single.inMilliseconds, 232538);
        var actual = firstLanding;
        var previousSeeks = 1;
        var alignedTicks = 0;
        final corrections = <int>[];
        for (var tick = 1; tick <= 240; tick++) {
          client.now += 250;
          if (engine.playRequested) actual += (250 * player.state.rate).round();
          engine.emit(
            PlaybackSnapshot(
              position: Duration(milliseconds: actual),
              playing: engine.playRequested,
            ),
          );
          await Future<void>.delayed(Duration.zero);
          client.notifyListeners();
          await Future<void>.delayed(Duration.zero);
          if (engine.seeks.length != previousSeeks) {
            expect(engine.playRequested, isFalse);
            previousSeeks = engine.seeks.length;
            corrections.add(tick);
            actual = engine.seeks.last.inMilliseconds + retryError;
          }
          if ((actual - (232538 + tick * 250)).abs() <= 250 &&
              engine.playRequested) {
            alignedTicks++;
          } else {
            alignedTicks = 0;
          }
        }
        expect(corrections, hasLength(1));
        expect(corrections.single * 250, greaterThanOrEqualTo(3000));
        expect(alignedTicks, greaterThanOrEqualTo(40));
        expect(client.commands, isEmpty);
      },
    );
  }

  test(
    'a bad second landing far behind requests local recovery only once',
    () async {
      var reopen = 0;
      final sync = coordinator = WatchPlaybackCoordinator(
        client: client,
        controller: player,
        roomId: 'room',
        itemId: 'movie',
        onAlignmentFailure: () => reopen++,
      );
      await player.load();
      client.current = makeRoom(state: 'playing', position: 232538);
      await sync.start();
      for (var i = 1; i <= 60; i++) {
        client.now += 500;
        engine.emit(
          PlaybackSnapshot(
            position: Duration(milliseconds: 190000 + i * 500),
            playing: engine.playRequested,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        client.notifyListeners();
        await Future<void>.delayed(Duration.zero);
      }
      expect(engine.seeks, hasLength(2));
      expect(reopen, 1);
      expect(client.commands, isEmpty);
    },
  );

  test(
    'a room pause overrides the local retry and its scheduled resume',
    () async {
      final sync = bind();
      await player.load();
      client.current = makeRoom(state: 'playing', position: 232538);
      await sync.start();
      for (var i = 1; i <= 10 && engine.seeks.length == 1; i++) {
        client.now += 500;
        engine.emit(
          PlaybackSnapshot(
            position: Duration(milliseconds: 272731 + i * 500),
            playing: true,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        client.notifyListeners();
        await Future<void>.delayed(Duration.zero);
      }
      expect(engine.seeks, hasLength(2));
      expect(engine.playRequested, isFalse);
      final playCalls = engine.playCalls;
      client.update(makeRoom(state: 'paused', revision: 2, position: 175000));
      await settle(() => engine.seeks.last == const Duration(seconds: 175));
      client.now += 60000;
      client.notifyListeners();
      await settle();
      expect(engine.playCalls, playCalls);
      expect(engine.playRequested, isFalse);
      expect(client.commands, isEmpty);
    },
  );

  test(
    'a held room target is applied once despite stale engine positions',
    () async {
      final sync = bind();
      await player.load();
      engine.bufferOnSeek = true;
      client.current = makeRoom(state: 'waiting', position: 30000);
      await sync.start();
      for (var i = 0; i < 5; i++) {
        engine.emit(
          const PlaybackSnapshot(
            position: Duration(seconds: 10),
            buffering: true,
          ),
        );
        await settle();
        client.notifyListeners();
        await settle();
      }
      expect(engine.seeks, [const Duration(seconds: 30)]);
      expect(client.statuses.map((s) => s.status), isNot(contains('ready')));
      client.update(makeRoom(state: 'paused', revision: 2, position: 50000));
      await settle();
      expect(engine.seeks.last, const Duration(seconds: 50));
      expect(engine.playCalls, 0);
    },
  );

  test(
    'a member still buffering at the room deadline can start later',
    () async {
      final sync = bind();
      await player.load();
      engine.emit(
        const PlaybackSnapshot(
          position: Duration(seconds: 10),
          buffering: true,
        ),
      );
      await settle(() => player.state.buffering);
      client.current = makeRoom(state: 'waiting');
      await sync.start();
      client.now += 15000;
      client.update(
        makeRoom(state: 'playing', revision: 2, anchor: client.now + 500),
      );
      await settle();
      expect(engine.playCalls, 0);
      client.now += 5000;
      client.notifyListeners();
      await settle();
      expect(engine.playRequested, isTrue);
      for (var i = 0; i < 3; i++) {
        engine.emit(
          const PlaybackSnapshot(
            position: Duration(seconds: 10),
            buffering: true,
          ),
        );
        await settle();
        client.notifyListeners();
        await settle();
      }
      expect(engine.playCalls, 1);
      expect(engine.seeks, isEmpty);
      // The remote pause must cancel play intent even if the native player
      // still says playing=false while blocked on input.
      client.update(makeRoom(state: 'paused', revision: 3));
      await settle(() => !engine.playRequested);
      expect(client.statuses.map((s) => s.status), isNot(contains('ready')));
    },
  );

  test('a newer seek and pause supersede a pending seek', () async {
    final sync = bind();
    await player.load();
    engine.seekStarted = Completer<void>();
    engine.seekGate = Completer<void>();
    client.current = makeRoom(state: 'playing', position: 30000);
    final starting = sync.start();
    await engine.seekStarted!.future;
    client.update(makeRoom(state: 'waiting', revision: 2, position: 40000));
    client.update(makeRoom(state: 'paused', revision: 3, position: 50000));
    engine.seekGate!.complete();
    await starting;
    expect(engine.seeks, [
      const Duration(seconds: 30),
      const Duration(seconds: 50),
    ]);
    expect(engine.playCalls, 0);
    expect(client.commands, isEmpty);
  });

  test(
    'waiting readiness is sent after seek and uses the new buffering state',
    () async {
      final sync = bind();
      await player.load();
      engine.bufferOnSeek = true;
      client.current = makeRoom(state: 'waiting', position: 30000);
      await sync.start();
      expect(engine.seeks.last, const Duration(seconds: 30));
      expect(client.statuses.map((s) => s.status), isNot(contains('ready')));
      expect(client.statuses.last.status, 'buffering');
      expect(engine.playCalls, 0);
    },
  );

  test('background loading retains away and sends no loading/ready', () async {
    final sync = bind();
    sync.setForeground(false);
    await sync.start();
    await player.load();
    client.notifyListeners();
    await settle();
    expect(client.statuses.map((s) => s.status).toList(), ['away']);
    expect(engine.playCalls, 0);
  });

  for (final inactive in ['background', 'disconnected', 'ended room']) {
    test('ready buffering $inactive yields to event timers', () async {
      final sync = bind();
      await player.load();
      engine.emit(const PlaybackSnapshot(buffering: true));
      await settle(() => player.state.buffering);
      expect(player.state.ready, isTrue);
      final before = player.watchApplications;
      player.watchApplicationLimit = before + 20;
      if (inactive == 'background') {
        sync.setForeground(false);
      } else if (inactive == 'disconnected') {
        client.disconnect();
      } else {
        client.update(null);
      }
      final eventTimer = Completer<void>();
      Timer.run(eventTimer.complete);
      await sync.start();
      await eventTimer.future;
      player.watchApplicationLimit = null;
      expect(player.watchApplications - before, lessThanOrEqualTo(2));
      expect(player.state.playing, isFalse);
      expect(client.commands, isEmpty);
      expect(
        client.statuses.map((entry) => entry.status),
        inactive == 'background' ? ['away'] : isEmpty,
      );
      expect(sync.notice, isNot(contains('同步暂时失败')));
    });
  }

  test('loading and error status echo is bounded per revision', () async {
    final sync = bind();
    client.echoStatus = true;
    await sync.start();
    for (var i = 0; i < 20; i++) {
      client.notifyListeners();
    }
    await settle();
    expect(client.statuses, hasLength(1));
    engine.openError = StateError('cannot open');
    await player.load();
    client.notifyListeners();
    await settle(() => client.statuses.length > 1);
    expect(client.statuses.map((s) => s.status).toList(), ['loading', 'error']);
  });

  test(
    'same item changed source pauses old player without claiming readiness',
    () async {
      final sync = bind();
      await player.load();
      client.current = makeRoom(state: 'playing');
      await sync.start();
      expect(player.state.playing, isTrue);
      client.statuses.clear();
      client.update(
        makeRoom(revision: 2, state: 'waiting', source: 'other-source'),
      );
      await settle(() => !player.state.playing);
      expect(engine.pauseCalls, greaterThan(0));
      expect(client.statuses, isEmpty);
      await sync.close();
      expect(client.statuses, isEmpty);
    },
  );

  test(
    'closing during a pending seek never resumes and does not pause the room',
    () async {
      final sync = bind();
      await player.load();
      engine.seekStarted = Completer<void>();
      engine.seekGate = Completer<void>();
      client.current = makeRoom(state: 'playing', position: 30000);
      final starting = sync.start();
      await engine.seekStarted!.future;
      final closing = sync.close();
      engine.seekGate!.complete();
      await Future.wait([starting, closing]);
      expect(engine.playCalls, 0);
      expect(player.state.playing, isFalse);
      expect(client.commands, isEmpty);
      expect(client.statuses.last.status, 'away');
    },
  );

  test(
    'sleep timer marks this viewer away and room ticks cannot resume it',
    () async {
      final sync = bind();
      await player.load();
      client.current = makeRoom(state: 'playing');
      await sync.start();
      player.setSleepTimer(const Duration(milliseconds: 1));
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await settle(() => !player.state.playing);
      final plays = engine.playCalls;
      client.notifyListeners();
      await settle();
      expect(player.state.playing, isFalse);
      expect(engine.playCalls, plays);
      expect(client.statuses.last.status, 'away');
      expect(client.commands, isEmpty);
      expect(sync.notice, contains('睡眠'));
    },
  );

  test(
    'background and disconnection pause locally without sending room pause',
    () async {
      final sync = bind();
      await player.load();
      client.current = makeRoom(state: 'playing');
      await sync.start();
      sync.setForeground(false);
      await settle(() => !player.state.playing);
      expect(client.statuses.last.status, 'away');
      sync.setForeground(true);
      await settle(() => player.state.playing);
      client.disconnect();
      await settle(() => !player.state.playing);
      expect(client.commands, isEmpty);
    },
  );
}
