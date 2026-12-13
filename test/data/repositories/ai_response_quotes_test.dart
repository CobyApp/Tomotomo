import 'package:aichat/data/repositories/ai_response_parser.dart';
import 'package:aichat/data/repositories/ai_system_prompt_builder.dart';
import 'package:aichat/domain/entities/character.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The model copied the prompt's example and left quotes raw inside a value.
/// The whole reply then failed to parse, the fallback kept one word, and its
/// meaning was cut at the first quote: 映画 — "Means".
const _broken =
    '{"content":"えー！映画！なにが好きなの？",'
    '"full_translation":"Oh! Movies! What do you like?",'
    '"vocabulary":['
    '{"word":"映画","reading":"えいが","meaning_en":"Means "movie"; the usual everyday word."},'
    '{"word":"好き","reading":"すき","meaning_en":"Means "to like"; used for hobbies."}'
    '],"correction":"","correction_note":""}';

const _yuna = Character(
  id: 'yuna',
  friendLanguage: 'ja',
  name: 'ゆうな',
  level: 'beginner',
  description: '',
  age: 20,
  schoolYear: '',
  occupation: '',
  traits: [],
  interests: [],
  speechStyle: '',
  primaryColor: Color(0xFF000000),
  secondaryColor: Color(0xFFFFFFFF),
  hairStyle: '',
  hairColor: '',
  eyeColor: '',
  outfit: '',
  accessories: [],
  selfReference: '',
  commonPhrases: [],
  emotionalResponses: {},
  imageUrl: '',
  imagePath: '',
);

void main() {
  test('raw quotes inside values keep every word and the whole meaning', () {
    final map = extractJsonObject(_broken);
    final vocab = map['vocabulary'] as List;
    expect(vocab, hasLength(2));
    expect(
      (vocab.first as Map)['meaning_en'],
      'Means "movie"; the usual everyday word.',
    );
    expect(map['content'], 'えー！映画！なにが好きなの？');
  });

  test('valid JSON and escaped quotes are left as they are', () {
    const ok = r'{"content":"a \"b\" c","n":[1,2]}';
    expect(repairInnerQuotes(ok), ok);
    expect(extractJsonObject(ok)['content'], 'a "b" c');
  });

  test('the prompt example escapes its quotes', () {
    // A raw quote in the example is what taught the model the broken form.
    for (final prompt in [
      buildChatReplySystemPrompt(_yuna, appUiLanguageCode: 'en'),
      buildExpressionAnalysisSystemPrompt(
        character: _yuna,
        appUiLanguageCode: 'en',
      ),
    ]) {
      expect(prompt, isNot(contains('"Means "today"')));
      expect(prompt, contains(r'Means \"today\"'));
    }
  });
}
