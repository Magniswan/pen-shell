import 'dart:io';
import '../lib/pinyin.dart';

void main(List<String> args) {
  final lexicon = PinyinLexicon(File(args.single).readAsStringSync());
  for (final entry in {
    'nihao': '你好',
    'zhongguo': '中国',
    'shurufa': '输入法',
  }.entries) {
    if (!lexicon.candidates(entry.key).contains(entry.value)) {
      throw StateError('Missing candidate for ${entry.key}');
    }
  }
  if (lexicon.candidates('niha').isEmpty ||
      lexicon.candidates('xxxxxxxx').isNotEmpty ||
      lexicon.candidates('').isNotEmpty ||
      lexicon.candidates('ni', limit: 3).length != 3) {
    throw StateError('Unexpected prefix or candidate limit behavior');
  }
  print('Pinyin full spelling, prefix, limit and empty results passed');
}
