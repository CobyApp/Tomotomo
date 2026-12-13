import 'package:aichat/core/ui/paper/paper_theme.dart';
import 'package:aichat/data/character/characters_data.dart';
import 'package:aichat/domain/entities/chat_message.dart';
import 'package:aichat/domain/repositories/profile_repository.dart';
import 'package:aichat/presentation/chat/widgets/chat_bubble.dart';
import 'package:aichat/presentation/locale/locale_notifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

final class _StubProfiles implements ProfileRepository {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

/// The learning-note button replaced a bare (i) icon that was a 34pt target
/// with no spoken label. LocaleNotifier defaults to Korean, so the Korean
/// strings are asserted here; the other locales are covered by parity tests.
void main() {
  Widget host({VoidCallback? onTap}) => ChangeNotifierProvider<LocaleNotifier>(
    create: (_) => LocaleNotifier(_StubProfiles(), initialLanguage: 'ko'),
    child: MaterialApp(
      theme: PaperTheme.light,
      home: Scaffold(
        body: ChatBubble(
          message: ChatMessage(
            content: 'カレー！',
            role: 'assistant',
            timestamp: DateTime(2026),
          ),
          character: characters.first,
          isUser: false,
          onExplanationTap: onTap,
        ),
      ),
    ),
  );

  testWidgets('note button is an icon, labelled for readers, at least 44pt', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(host(onTap: () => taps++));

    // Icon only: the label is a tooltip and the screen-reader name.
    expect(find.text('노트'), findsNothing);
    expect(find.byIcon(Icons.menu_book_rounded), findsOneWidget);
    expect(find.byTooltip('노트'), findsOneWidget);
    final button = find.bySemanticsLabel('학습 노트 열기');
    expect(button, findsOneWidget);

    final size = tester.getSize(button);
    expect(size.width, greaterThanOrEqualTo(44));
    expect(size.height, greaterThanOrEqualTo(44));

    await tester.tap(button);
    expect(taps, 1);
  });

  testWidgets('no note button without a note to open', (tester) async {
    await tester.pumpWidget(host());
    expect(find.byIcon(Icons.menu_book_rounded), findsNothing);
  });
}
