import 'package:aichat/core/ui/paper/paper_theme.dart';
import 'package:aichat/data/on_device/on_device_ai_runtime.dart';
import 'package:aichat/data/on_device/on_device_model_manager.dart';
import 'package:aichat/domain/repositories/profile_repository.dart';
import 'package:aichat/presentation/locale/locale_notifier.dart';
import 'package:aichat/presentation/onboarding/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

final class _StubProfiles implements ProfileRepository {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

final class _StubRuntime implements OnDeviceAiRuntime {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

/// The name step's keyboard used to stay up after paging on, covering the
/// next step. LocaleNotifier defaults to Korean, so Korean strings are
/// used to find things.
void main() {
  Widget host() {
    // Ready up front, so the screen's bootstrap never starts a download.
    final models = OnDeviceModelManager(_StubRuntime())
      ..debugMarkReadyForScreenshots();
    return MultiProvider(
      providers: [
        Provider<ProfileRepository>.value(value: _StubProfiles()),
        ChangeNotifierProvider<LocaleNotifier>(
          create: (_) => LocaleNotifier(_StubProfiles(), initialLanguage: 'ko'),
        ),
        ChangeNotifierProvider<OnDeviceModelManager>.value(value: models),
      ],
      child: MaterialApp(
        theme: PaperTheme.light,
        home: const OnboardingScreen(),
      ),
    );
  }

  // The backdrop deco animates forever, so settle by time, not pumpAndSettle.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> goToNameStep(WidgetTester tester) async {
    await tester.pumpWidget(host());
    await settle(tester);
    await tester.tap(find.text('시작하기'));
    await settle(tester);
    // The name step focuses its field on arrival.
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(find.byType(TextField), '코비');
    await settle(tester);
  }

  testWidgets('Next closes the keyboard before the friend page', (
    tester,
  ) async {
    await goToNameStep(tester);

    await tester.tap(find.text('다음'));
    await settle(tester);

    expect(find.text('첫 친구를 소개할게요'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('the keyboard action on the name moves to the next page', (
    tester,
  ) async {
    await goToNameStep(tester);

    await tester.testTextInput.receiveAction(TextInputAction.next);
    await settle(tester);

    expect(find.text('첫 친구를 소개할게요'), findsOneWidget);
  });

  testWidgets('the name step cannot be skipped, by button or by swipe', (
    tester,
  ) async {
    await tester.pumpWidget(host());
    await settle(tester);
    await tester.tap(find.text('시작하기'));
    await settle(tester);

    await tester.tap(find.text('다음'));
    await settle(tester);
    await tester.fling(find.byType(PageView), const Offset(-400, 0), 2000);
    await settle(tester);

    expect(find.text('뭐라고 불러 드릴까요?'), findsOneWidget);
    expect(find.text('첫 친구를 소개할게요'), findsNothing);
  });

  testWidgets('back returns to the previous step', (tester) async {
    await goToNameStep(tester);
    await tester.tap(find.text('다음'));
    await settle(tester);

    await tester.tap(find.byTooltip('뒤로'));
    await settle(tester);

    expect(find.text('뭐라고 불러 드릴까요?'), findsOneWidget);
    // What was typed is still there.
    expect(find.widgetWithText(TextField, '코비'), findsOneWidget);
  });

  testWidgets('the first friend\'s tagline is in the friend\'s language', (
    tester,
  ) async {
    // The friend's language is picked on the friend step itself; the
    // example friend's line follows it.
    await goToNameStep(tester);
    await tester.tap(find.text('다음'));
    await settle(tester);
    expect(find.text('日本語でおしゃべりしながら一緒に学ぼう！'), findsOneWidget);

    // The language chips sit below the friend card.
    await tester.scrollUntilVisible(
      find.text('한국어'),
      200,
      scrollable: find
          .ancestor(
            of: find.text('첫 친구를 소개할게요'),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('한국어'));
    await settle(tester);
    expect(find.text('실무 한국어, 차분히 도와줄게요'), findsOneWidget);
    expect(find.text('대화 시작하기'), findsOneWidget);
  });

  test('the pre-selected study language is not the one the user speaks', () {
    expect(defaultStudyLanguage('ko'), 'ja');
    expect(defaultStudyLanguage('en'), 'ja');
    expect(defaultStudyLanguage('zh'), 'ja');
    expect(defaultStudyLanguage('ja'), 'ko');
  });
}
