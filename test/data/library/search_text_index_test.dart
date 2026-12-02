import 'package:flutter_test/flutter_test.dart';
import 'package:media_player/data/library/search_index_entry.dart';
import 'package:media_player/data/library/search_text_index.dart';

SearchIndexEntry entry(String id, String name, {String type = 'Movie'}) =>
    SearchIndexEntry(id: id, name: name, type: type);

void main() {
  test('Chinese exact, prefix, contains, subsequence and typo matches', () {
    final index = SearchTextIndex(<SearchIndexEntry>[
      entry('exact', '冰海'),
      entry('prefix', '冰海战记'),
      entry('contains', '超级冰海'),
    ]);

    expect(index.search('冰海', types: 'Movie').map((item) => item.id), <String>[
      'exact',
      'prefix',
      'contains',
    ]);
    expect(index.search('冰战', types: 'Movie').map((item) => item.id), <String>[
      'prefix',
    ]);
    expect(
      index.search('冰海占记', types: 'Movie').map((item) => item.id),
      <String>['prefix'],
    );
  });

  test('full pinyin and initials find 冰海战记', () {
    final index = SearchTextIndex(<SearchIndexEntry>[
      entry('series', '冰海战记', type: 'Series'),
    ]);

    expect(index.search('binghai', types: 'Series').single.id, 'series');
    expect(index.search('bhzj', types: 'Series').single.id, 'series');
  });

  test('mixed Chinese and pinyin text matches after normalization', () {
    final index = SearchTextIndex(<SearchIndexEntry>[
      entry('mixed', '冰海战记 Vinland Saga'),
    ]);

    expect(index.search('冰海vin', types: 'Movie').single.id, 'mixed');
    expect(index.search('binghai', types: 'Movie').single.id, 'mixed');
  });

  test(
    'simplified/traditional, case, spaces and punctuation are normalized',
    () {
      final index = SearchTextIndex(<SearchIndexEntry>[
        entry('traditional', '冰海戰記'),
        entry('latin', 'Ice-Hai: 冰海战记！'),
      ]);

      expect(
        index.search('冰海战记', types: 'Movie').map((item) => item.id),
        contains('traditional'),
      );
      expect(index.search('ICE hai', types: 'Movie').single.id, 'latin');
    },
  );

  test('short queries do not enable typo matching', () {
    final index = SearchTextIndex(<SearchIndexEntry>[
      entry('series', '冰海战记', type: 'Series'),
    ]);

    expect(index.search('冰', types: 'Series').single.id, 'series');
    expect(index.search('冰占', types: 'Series'), isEmpty);
  });

  test('type filtering, stable sorting and id deduplication apply', () {
    final index = SearchTextIndex(<SearchIndexEntry>[
      entry('dup', '冰海战记', type: 'Series'),
      entry('dup', '冰海', type: 'Series'),
      entry('b', 'B冰海', type: 'Series'),
      entry('a', 'A冰海', type: 'Series'),
      entry('movie', '冰海', type: 'Movie'),
    ]);

    final result = index.search('冰海', types: 'Series', limit: 10);
    expect(result.map((item) => item.id), <String>['dup', 'a', 'b']);
    expect(result.where((item) => item.id == 'dup'), hasLength(1));
    expect(result.first.name, '冰海');
    expect(index.search('冰海', types: 'Series', limit: 1), hasLength(1));
  });

  test(
    'two edits are allowed only for queries of at least eight characters',
    () {
      final index = SearchTextIndex(<SearchIndexEntry>[
        entry('seven', 'abxxefg'),
        entry('eight', 'abxxefgh'),
      ]);

      expect(index.search('abcdefg', types: 'Movie'), isEmpty);
      expect(index.search('abcdefgh', types: 'Movie').single.id, 'eight');
    },
  );

  test('Chinese title matches outrank pinyin-only matches', () {
    final index = SearchTextIndex(<SearchIndexEntry>[
      entry('pinyin', '冰海'),
      entry('title', 'binghai'),
    ]);

    expect(
      index.search('binghai', types: 'Movie').map((item) => item.id),
      <String>['title', 'pinyin'],
    );
  });
}
