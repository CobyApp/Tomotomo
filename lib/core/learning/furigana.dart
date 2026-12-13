import '../../domain/entities/chat_message.dart';

/// One run of a line: plain text, or a word with its reading set above it.
typedef RubyRun = ({String text, String? ruby});

final _kanji = RegExp(r'[一-鿿㐀-䶿々]');

/// Splits [line] into runs, attaching readings from [vocabulary] to the words
/// that contain kanji. Only words the study sheet already explains get a
/// reading, so nothing is guessed. Longer words win where two overlap.
List<RubyRun> rubyRuns(String line, List<Vocabulary> vocabulary) {
  final entries = <({String word, String reading})>[];
  for (final v in vocabulary) {
    final word = v.word.trim();
    final reading = v.reading?.trim() ?? '';
    if (word.isEmpty || reading.isEmpty || reading == word) continue;
    if (!_kanji.hasMatch(word)) continue;
    entries.add((word: word, reading: reading));
  }
  entries.sort((a, b) => b.word.length.compareTo(a.word.length));

  final runs = <RubyRun>[];
  final plain = StringBuffer();
  var i = 0;
  while (i < line.length) {
    ({String word, String reading})? hit;
    for (final e in entries) {
      if (line.startsWith(e.word, i)) {
        hit = e;
        break;
      }
    }
    if (hit == null) {
      plain.write(line[i]);
      i++;
      continue;
    }
    if (plain.isNotEmpty) {
      runs.add((text: plain.toString(), ruby: null));
      plain.clear();
    }
    runs.add((text: hit.word, ruby: hit.reading));
    i += hit.word.length;
  }
  if (plain.isNotEmpty) runs.add((text: plain.toString(), ruby: null));
  return runs;
}
