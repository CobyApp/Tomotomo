import 'package:aichat/core/ui/paper/paper_theme.dart';
import 'package:aichat/data/on_device/on_device_ai_runtime.dart';
import 'package:aichat/data/on_device/on_device_model_manager.dart';
import 'package:aichat/domain/repositories/profile_repository.dart';
import 'package:aichat/presentation/locale/locale_notifier.dart';
import 'package:aichat/presentation/on_device/model_gate.dart';
import 'package:aichat/presentation/on_device/on_device_model_setup_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final class _StubProfiles implements ProfileRepository {
  @override
  dynamic noSuchMethod(Invocation i) => throw UnsupportedError('${i.memberName}');
}

final class _Runtime implements OnDeviceAiRuntime {
  _Runtime({this.installed = false, this.failInit = false});
  bool installed;
  bool failInit;

  @override
  Future<void> initialize() async {
    if (failInit) throw StateError('runtime');
  }

  @override
  Future<bool> isModelInstalled() async => installed;

  @override
  String? get activeBackend => null;

  @override
  dynamic noSuchMethod(Invocation i) => throw UnsupportedError('${i.memberName}');
}

/// After onboarding, the main screen used to open straight away while the
/// chat engine was still missing; now it waits for the engine.
void main() {
  // The manager reads the saved model choice on initialize.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget host(OnDeviceModelManager models) => MultiProvider(
    providers: [
      ChangeNotifierProvider<LocaleNotifier>(
        create: (_) => LocaleNotifier(_StubProfiles(), initialLanguage: 'ko'),
      ),
      ChangeNotifierProvider<OnDeviceModelManager>.value(value: models),
    ],
    child: MaterialApp(
      theme: PaperTheme.light,
      home: const ModelGate(child: Text('MAIN')),
    ),
  );

  testWidgets('a missing model holds the user on setup until it is ready', (
    tester,
  ) async {
    final models = OnDeviceModelManager(_Runtime());
    await models.initialize();
    await tester.pumpWidget(host(models));
    await tester.pump();

    expect(find.byType(OnDeviceModelSetupScreen), findsOneWidget);
    expect(find.text('MAIN'), findsNothing);

    models.debugMarkReadyForScreenshots();
    await tester.pump();
    expect(find.text('MAIN'), findsOneWidget);
  });

  testWidgets('once through, losing the model later does not pull the user back', (
    tester,
  ) async {
    final runtime = _Runtime(installed: true);
    final models = OnDeviceModelManager(runtime);
    await models.initialize();
    await tester.pumpWidget(host(models));
    await tester.pump();
    expect(find.text('MAIN'), findsOneWidget);

    runtime.installed = false;
    await models.initialize();
    await tester.pump();
    expect(find.text('MAIN'), findsOneWidget);
  });

  testWidgets('a startup runtime error does not lock out an installed model', (
    tester,
  ) async {
    // Retrying from setup wipes the files, so this must not force it.
    final models = OnDeviceModelManager(_Runtime(installed: true, failInit: true));
    await models.initialize();
    await tester.pumpWidget(host(models));
    await tester.pump();
    expect(find.text('MAIN'), findsOneWidget);
  });
}
