import 'package:aichat/core/learning/correction_filter.dart';
import 'package:aichat/core/learning/furigana.dart';
import 'package:aichat/core/learning/review_schedule.dart';
import 'package:aichat/data/character/characters_data.dart';
import 'package:aichat/data/repositories/ai_response_parser.dart';
import 'package:aichat/domain/entities/chat_message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('furigana', () {
    test('puts readings over explained kanji words only', () {
      final runs = rubyRuns('友達と公園に行った', [
        Vocabulary(word: '友達', reading: 'ともだち', meaning: '친구'),
        Vocabulary(word: '公園', reading: 'こうえん', meaning: '공원'),
        Vocabulary(word: 'と', reading: 'と', meaning: '~와'),
      ]);
      expect(runs, [
        (text: '友達', ruby: 'ともだち'),
        (text: 'と', ruby: null),
        (text: '公園', ruby: 'こうえん'),
        (text: 'に行った', ruby: null),
      ]);
    });

    test('the longer word wins', () {
      final runs = rubyRuns('日本語', [
        Vocabulary(word: '日本', reading: 'にほん', meaning: ''),
        Vocabulary(word: '日本語', reading: 'にほんご', meaning: ''),
      ]);
      expect(runs, [(text: '日本語', ruby: 'にほんご')]);
    });
  });

  group('correction filter', () {
    test('keeps a real rewrite of a message in the friend language', () {
      expect(
        correctionIsUseful(
          userMessage: '友達と公園に行きました',
          correction: '友達と公園に行ったよ',
          friendLanguage: 'ja',
        ),
        isTrue,
      );
    });

    test('drops a rewrite that only changes punctuation', () {
      expect(
        correctionIsUseful(
          userMessage: '映画を見たよ',
          correction: '映画を見たよ！',
          friendLanguage: 'ja',
        ),
        isFalse,
      );
    });

    test('drops a "correction" of a message in another language', () {
      expect(
        correctionIsUseful(
          userMessage: '오늘 영화 봤어',
          correction: '今日映画を見たよ',
          friendLanguage: 'ja',
        ),
        isFalse,
      );
    });
  });

  group('review schedule', () {
    final now = DateTime(2026, 12, 13, 9);

    test('a missed word comes back in ten minutes', () {
      final s = ReviewSchedule.next(null, ReviewGrade.hard, now);
      expect(s.due, now.add(const Duration(minutes: 10)));
      expect(s.intervalDays, 0);
    });

    test('"easy" starts at four days and grows', () {
      final first = ReviewSchedule.next(null, ReviewGrade.easy, now);
      expect(first.intervalDays, 4);
      final second = ReviewSchedule.next(first, ReviewGrade.easy, now);
      expect(second.intervalDays, 10);
    });

    test('"unsure" keeps the gap, at least a day', () {
      expect(ReviewSchedule.next(null, ReviewGrade.unsure, now).intervalDays, 1);
      final s = ReviewState(due: now, intervalDays: 10);
      expect(ReviewSchedule.next(s, ReviewGrade.unsure, now).intervalDays, 10);
    });

    test('a word never answered is due', () {
      final schedule = ReviewSchedule.inMemory({
        'later': ReviewState(due: now.add(const Duration(days: 2)), intervalDays: 2),
      });
      expect(schedule.isDue('new', now), isTrue);
      expect(schedule.isDue('later', now), isFalse);
    });
  });

  test('the parser reads the correction fields', () {
    final m = chatMessageFromAiJsonMap(
      {
        'content': 'いいね！',
        'correction': '行ったよ',
        'correction_note': '친구 사이엔 반말이 자연스러워요',
      },
      characters.first,
      meaningMode: VocabularyMeaningPickMode.neutral,
    );
    expect(m.correction, '行ったよ');
    expect(m.correctionNote, '친구 사이엔 반말이 자연스러워요');
    final back = ChatMessage.fromJson(m.toJson());
    expect(back.correction, '行ったよ');
  });

  test('an empty correction is no correction', () {
    final m = chatMessageFromAiJsonMap(
      {'content': 'いいね！', 'correction': '', 'correction_note': ''},
      characters.first,
      meaningMode: VocabularyMeaningPickMode.neutral,
    );
    expect(m.correction, isNull);
    expect(m.correctionNote, isNull);
  });
}
