import 'package:pinyin/pinyin.dart';

import 'search_index_entry.dart';

/// Precomputed normalized title, full-pinyin and initials matches.
class SearchTextIndex {
  SearchTextIndex(Iterable<SearchIndexEntry> entries)
    : _entries = entries
          .where((entry) => entry.id.isNotEmpty && entry.name.isNotEmpty)
          .map(_IndexedEntry.new)
          .toList(growable: false);

  final List<_IndexedEntry> _entries;

  List<SearchIndexEntry> search(
    String query, {
    required String types,
    int limit = 60,
  }) {
    final normalizedQuery = _normalize(query);
    if (normalizedQuery.isEmpty || limit <= 0) {
      return const <SearchIndexEntry>[];
    }
    final wantedTypes = types
        .split(',')
        .map((type) => type.trim())
        .where((type) => type.isNotEmpty)
        .toSet();
    final hits = <String, _SearchHit>{};

    for (final indexed in _entries) {
      if (wantedTypes.isNotEmpty && !wantedTypes.contains(indexed.entry.type)) {
        continue;
      }
      final score = _score(indexed, normalizedQuery);
      if (score == null) continue;
      final previous = hits[indexed.entry.id];
      if (previous == null || score > previous.score) {
        hits[indexed.entry.id] = _SearchHit(indexed.entry, score);
      }
    }

    final result = hits.values.toList(growable: false)
      ..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        if (byScore != 0) return byScore;
        final byName = a.entry.name.compareTo(b.entry.name);
        if (byName != 0) return byName;
        return a.entry.id.compareTo(b.entry.id);
      });
    return result.take(limit).map((hit) => hit.entry).toList(growable: false);
  }

  int? _score(_IndexedEntry indexed, String query) {
    final allowSoftMatches = query.runes.length >= 2;
    final allowTypos = query.runes.length >= 3;
    final titleScore = _matchKindScore(
      query,
      indexed.title,
      allowSoftMatches: allowSoftMatches,
      allowTypos: allowTypos,
    );
    final pinyinScore = _matchKindScore(
      query,
      indexed.pinyin,
      allowSoftMatches: allowSoftMatches,
      allowTypos: allowTypos,
    );
    final initialsScore = _matchKindScore(
      query,
      indexed.initials,
      allowSoftMatches: allowSoftMatches,
      allowTypos: allowTypos,
    );
    final scores = <int?>[
      titleScore == null ? null : 100000 + titleScore,
      pinyinScore == null ? null : 50000 + pinyinScore,
      initialsScore == null ? null : 25000 + initialsScore,
    ];
    int? best;
    for (final score in scores) {
      if (score != null && (best == null || score > best)) best = score;
    }
    return best;
  }
}

class _IndexedEntry {
  _IndexedEntry(this.entry)
    : title = _normalize(ChineseHelper.convertToSimplifiedChinese(entry.name)),
      pinyin = _fullPinyin(
        _normalize(ChineseHelper.convertToSimplifiedChinese(entry.name)),
      ),
      initials = _initials(
        _normalize(ChineseHelper.convertToSimplifiedChinese(entry.name)),
      );

  final SearchIndexEntry entry;
  final String title;
  final String pinyin;
  final String initials;
}

class _SearchHit {
  const _SearchHit(this.entry, this.score);

  final SearchIndexEntry entry;
  final int score;
}

enum _MatchKind { exact, prefix, contains, subsequence, typo }

int? _matchKindScore(
  String query,
  String candidate, {
  required bool allowSoftMatches,
  required bool allowTypos,
}) {
  if (query.isEmpty || candidate.isEmpty) return null;
  if (query.runes.length == 1) {
    return candidate.contains(query) ? _kindScore(_MatchKind.contains) : null;
  }
  if (candidate == query) return _kindScore(_MatchKind.exact);
  if (candidate.startsWith(query)) return _kindScore(_MatchKind.prefix);
  if (candidate.contains(query)) return _kindScore(_MatchKind.contains);
  if (allowSoftMatches && _isSubsequence(query, candidate)) {
    return _kindScore(_MatchKind.subsequence);
  }
  if (allowTypos && _containsWithinEditDistance(query, candidate)) {
    return _kindScore(_MatchKind.typo);
  }
  return null;
}

int _kindScore(_MatchKind kind) => switch (kind) {
  _MatchKind.exact => 5000,
  _MatchKind.prefix => 4000,
  _MatchKind.contains => 3000,
  _MatchKind.subsequence => 2000,
  _MatchKind.typo => 1000,
};

String _normalize(String value) {
  final simplified = ChineseHelper.convertToSimplifiedChinese(value)
      .toLowerCase();
  return simplified.replaceAll(_nonWord, '');
}

final RegExp _nonWord = RegExp(r'[^\p{L}\p{N}]', unicode: true);

String _fullPinyin(String value) {
  try {
    return _normalize(
      PinyinHelper.getPinyin(
        value,
        separator: '',
        format: PinyinFormat.WITHOUT_TONE,
      ),
    );
  } catch (_) {
    final buffer = StringBuffer();
    for (final rune in value.runes) {
      final char = String.fromCharCode(rune);
      if (!ChineseHelper.isChinese(char)) {
        buffer.write(char);
        continue;
      }
      final values = PinyinHelper.convertToPinyinArray(
        char,
        PinyinFormat.WITHOUT_TONE,
      );
      buffer.write(values.isEmpty ? char : values.first);
    }
    return _normalize(buffer.toString());
  }
}

String _initials(String value) {
  final buffer = StringBuffer();
  for (final rune in value.runes) {
    final char = String.fromCharCode(rune);
    if (!ChineseHelper.isChinese(char)) {
      buffer.write(char);
      continue;
    }
    final values = PinyinHelper.convertToPinyinArray(
      char,
      PinyinFormat.WITHOUT_TONE,
    );
    buffer.write(values.isEmpty ? char : values.first.substring(0, 1));
  }
  return _normalize(buffer.toString());
}

bool _isSubsequence(String query, String candidate) {
  final queryRunes = query.runes.toList(growable: false);
  if (queryRunes.isEmpty) return false;
  var queryIndex = 0;
  for (final rune in candidate.runes) {
    if (rune == queryRunes[queryIndex]) {
      queryIndex++;
      if (queryIndex == queryRunes.length) return true;
    }
  }
  return false;
}

bool _containsWithinEditDistance(String query, String candidate) {
  final queryRunes = query.runes.toList(growable: false);
  final candidateRunes = candidate.runes.toList(growable: false);
  final maxEdits = queryRunes.length >= 8 ? 2 : 1;
  if ((queryRunes.length - candidateRunes.length).abs() > maxEdits) {
    return false;
  }
  final shortest = queryRunes.length - maxEdits;
  final longest = queryRunes.length + maxEdits;
  for (var length = shortest; length <= longest; length++) {
    if (length <= 0 || length > candidateRunes.length) continue;
    for (var start = 0; start + length <= candidateRunes.length; start++) {
      final window = candidateRunes.sublist(start, start + length);
      if (_withinEditDistance(queryRunes, window, maxEdits)) return true;
    }
  }
  return false;
}

bool _withinEditDistance(List<int> left, List<int> right, int maxEdits) {
  if ((left.length - right.length).abs() > maxEdits) return false;
  var previous = List<int>.generate(right.length + 1, (index) => index);
  for (var i = 1; i <= left.length; i++) {
    final current = List<int>.filled(right.length + 1, i);
    var rowMinimum = current[0];
    for (var j = 1; j <= right.length; j++) {
      final substitutionCost = left[i - 1] == right[j - 1] ? 0 : 1;
      final value = <int>[
        current[j - 1] + 1,
        previous[j] + 1,
        previous[j - 1] + substitutionCost,
      ].reduce((a, b) => a < b ? a : b);
      current[j] = value;
      if (value < rowMinimum) rowMinimum = value;
    }
    if (rowMinimum > maxEdits) return false;
    previous = current;
  }
  return previous[right.length] <= maxEdits;
}
