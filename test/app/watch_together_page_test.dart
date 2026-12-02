import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:media_player/app/providers.dart';
import 'package:media_player/app/services.dart';
import 'package:media_player/core/router/app_page.dart';
import 'package:media_player/core/router/app_routes.dart';
import 'package:media_player/data/models/media_item.dart';
import 'package:media_player/data/storage/key_value_store.dart';
import 'package:media_player/data/watch_together/watch_together_client.dart';
import 'package:media_player/features/search/search_page.dart';
import 'package:media_player/features/watch_together/watch_media_picker.dart';
import 'package:media_player/features/watch_together/watch_together_page.dart';
import 'package:media_player/ui/app_controls.dart';

import '../data/offline/offline_test_session.dart';
import '../support/fake_library_service.dart';
import '../support/fake_playback_engine.dart';
import '../support/fake_playback_reporter.dart';
import '../support/fake_playback_service.dart';
import '../support/fake_poster_cache.dart';
import 'session_gate_test.dart' show FakeAuth;

const _movie = MediaItem(
  id: 'movie',
  name: '待看电影',
  type: 'Movie',
  userData: UserItemData(positionTicks: 120000000),
);

WatchRoom _room({
  bool owner = true,
  bool guest = true,
  bool guestLagging = false,
  bool? autoSync,
}) => WatchRoom(
  roomId: 'room',
  code: 'ABC234',
  capacity: 4,
  ownerMemberId: 'owner',
  media: const WatchMedia(
    itemId: 'movie',
    mediaSourceId: 'source-b',
    title: '房间电影',
    type: 'Movie',
    runTimeMs: 60000,
  ),
  playback: WatchPlayback(
    autoSync: autoSync,
    revision: 1,
    state: 'paused',
    positionMs: 0,
    serverTime: 1,
    waitingMemberIds: const [],
  ),
  members: [
    const WatchMember(
      memberId: 'owner',
      name: '房主昵称',
      role: 'owner',
      connected: true,
      status: 'away',
      lagging: false,
    ),
    if (guest)
      WatchMember(
        memberId: 'guest',
        name: '朋友昵称',
        role: 'member',
        connected: true,
        status: 'away',
        lagging: guestLagging,
      ),
  ],
);

/// Keeps REST admission and websocket connection independently controllable.
class _Client extends WatchTogetherClient {
  _Client(InMemoryKeyValueStore store)
    : super(session: OfflineTestSession('http://127.0.0.1:1'), store: store);
  WatchRoom? currentRoom;
  bool socketConnected = false;
  bool socketReconnecting = false;
  bool owner = true;
  Completer<void>? admission;
  final acceptedStatuses = <String>[];
  final attemptedStatuses = <(String, bool)>[];
  String? createdItem, createdSource, joinedCode, kickedMember;
  int? createdPosition;
  bool ended = false;

  /// Simulates one transient upstream failure: the first [create] throws with
  /// this message, the retry is allowed to succeed.
  String? failNextCreate;
  int createCalls = 0;
  int clearedErrors = 0;
  String? clientError;
  @override
  String? get error => clientError;
  @override
  void clearError() {
    clearedErrors++;
    clientError = null;
    notifyListeners();
  }

  @override
  WatchRoom? get room => currentRoom;
  @override
  String? get memberId => owner ? 'owner' : 'guest';
  @override
  bool get connected => socketConnected;
  @override
  bool get reconnecting => socketReconnecting;
  @override
  bool get isOwner => owner && currentRoom != null;
  final syncActions = <String>[];
  @override
  Future<void> command(String action, {int? positionMs}) async {
    syncActions.add(action);
  }

  @override
  Future<void> setAutoSync(bool enabled) async {
    currentRoom = _room(autoSync: enabled);
    notifyListeners();
  }

  @override
  Future<void> create({
    required String itemId,
    String? mediaSourceId,
    int positionMs = 0,
  }) async {
    createCalls++;
    final failure = failNextCreate;
    if (failure != null) {
      failNextCreate = null;
      clientError = failure;
      throw WatchTogetherException('EMBY_TIMEOUT', failure);
    }
    createdItem = itemId;
    createdSource = mediaSourceId;
    createdPosition = positionMs;
    currentRoom = _room();
    notifyListeners();
    admission = Completer<void>();
    await admission!.future;
  }

  void connect() {
    socketConnected = true;
    notifyListeners();
    admission?.complete();
    admission = null;
  }

  @override
  Future<void> join(String code) async {
    joinedCode = code;
    owner = false;
    currentRoom = _room(owner: false);
    socketConnected = true;
    notifyListeners();
  }

  @override
  void reportStatus(String status, {int positionMs = 0}) {
    attemptedStatuses.add((status, connected));
    if (connected) acceptedStatuses.add(status);
  }

  @override
  Future<void> kick(String memberId) async {
    kickedMember = memberId;
    currentRoom = _room(guest: false);
    notifyListeners();
  }

  @override
  Future<void> end() async {
    ended = true;
    currentRoom = null;
    socketConnected = false;
    notifyListeners();
  }
}

void main() {
  late InMemoryKeyValueStore store;
  late _Client client;
  setUp(() {
    store = InMemoryKeyValueStore();
    client = _Client(store);
  });
  tearDown(() => client.dispose());

  Future<void> pumpPage(
    WidgetTester tester, {
    String? itemId,
    String? sourceId,
    FakeLibraryService? library,
    bool routed = false,
    Size surfaceSize = const Size(1000, 1600),
    double textScale = 1,
  }) async {
    await tester.binding.setSurfaceSize(surfaceSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final Widget app;
    if (routed) {
      final router = GoRouter(
        initialLocation: AppRoutes.watchTogetherFor(
          itemId: itemId,
          sourceId: sourceId,
        ),
        routes: <RouteBase>[
          GoRoute(
            path: AppRoutes.watchTogether,
            pageBuilder: (context, state) => appPage(
              state,
              WatchTogetherPage(
                initialItemId: state.uri.queryParameters['item'],
                initialSourceId: state.uri.queryParameters['source'],
              ),
            ),
          ),
          GoRoute(
            path: AppRoutes.search,
            pageBuilder: (context, state) => appPage(
              state,
              SearchPage(
                selectionMode: state.uri.queryParameters['pick'] == 'watch',
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      app = MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      );
    } else {
      app = MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: WatchTogetherPage(
          initialItemId: itemId,
          initialSourceId: sourceId,
        ),
      );
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bootstrapProvider.overrideWith(
            (ref) async => AppServices(
              auth: FakeAuth(),
              library:
                  library ?? FakeLibraryService(itemsById: {'movie': _movie}),
              posters: FakePosterCache(),
              playback: FakePlaybackService(),
              createEngine: FakePlaybackEngine.new,
              createReporter: FakePlaybackReporter.new,
              watchTogether: client,
            ),
          ),
        ],
        child: app,
      ),
    );
    await tester.pumpAndSettle();
  }

  void expectInsidePage(WidgetTester tester, Finder finder) {
    final pageRect = tester.getRect(
      find.byKey(const Key('watch-together-page')),
    );
    final rect = tester.getRect(finder);
    expect(rect.left, greaterThanOrEqualTo(pageRect.left - 0.01));
    expect(rect.right, lessThanOrEqualTo(pageRect.right + 0.01));
  }

  testWidgets(
    'room progress controls reflect capability, role and connection',
    (tester) async {
      client.currentRoom = _room();
      client.connect();
      await pumpPage(tester);
      expect(find.text('更新一起看服务后可用'), findsOneWidget);
      client.currentRoom = _room(autoSync: false);
      client.notifyListeners();
      await tester.pumpAndSettle();
      final toggle = find.widgetWithText(SwitchListTile, '定时同步进度');
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(toggle).value, true);
      client.owner = false;
      client.notifyListeners();
      await tester.pump();
      expect(tester.widget<SwitchListTile>(toggle).onChanged, isNull);
      final manual = find.widgetWithText(ListTile, '立即同步进度');
      await tester.ensureVisible(manual);
      await tester.tap(manual);
      await tester.pump();
      expect(client.syncActions, ['syncNow']);
      expect(
        find.descendant(of: manual, matching: find.text('已请求全房校准播放进度')),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('已请求全房校准播放进度'), findsNothing);
      client.socketConnected = false;
      client.notifyListeners();
      await tester.pump();
      expect(tester.widget<ListTile>(manual).onTap, isNull);
    },
  );

  testWidgets(
    'service configuration requires trust confirmation and saves URL',
    (tester) async {
      await pumpPage(tester);
      await tester.enterText(
        find.byKey(const Key('watch-service-url')),
        'http://127.0.0.1:3456',
      );
      await tester.tap(find.text('保存服务地址'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('信任这个一起看服务？'), findsOneWidget);
      expect(await store.read(WatchTogetherClient.serviceKey), isNull);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(client.baseUrl, isNull);
      await tester.tap(find.text('保存服务地址'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('确认'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pumpAndSettle();
      expect(
        await store.read(WatchTogetherClient.serviceKey),
        'http://127.0.0.1:3456/watch/v1',
      );
      expect(find.byKey(const Key('watch-service-url')), findsNothing);
      expect(find.text('http://127.0.0.1:3456/watch/v1'), findsOneWidget);
      await tester.tap(find.byKey(const Key('watch-service-edit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('watch-service-url')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('configured service collapses but keeps reconnect available', (
    tester,
  ) async {
    await tester.runAsync(
      () => client.configure(Uri.parse('http://127.0.0.1:3456')),
    );
    client.currentRoom = _room();
    client.socketReconnecting = true;
    await pumpPage(tester, surfaceSize: const Size(360, 800));

    expect(find.byKey(const Key('watch-service-url')), findsNothing);
    expect(find.byKey(const Key('watch-service-edit')), findsOneWidget);
    expect(find.text('重连'), findsOneWidget);
    expect(find.text('重新连接中，本机播放已暂停'), findsOneWidget);

    await tester.tap(find.byKey(const Key('watch-service-edit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('watch-service-url')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'create waits for websocket before lobby announces loading once',
    (tester) async {
      await tester.runAsync(
        () => client.configure(Uri.parse('http://127.0.0.1:3456')),
      );
      await pumpPage(tester, itemId: 'movie', sourceId: 'source-b');
      await tester.tap(find.text('从我的观看进度开始'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('watch-create')));
      await tester.pump();
      expect(client.createdItem, 'movie');
      expect(client.createdSource, 'source-b');
      expect(client.createdPosition, 12000);
      expect(client.room, isNotNull);
      expect(client.connected, isFalse);
      expect(client.attemptedStatuses, isEmpty);
      client.connect();
      await tester.pumpAndSettle();
      expect(client.acceptedStatuses, ['loading']);
      client.notifyListeners();
      await tester.pumpAndSettle();
      expect(client.acceptedStatuses, ['loading']);
      expect(find.text('ABC234'), findsOneWidget);
      expect(find.text('房主昵称（我）'), findsOneWidget);
      expect(find.text('朋友昵称'), findsOneWidget);
      expect(find.text('移出'), findsOneWidget);
      await tester.ensureVisible(find.text('解散房间'));
      expect(find.text('解散房间'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('join shows members and hides owner administration', (
    tester,
  ) async {
    await tester.runAsync(
      () => client.configure(Uri.parse('http://127.0.0.1:3456')),
    );
    await pumpPage(tester);
    await tester.ensureVisible(find.byKey(const Key('watch-room-code')));
    await tester.enterText(find.byKey(const Key('watch-room-code')), 'abc234');
    await tester.ensureVisible(find.byKey(const Key('watch-join')));
    await tester.tap(find.byKey(const Key('watch-join')));
    await tester.pumpAndSettle();
    expect(client.joinedCode, 'abc234');
    expect(find.text('朋友昵称（我）'), findsOneWidget);
    expect(find.text('房主昵称'), findsOneWidget);
    expect(find.text('房主 · 未在观看'), findsOneWidget);
    expect(find.text('未在观看'), findsOneWidget);
    expect(find.text('移出'), findsNothing);
    expect(find.text('解散房间'), findsNothing);
    expect(client.acceptedStatuses, ['loading']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('owner kick and end ask confirmation before taking effect', (
    tester,
  ) async {
    client.currentRoom = _room();
    client.socketConnected = true;
    await pumpPage(tester);
    await tester.ensureVisible(find.text('移出'));
    await tester.tap(find.text('移出'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(client.kickedMember, isNull);
    expect(find.text('移出成员？'), findsOneWidget);
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    expect(client.kickedMember, 'guest');
    expect(find.text('朋友昵称'), findsNothing);
    await tester.ensureVisible(find.text('解散房间'));
    await tester.tap(find.text('解散房间'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(client.ended, isFalse);
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    expect(client.ended, isTrue);
    expect(find.byKey(const Key('watch-room-code')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'picker starts from a series, follows season without Season.seriesId and selects source',
    (tester) async {
      const series = MediaItem(id: 'show', name: '测试剧集', type: 'Series');
      const season = MediaItem(id: 'season', name: '第一季', type: 'Season');
      final episode = MediaItem.fromJson({
        'Id': 'episode',
        'Name': '第一集',
        'Type': 'Episode',
        'MediaSources': [
          {'Id': 'source-a', 'Name': '1080P', 'Container': 'mkv'},
          {'Id': 'source-b', 'Name': '4K版本', 'Container': 'mkv'},
        ],
      });
      final library = FakeLibraryService(
        itemsByView: {
          '': [series],
        },
        itemsById: {'episode': episode},
        seasonsBySeries: {
          'show': [season],
        },
        episodesBySeason: {
          'season': [episode],
        },
      );
      WatchMediaSelection? selection;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  selection = await Navigator.of(context)
                      .push<WatchMediaSelection>(
                        MaterialPageRoute(
                          builder: (_) => WatchMediaPicker(
                            library: library,
                            initialItem: series,
                          ),
                        ),
                      );
                },
                child: const Text('打开选片'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开选片'));
      await tester.pumpAndSettle();
      expect(library.seasonsRequests, <String>['show']);
      await tester.tap(find.byKey(const ValueKey('watch-pick-season')));
      await tester.pumpAndSettle();
      expect(library.episodeRequests.single, (
        seriesId: 'show',
        seasonId: 'season',
      ));
      await tester.tap(find.byKey(const ValueKey('watch-pick-episode')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('所有成员使用同一版本'), findsOneWidget);
      await tester.tap(find.text('4K版本'));
      await tester.pumpAndSettle();
      expect(selection?.item.id, 'episode');
      expect(selection?.sourceId, 'source-b');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('picking media opens the app search field', (tester) async {
    await pumpPage(tester, routed: true);
    await tester.ensureVisible(find.text('选择电影或剧集单集'));
    await tester.tap(find.text('选择电影或剧集单集'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('search-field')), findsOneWidget);
    expect(find.byKey(const Key('watch-media-search')), findsNothing);

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('watch-together-page')), findsOneWidget);
    expect(find.text('选择电影或剧集单集'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('direct source failures stay visible on the watch page', (
    tester,
  ) async {
    final library = FakeLibraryService()..searchResults = <MediaItem>[_movie];
    await pumpPage(tester, library: library, routed: true);
    await tester.ensureVisible(find.text('选择电影或剧集单集'));
    await tester.tap(find.text('选择电影或剧集单集'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('search-field')), '待看');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tap(find.text('待看电影'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('watch-error')), findsOneWidget);
    expect(find.text('无法读取片源，请重试'), findsOneWidget);
    expect(find.text('选择电影或剧集单集'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'service address shows the Chinese domain instead of percent escapes',
    (tester) async {
      // Stored addresses are ASCII punycode; the field must show Unicode.
      await tester.runAsync(
        () => client.configure(
          Uri.parse('https://watch.xn--fhqths51enha.cn/watch/v1'),
        ),
      );
      await pumpPage(tester);
      expect(find.byKey(const Key('watch-service-url')), findsNothing);
      expect(find.text('https://watch.上杉九月.cn/watch/v1'), findsOneWidget);
      await tester.tap(find.byKey(const Key('watch-service-edit')));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(
        find.byKey(const Key('watch-service-url')),
      );
      expect(field.controller!.text, 'https://watch.上杉九月.cn/watch/v1');
      expect(field.controller!.text, isNot(contains('%E4')));
      expect(
        await store.read(WatchTogetherClient.serviceKey),
        'https://watch.xn--fhqths51enha.cn/watch/v1',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'saving a Chinese domain shows the Unicode address and stores punycode',
    (tester) async {
      await pumpPage(tester);
      await tester.enterText(
        find.byKey(const Key('watch-service-url')),
        'https://watch.上杉九月.cn',
      );
      await tester.tap(find.text('保存服务地址'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('确认'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('watch-service-url')), findsNothing);
      await tester.tap(find.byKey(const Key('watch-service-edit')));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(
        find.byKey(const Key('watch-service-url')),
      );
      expect(field.controller!.text, 'https://watch.上杉九月.cn/watch/v1');
      expect(field.controller!.text, isNot(contains('%')));
      expect(
        await store.read(WatchTogetherClient.serviceKey),
        'https://watch.xn--fhqths51enha.cn/watch/v1',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('saving a site prefix without v1 completes the API path', (
    tester,
  ) async {
    await pumpPage(tester);
    await tester.enterText(
      find.byKey(const Key('watch-service-url')),
      'https://watch.上杉九月.cn/watch/',
    );
    await tester.tap(find.text('保存服务地址'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('信任这个一起看服务？'), findsOneWidget);
    await tester.tap(find.text('确认'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('watch-service-url')), findsNothing);
    await tester.tap(find.byKey(const Key('watch-service-edit')));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const Key('watch-service-url')),
    );
    expect(field.controller!.text, 'https://watch.上杉九月.cn/watch/v1');
    expect(field.controller!.text, isNot(contains('%')));
    expect(
      await store.read(WatchTogetherClient.serviceKey),
      'https://watch.xn--fhqths51enha.cn/watch/v1',
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'a failed create shows the upstream reason and retries in place',
    (tester) async {
      await tester.runAsync(
        () => client.configure(Uri.parse('http://127.0.0.1:3456')),
      );
      client.failNextCreate = '媒体服务器响应超时，请稍后再试';
      await pumpPage(tester, itemId: 'movie', sourceId: 'source-b');
      await tester.tap(find.byKey(const Key('watch-create')));
      await tester.pumpAndSettle();
      expect(client.createCalls, 1);
      expect(find.byKey(const Key('watch-error')), findsOneWidget);
      expect(find.text('媒体服务器响应超时，请稍后再试'), findsOneWidget);
      expect(find.byKey(const Key('watch-error-retry')), findsOneWidget);
      expect(find.byKey(const Key('watch-error-dismiss')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // The retry replays the same action, clears the stale copy first and
      // then admits the room.
      final cleared = client.clearedErrors;
      await tester.ensureVisible(find.byKey(const Key('watch-error-retry')));
      await tester.tap(find.byKey(const Key('watch-error-retry')));
      await tester.pump();
      expect(client.createCalls, 2);
      expect(client.clearedErrors, greaterThan(cleared));
      expect(find.byKey(const Key('watch-error')), findsNothing);
      client.connect();
      await tester.pumpAndSettle();
      expect(find.text('ABC234'), findsOneWidget);
      expect(find.byKey(const Key('watch-error')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a new action clears the previous client error', (tester) async {
    await tester.runAsync(
      () => client.configure(Uri.parse('http://127.0.0.1:3456')),
    );
    client.clientError = '媒体服务器暂不可用，请稍后再试';
    await pumpPage(tester);
    expect(find.byKey(const Key('watch-error')), findsOneWidget);
    expect(find.text('媒体服务器暂不可用，请稍后再试'), findsOneWidget);

    final cleared = client.clearedErrors;
    await tester.ensureVisible(find.byKey(const Key('watch-room-code')));
    await tester.enterText(find.byKey(const Key('watch-room-code')), 'abc234');
    await tester.ensureVisible(find.byKey(const Key('watch-join')));
    await tester.tap(find.byKey(const Key('watch-join')));
    await tester.pumpAndSettle();
    expect(client.clearedErrors, greaterThan(cleared));
    expect(find.byKey(const Key('watch-error')), findsNothing);
    expect(client.joinedCode, 'abc234');
    expect(tester.takeException(), isNull);
  });

  testWidgets('dismissing the error clears it from the page and the client', (
    tester,
  ) async {
    await tester.runAsync(
      () => client.configure(Uri.parse('http://127.0.0.1:3456')),
    );
    client.clientError = '无法连接媒体服务器，请检查网络与服务器设置';
    await pumpPage(tester);
    expect(find.byKey(const Key('watch-error')), findsOneWidget);
    await tester.tap(find.byKey(const Key('watch-error-dismiss')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('watch-error')), findsNothing);
    expect(client.clientError, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow lobby cards stay stacked without overflow', (
    tester,
  ) async {
    await pumpPage(
      tester,
      surfaceSize: const Size(360, 800),
      itemId: 'movie',
      sourceId: 'source-b',
    );

    final create = find.byKey(const Key('watch-create'));
    final roomCode = find.byKey(const Key('watch-room-code'));
    expect(create, findsOneWidget);
    expect(roomCode, findsOneWidget);
    expect(
      tester.getTopLeft(create).dx,
      closeTo(tester.getTopLeft(roomCode).dx, 0.01),
    );
    expect(
      tester.getTopLeft(roomCode).dy,
      greaterThan(tester.getBottomLeft(create).dy),
    );

    for (final finder in <Finder>[
      find.byKey(const Key('watch-service-url')),
      create,
      roomCode,
      find.byKey(const Key('watch-join')),
    ]) {
      expect(finder, findsOneWidget);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      expectInsidePage(tester, finder);
    }
    expect(find.text('加入朋友的房间'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow room cards keep details and members within the page', (
    tester,
  ) async {
    client.currentRoom = _room();
    client.connect();
    await pumpPage(tester, surfaceSize: const Size(360, 800));

    for (final finder in <Finder>[
      find.text('ABC234'),
      find.text('房间电影'),
      find.byKey(const Key('watch-start')),
      find.text('房主昵称（我）'),
      find.text('朋友昵称'),
    ]) {
      expect(finder, findsOneWidget);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      expectInsidePage(tester, finder);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide lobby uses two columns and room details stay readable', (
    tester,
  ) async {
    await pumpPage(
      tester,
      surfaceSize: const Size(1200, 1600),
      itemId: 'movie',
      sourceId: 'source-b',
    );

    final create = find.byKey(const Key('watch-create'));
    final join = find.byKey(const Key('watch-join'));
    expect(create, findsOneWidget);
    expect(join, findsOneWidget);
    expect(tester.getTopLeft(create).dx, lessThan(tester.getTopLeft(join).dx));
    expect(
      tester.getRect(find.byKey(const Key('watch-together-page'))).width,
      lessThanOrEqualTo(840),
    );
    expect(tester.takeException(), isNull);

    client.currentRoom = _room();
    client.connect();
    await tester.pumpAndSettle();
    for (final finder in <Finder>[
      find.text('ABC234'),
      find.text('房间电影'),
      find.text('房主昵称（我）'),
      find.text('朋友昵称'),
    ]) {
      expect(finder, findsOneWidget);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      expectInsidePage(tester, finder);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('reconnecting status stays readable with large text', (
    tester,
  ) async {
    client.currentRoom = _room();
    client.socketReconnecting = true;
    await pumpPage(tester, surfaceSize: const Size(360, 800), textScale: 2);

    expect(find.text('重连中'), findsOneWidget);
    final detail = find.text('重新连接中，本机播放已暂停');
    expect(detail, findsOneWidget);
    await tester.ensureVisible(detail);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('primary actions keep their enablement contract', (tester) async {
    await pumpPage(tester, itemId: 'movie', sourceId: 'source-b');
    AppButton action(Finder finder) => tester.widget<AppButton>(finder);
    final create = find.byKey(const Key('watch-create'));
    final join = find.byKey(const Key('watch-join'));
    expect(action(create).onPressed, isNull);
    expect(action(join).onPressed, isNull);

    await tester.runAsync(
      () => client.configure(Uri.parse('http://127.0.0.1:3456')),
    );
    await tester.pumpAndSettle();
    expect(action(create).onPressed, isNotNull);
    expect(action(join).onPressed, isNotNull);

    client.currentRoom = _room();
    client.connect();
    client.notifyListeners();
    await tester.pumpAndSettle();
    final start = find.byKey(const Key('watch-start'));
    final enter = find.widgetWithText(AppButton, '进入播放');
    final pause = find.widgetWithText(AppButton, '全员暂停');
    expect(action(start).onPressed, isNotNull);
    expect(action(enter).onPressed, isNotNull);
    expect(action(pause).onPressed, isNotNull);

    client.socketConnected = false;
    client.socketReconnecting = true;
    client.notifyListeners();
    await tester.pumpAndSettle();
    expect(action(start).onPressed, isNull);
    expect(action(enter).onPressed, isNull);
    expect(action(pause).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lagging member status keeps the original copy', (tester) async {
    client.currentRoom = _room(guestLagging: true);
    client.connect();
    await pumpPage(tester);

    expect(find.text('房主 · 未在观看'), findsOneWidget);
    expect(find.text('未在观看 · 没跟上'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
