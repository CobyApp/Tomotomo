import 'package:aichat/domain/repositories/profile_repository.dart';
import 'package:aichat/presentation/locale/l10n_context.dart';
import 'package:aichat/presentation/locale/locale_notifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

final class _StubProfiles implements ProfileRepository {
  @override
  dynamic noSuchMethod(Invocation i) => throw UnsupportedError('${i.memberName}');
}

/// Tap handlers title their confirm dialogs with `context.tr`. A listening
/// lookup outside a build tripped provider's assertion, so the report and
/// delete dialogs never opened in debug builds.
void main() {
  testWidgets('context.tr works from a tap handler', (tester) async {
    String? fromTap;
    await tester.pumpWidget(
      ChangeNotifierProvider<LocaleNotifier>(
        create: (_) => LocaleNotifier(_StubProfiles()),
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => fromTap = context.tr('confirm'),
              child: Text(context.tr('close')),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(TextButton));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(fromTap, isNotNull);
    expect(fromTap, isNotEmpty);
  });
}
