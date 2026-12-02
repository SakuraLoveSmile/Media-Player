import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../models/json_read.dart';
import 'search_index_entry.dart';

/// Versioned local title-index persistence. Implementations must never receive
/// credentials, authorized URLs, request headers or full library payloads.
abstract interface class SearchIndexStore {
  Future<SearchIndexSnapshot?> read(String scope);

  Future<void> write(SearchIndexSnapshot snapshot);
}

class SearchIndexSnapshot {
  const SearchIndexSnapshot({
    required this.scope,
    required this.builtAt,
    required this.entries,
  });

  factory SearchIndexSnapshot.fromJson(Map<String, dynamic> json) {
    final builtAt = DateTime.parse(asStringOr(json['builtAt'], ''));
    final rawEntries = json['entries'];
    final entries = rawEntries is List
        ? rawEntries
              .whereType<Map>()
              .map(
                (raw) =>
                    SearchIndexEntry.fromJson(Map<String, dynamic>.from(raw)),
              )
              .where(
                (entry) =>
                    entry.id.isNotEmpty &&
                    entry.name.isNotEmpty &&
                    entry.type.isNotEmpty,
              )
              .toList(growable: false)
        : const <SearchIndexEntry>[];
    return SearchIndexSnapshot(
      scope: asStringOr(json['scope'], ''),
      builtAt: builtAt.toUtc(),
      entries: entries,
    );
  }

  static const int version = 1;

  final String scope;
  final DateTime builtAt;
  final List<SearchIndexEntry> entries;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'version': version,
    'scope': scope,
    'builtAt': builtAt.toUtc().toIso8601String(),
    'entries': entries.map((entry) => entry.toJson()).toList(growable: false),
  };
}

/// Stores one JSON snapshot per scope below `search_index_v1/`.
class FileSearchIndexStore implements SearchIndexStore {
  FileSearchIndexStore(this.directory);

  final Directory directory;

  String fileNameForScope(String scope) {
    return '${sha256.convert(utf8.encode(scope))}.json';
  }

  File _fileFor(String scope) =>
      File('${directory.path}/${fileNameForScope(scope)}');

  @override
  Future<SearchIndexSnapshot?> read(String scope) async {
    try {
      final raw = await _fileFor(scope).readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final json = Map<String, dynamic>.from(decoded);
      if (json['version'] != SearchIndexSnapshot.version ||
          json['scope'] != scope) {
        return null;
      }
      final snapshot = SearchIndexSnapshot.fromJson(json);
      return snapshot.scope == scope ? snapshot : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(SearchIndexSnapshot snapshot) async {
    await directory.create(recursive: true);
    final file = _fileFor(snapshot.scope);
    final temp = File(
      '${file.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await temp.writeAsString(jsonEncode(snapshot.toJson()), flush: true);
      await temp.rename(file.path);
    } catch (_) {
      if (await temp.exists()) await temp.delete();
      rethrow;
    }
  }
}
