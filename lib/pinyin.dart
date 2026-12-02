class PinyinLexicon {
  PinyinLexicon(String tsv) {
    for (final line in tsv.split('\n')) {
      final fields = line.split('\t');
      if (fields.length > 1) _words[fields.first] = fields.skip(1).toList();
    }
    _keys = _words.keys.toList()..sort();
  }

  final _words = <String, List<String>>{};
  late final List<String> _keys;

  List<String> candidates(String input, {int limit = 12}) {
    if (input.isEmpty || limit <= 0) return const [];
    final result = <String>{...?_words[input]};
    if (result.length >= limit) return result.take(limit).toList();
    var low = 0;
    var high = _keys.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (_keys[mid].compareTo(input) < 0) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    for (var i = low; i < _keys.length && _keys[i].startsWith(input); i++) {
      if (_keys[i] != input) result.add(_words[_keys[i]]!.first);
      if (result.length >= limit) break;
    }
    return result.take(limit).toList();
  }
}
