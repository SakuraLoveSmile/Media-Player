// Private named fields are intentional: callers provide semantic names.
// ignore_for_file: prefer_initializing_formals

import '../models/media_item.dart';
import 'library_service.dart';
import 'search_index_entry.dart';
import 'search_index_store.dart';
import 'search_text_index.dart';

/// Optional local title index used to supplement server-side SearchTerm.
abstract interface class LibrarySearchIndex {
  Future<List<MediaItem>> search(
    String query, {
    required String types,
    int limit = 60,
  });
}

class CachedLibrarySearchIndex implements LibrarySearchIndex {
  CachedLibrarySearchIndex({
    required LibraryService library,
    required SearchIndexStore store,
    required String Function() scope,
    DateTime Function()? now,
    this.cacheDuration = const Duration(hours: 24),
    this.pageSize = 200,
  }) : _library = library,
       _store = store,
       _scope = scope,
       _now = now ?? DateTime.now;

  static const String searchableTypes = 'Movie,Series,BoxSet,Person';

  final LibraryService _library;
  final SearchIndexStore _store;
  final String Function() _scope;
  final DateTime Function() _now;
  final Duration cacheDuration;
  final int pageSize;

  final Map<String, _LoadedIndex> _memory = <String, _LoadedIndex>{};
  final Map<String, Future<_LoadedIndex>> _loads =
      <String, Future<_LoadedIndex>>{};

  @override
  Future<List<MediaItem>> search(
    String query, {
    required String types,
    int limit = 60,
  }) async {
    final scope = _scope();
    if (scope.isEmpty || query.trim().isEmpty || limit <= 0) {
      return const <MediaItem>[];
    }
    final loaded = await _loaded(scope);
    return loaded.textIndex
        .search(query, types: types, limit: limit)
        .map((entry) => entry.toMediaItem())
        .toList(growable: false);
  }

  Future<_LoadedIndex> _loaded(String scope) async {
    final memory = _memory[scope];
    if (memory != null && _isFresh(memory.snapshot.builtAt)) return memory;
    final pending = _loads[scope];
    if (pending != null) return pending;
    final future = _load(scope, memory);
    _loads[scope] = future;
    try {
      return await future;
    } finally {
      if (identical(_loads[scope], future)) _loads.remove(scope);
    }
  }

  Future<_LoadedIndex> _load(String scope, _LoadedIndex? memory) async {
    SearchIndexSnapshot? fallback = memory?.snapshot;
    try {
      final stored = await _store.read(scope);
      if (stored != null &&
          (fallback == null || stored.builtAt.isAfter(fallback.builtAt))) {
        fallback = stored;
      }
      if (fallback != null && _isFresh(fallback.builtAt)) {
        return _remember(scope, fallback);
      }
    } catch (_) {
      // A cache read failure is equivalent to a missing cache.
    }

    try {
      final snapshot = await _build(scope);
      final loaded = _remember(scope, snapshot);
      try {
        await _store.write(snapshot);
      } catch (_) {
        // The in-memory index remains usable when persistence is unavailable.
      }
      return loaded;
    } catch (_) {
      if (fallback != null) return _remember(scope, fallback);
      rethrow;
    }
  }

  Future<SearchIndexSnapshot> _build(String scope) async {
    final entries = <String, SearchIndexEntry>{};
    var startIndex = 0;
    while (true) {
      final page = await _library.listSearchableItems(
        types: searchableTypes,
        startIndex: startIndex,
        limit: pageSize,
      );
      for (final item in page.items) {
        if (item.id.isEmpty) continue;
        entries.putIfAbsent(
          item.id,
          () => SearchIndexEntry.fromMediaItem(item),
        );
      }
      final next = page.nextStartIndex;
      if (page.items.isEmpty || page.isLast || next <= startIndex) break;
      startIndex = next;
    }
    return SearchIndexSnapshot(
      scope: scope,
      builtAt: _now().toUtc(),
      entries: entries.values.toList(growable: false),
    );
  }

  _LoadedIndex _remember(String scope, SearchIndexSnapshot snapshot) {
    return _memory[scope] = _LoadedIndex(
      snapshot,
      SearchTextIndex(snapshot.entries),
    );
  }

  bool _isFresh(DateTime builtAt) {
    return _now().isBefore(builtAt.toUtc().add(cacheDuration));
  }
}

class _LoadedIndex {
  const _LoadedIndex(this.snapshot, this.textIndex);

  final SearchIndexSnapshot snapshot;
  final SearchTextIndex textIndex;
}
