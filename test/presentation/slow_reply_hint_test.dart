import 'package:aichat/core/ui/paper/paper_theme.dart';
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
  testWidgets('a slow reply explains itself after a few seconds', (
    tester,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<LocaleNotifier>(
        create: (_) => LocaleNotifier(_StubProfiles(), initialLanguage: 'ko'),
        child: MaterialApp(
          theme: PaperTheme.light,
          home: const Scaffold(body: SlowReplyHint()),
        ),
      ),
    );
    final hint = find.textContaining('답장을 준비하고 있어요');
    // A normal reply arrives before this, so nothing shows at first.
    expect(hint, findsNothing);
    await tester.pump(SlowReplyHint.delay);
    await tester.pump(const Duration(milliseconds: 250));
    expect(hint, findsOneWidget);
  });
}
