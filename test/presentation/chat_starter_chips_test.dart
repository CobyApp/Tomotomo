import 'package:aichat/core/learning/activity_log.dart';
import 'package:aichat/core/learning/starter_phrases.dart';
import 'package:aichat/core/ui/paper/paper_theme.dart';
import 'package:aichat/data/character/characters_data.dart';
import 'package:aichat/domain/repositories/profile_repository.dart';
import 'package:aichat/presentation/chat/widgets/chat_list.dart';
import 'package:aichat/presentation/locale/locale_notifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

final class _StubProfiles implements ProfileRepository {
  @override
  dynamic noSuchMethod(Invocation i) => throw UnsupportedError('${i.memberName}');
}

void main() {
  testWidgets('an empty room offers first sentences in the friend language', (
    tester,
  ) async {
    final picked = <String>[];
    final friend = characters.first;
    await tester.pumpWidget(
      ChangeNotifierProvider<LocaleNotifier>(
        create: (_) => LocaleNotifier(_StubProfiles(), initialLanguage: 'ko'),
        child: MaterialApp(
          theme: PaperTheme.light,
          home: Scaffold(
            body: ChatList(
              messages: const [],
              character: friend,
              isGenerating: false,
              scrollController: ScrollController(),
              onStarterSelected: picked.add,
            ),
          ),
        ),
      ),
    );
    final phrases = starterPhrasesFor(friend.friendLanguage);
    for (final phrase in phrases) {
      expect(find.text(phrase), findsOneWidget);
    }
    await tester.tap(find.text(phrases.first));
    expect(picked, [phrases.first]);
  });

  testWidgets('without the chat engine the empty room offers no starters', (
    tester,
  ) async {
    // There is no composer until the engine is ready, so a starter chip would
    // fill an invisible box and "type below" would point at nothing.
    final friend = characters.first;
    await tester.pumpWidget(
      ChangeNotifierProvider<LocaleNotifier>(
        create: (_) => LocaleNotifier(_StubProfiles(), initialLanguage: 'ko'),
        child: MaterialApp(
          theme: PaperTheme.light,
          home: Scaffold(
            body: ChatList(
              messages: const [],
              character: friend,
              isGenerating: false,
              scrollController: ScrollController(),
              onStarterSelected: (_) {},
              canChat: false,
            ),
          ),
        ),
      ),
    );
    for (final phrase in starterPhrasesFor(friend.friendLanguage)) {
      expect(find.text(phrase), findsNothing);
    }
    expect(find.text('대화 엔진을 다 받으면 바로 이야기할 수 있어요.'), findsOneWidget);
  });

  group('streak', () {
    final today = DateTime(2026, 12, 13);
    test('counts consecutive days ending today', () {
      expect(
        ActivityLog.streak({'2026-12-13', '2026-12-12', '2026-12-10'}, today),
        2,
      );
    });
    test('is not broken until today is over', () {
      expect(ActivityLog.streak({'2026-12-12', '2026-12-11'}, today), 2);
    });
    test('is zero after a missed day', () {
      expect(ActivityLog.streak({'2026-12-11'}, today), 0);
    });
  });
}
