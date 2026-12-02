import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_player/data/library/library_search_index.dart';
import 'package:media_player/data/library/search_index_store.dart';
import 'package:media_player/data/models/media_item.dart';

import '../../support/fake_library_service.dart';

MediaItem item(String id, String name, {String type = 'Movie'}) {
  return MediaItem(
    id: id,
    name: name,
    type: type,
    imageTag: 'image-$id',
    productionYear: 2024,
    userData: const UserItemData(
      played: true,
      isFavorite: true,
      unplayedItemCount: 2,
    ),
  );
}

class MemorySearchIndexStore implements SearchIndexStore {
  final Map<String, SearchIndexSnapshot> snapshots =
      <String, SearchIndexSnapshot>{};
  int reads = 0;
  int writes = 0;

  @override
  Future<SearchIndexSnapshot?> read(String scope) async {
    reads++;
    return snapshots[scope];
  }

  @override
  Future<void> write(SearchIndexSnapshot snapshot) async {
    writes++;
    snapshots[snapshot.scope] = snapshot;
  }
}

void main() {
  late Directory directory;
  late FakeLibraryService library;
  late MemorySearchIndexStore store;
  late DateTime now;
  late String scope;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('mp-search-index-');
    library = FakeLibraryService();
    store = MemorySearchIndexStore();
    now = DateTime.utc(2026, 12, 1, 12);
    scope = 'server-a\nuser-1';
  });

  tearDown(() async {
    await directory.delete(recursive: true);
  });

  CachedLibrarySearchIndex build({
    SearchIndexStore? overrideStore,
    String Function()? overrideScope,
  }) {
    return CachedLibrarySearchIndex(
      library: library,
      store: overrideStore ?? store,
      scope: overrideScope ?? () => scope,
      now: () => now,
    );
  }

  test('pages through the library, deduplicates and reuses memory', () async {
    library.searchableItems = List<MediaItem>.generate(
      201,
      (index) =>
          item(index == 200 ? 'movie-0' : 'movie-$index', 'Title $index'),
    );
    final index = build();

    final first = await index.search('Title', types: 'Movie', limit: 500);
    final second = await index.search('Title', types: 'Movie', limit: 500);

    expect(first, hasLength(200));
    expect(second.map((item) => item.id), first.map((item) => item.id));
    expect(
      library.searchableRequests.map((request) => request.startIndex),
      <int>[0, 200],
    );
    expect(
      library.searchableRequests.every((request) => request.limit == 200),
      isTrue,
    );
    expect(store.writes, 1);
    expect(store.reads, 1);
  });

  test('fresh disk cache is reused by a new index instance', () async {
    library.searchableItems = <MediaItem>[item('movie-1', '冰海战记')];
    await build().search('bhzj', types: 'Movie');
    library.searchableFailure = StateError('offline');

    final result = await build().search('bhzj', types: 'Movie');

    expect(result.single.id, 'movie-1');
    expect(library.searchableRequests, hasLength(1));
  });

  test('expired cache rebuilds from the server', () async {
    library.searchableItems = <MediaItem>[item('old', '旧标题')];
    final index = build();
    await index.search('旧', types: 'Movie');

    now = now.add(const Duration(hours: 25));
    library.searchableItems = <MediaItem>[item('new', '新标题')];
    final result = await index.search('新', types: 'Movie');

    expect(result.single.id, 'new');
    expect(library.searchableRequests, hasLength(2));
    expect(store.writes, 2);
  });

  test(
    'expired cache falls back to the old snapshot when rebuild fails',
    () async {
      library.searchableItems = <MediaItem>[item('old', '旧标题')];
      final index = build();
      await index.search('旧', types: 'Movie');

      now = now.add(const Duration(hours: 25));
      library.searchableFailure = StateError('offline');
      final result = await index.search('旧', types: 'Movie');

      expect(result.single.id, 'old');
    },
  );

  test('scope isolates server and user snapshots', () async {
    final index = build();
    library.searchableItems = <MediaItem>[item('a', '服务器甲')];
    expect((await index.search('服务器', types: 'Movie')).single.id, 'a');

    scope = 'server-b\nuser-2';
    library.searchableItems = <MediaItem>[item('b', '服务器乙')];
    expect((await index.search('服务器', types: 'Movie')).single.id, 'b');
    expect(store.snapshots, hasLength(2));
  });

  test('corrupt, old-version and scope-mismatched files are ignored', () async {
    final fileStore = FileSearchIndexStore(directory);
    await directory.create(recursive: true);
    final file = File('${directory.path}/${fileStore.fileNameForScope(scope)}');
    await file.writeAsString('{not json');
    library.searchableItems = <MediaItem>[item('movie-1', '冰海战记')];
    expect(
      (await build(
        overrideStore: fileStore,
      ).search('bhzj', types: 'Movie')).single.id,
      'movie-1',
    );

    await file.writeAsString(
      jsonEncode(<String, dynamic>{
        'version': 0,
        'scope': scope,
        'builtAt': now.toIso8601String(),
        'entries': const <dynamic>[],
      }),
    );
    expect(
      (await build(
        overrideStore: fileStore,
      ).search('bhzj', types: 'Movie')).single.id,
      'movie-1',
    );

    await file.writeAsString(
      jsonEncode(<String, dynamic>{
        'version': SearchIndexSnapshot.version,
        'scope': 'another-scope',
        'builtAt': now.toIso8601String(),
        'entries': const <dynamic>[],
      }),
    );
    expect(
      (await build(
        overrideStore: fileStore,
      ).search('bhzj', types: 'Movie')).single.id,
      'movie-1',
    );
  });

  test(
    'serialized snapshot contains no credentials, headers or URLs',
    () async {
      final fileStore = FileSearchIndexStore(directory);
      library.searchableItems = <MediaItem>[item('movie-1', '冰海战记')];
      await build(overrideStore: fileStore).search('bhzj', types: 'Movie');

      final file = File(
        '${directory.path}/${fileStore.fileNameForScope(scope)}',
      );
      final raw = await file.readAsString();
      expect(raw, contains('"version":1'));
      expect(raw, contains('"scope"'));
      expect(raw, isNot(contains('api_key')));
      expect(raw, isNot(contains('token')));
      expect(raw, isNot(contains('header')));
      expect(raw, isNot(contains('http://')));
      expect(raw, isNot(contains('https://')));
    },
  );

  test('first build failure surfaces to the optional caller', () async {
    library.searchableFailure = StateError('offline');

    await expectLater(build().search('冰海', types: 'Movie'), throwsStateError);
  });
}
