// Renders every screen with the app's real fonts and demo content, for
// reviewing the UI. Skipped unless UI_SHOTS names an output folder:
//
//   UI_SHOTS=/tmp/shots flutter test test/ui_shots
//
// Not a golden test: nothing is compared, the images are only written.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aichat/app.dart';
import 'package:aichat/core/di/injection.dart';
import 'package:aichat/core/local/hive_boxes.dart';
import 'package:aichat/data/on_device/on_device_ai_runtime.dart';
import 'package:aichat/data/on_device/on_device_model_config.dart';
import 'package:aichat/domain/entities/character.dart';
import 'package:aichat/presentation/character_form/create_character_screen.dart';
import 'package:aichat/presentation/character_form/edit_character_screen.dart';
import 'package:aichat/presentation/chat/chat_screen.dart';
import 'package:aichat/presentation/chat/friend_voice_screen.dart';
import 'package:aichat/presentation/notebook/notebook_study_screen.dart';
import 'package:aichat/presentation/on_device/on_device_model_setup_screen.dart';
import 'package:aichat/presentation/onboarding/onboarding_screen.dart';
import 'package:aichat/presentation/points/points_usage_screen.dart';
import 'package:aichat/presentation/settings/appearance_settings_screen.dart';
import 'package:aichat/presentation/settings/language_settings_screen.dart';
import 'package:aichat/presentation/settings/profile_edit_screen.dart';
import 'package:aichat/presentation/settings/voice_settings_screen.dart';
import 'package:aichat/presentation/main_shell/main_shell.dart';
import 'package:aichat/store_shots/seed_demo.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _out = Platform.environment['UI_SHOTS'];

final class _Runtime implements OnDeviceAiRuntime {
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> isModelInstalled() async => true;
  @override
  Future<void> installModel({
    OnDeviceModelOption? option,
    required void Function(double progress) onProgress,
    void Function()? onVerifying,
  }) async {}
  @override
  void cancelInstall() {}
  @override
  Future<void> resetDownloadState() async {}
  @override
  Future<void> deleteModel() async {}
  @override
  Future<bool> isOptionInstalled(OnDeviceModelOption option) async => true;
  @override
  Future<bool> activateInstalled() async => true;
  @override
  Future<void> deleteOption(OnDeviceModelOption option) async {}
  @override
  Future<String> generateText({
    required String systemInstruction,
    required String prompt,
    double temperature = 0.2,
    int maxTokens = 4096,
  }) async => '';
  @override
  String? get activeBackend => 'cpu';
  @override
  Future<void> dispose() async {}
}

Future<void> _loadFonts() async {
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      loader.addFont(
        Future.value(ByteData.sublistView(File(f).readAsBytesSync())),
      );
    }
    await loader.load();
  }

  const pre = 'assets/fonts/Pretendard';
  await family('Pretendard', [
    '$pre-Regular.otf',
    '$pre-Medium.otf',
    '$pre-SemiBold.otf',
    '$pre-Bold.otf',
  ]);
  await family('CuteKo', ['assets/fonts/DoHyeon-Regular.ttf']);
  const jp = 'assets/fonts/MPLUSRounded1c';
  await family('CuteJp', ['$jp-Medium.ttf', '$jp-Bold.ttf']);
  // The platform default (Japanese body text, kanji, unset families).
  await family('Roboto', [
    '/System/Library/Fonts/Supplemental/Arial Unicode.ttf',
  ]);
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
  final icons = File(
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) await family('MaterialIcons', [icons.path]);
}

void main() {
  testWidgets('render every screen', skip: _out == null, (tester) async {
    final out = Directory(_out!)..createSync(recursive: true);
    final tmp = Directory.systemTemp.createTempSync('ui_shots');
    SharedPreferences.setMockInitialValues({
      if (Platform.environment['UI_DARK'] != null) 'app_theme_mode': 'dark',
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => tmp.path,
        );
    // iPhone 17 Pro, at 2x to keep the files small.
    tester.view.physicalSize = const Size(804, 1748);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    late Character lead;
    await tester.runAsync(() async {
      await _loadFonts();
      Hive.init(tmp.path);
      await openAllBoxes();
      setupInjection(aiRuntime: _Runtime());
      appLanguageCode = 'ko';
      final records = await characterRecordRepository.getMyCharacters();
      // UI_EMPTY: a fresh install, to see the empty states.
      if (records.isEmpty && Platform.environment['UI_EMPTY'] == null) {
        await seedDemoContent('ko');
      }
      final all = await characterRecordRepository.getMyCharacters();
      if (all.isNotEmpty) lead = Character.fromRecord(all.first);
    });
    onDeviceModelManager.debugMarkReadyForScreenshots();

    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> shot(String name) async {
      await settle();
      final view = tester.binding.renderViews.first;
      final layer = view.debugLayer! as OffsetLayer;
      final bytes = await tester.runAsync(() async {
        // The root layer is already in physical pixels.
        final image = await layer.toImage(
          Offset.zero & tester.view.physicalSize,
        );
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        return data!.buffer.asUint8List();
      });
      File('${out.path}/$name.png').writeAsBytesSync(bytes!);
    }

    NavigatorState nav() =>
        tester.state<NavigatorState>(find.byType(Navigator).first);

    /// The rest of a long screen: scrolls its main list to the end.
    Future<void> scrolledShot(String name) async {
      final lists = find.byType(Scrollable);
      if (lists.evaluate().isEmpty) return;
      await tester.drag(lists.first, const Offset(0, -3000));
      await shot(name);
    }

    Future<void> open(
      String name,
      Widget screen, {
      bool scrolled = false,
      Future<void> Function()? extra,
    }) async {
      nav().push(MaterialPageRoute<void>(builder: (_) => screen));
      await shot(name);
      if (scrolled) await scrolledShot('${name}_end');
      if (extra != null) await extra();
      // Close any sheet first, then the screen.
      nav().popUntil((r) => r.isFirst);
      await settle();
    }

    await tester.pumpWidget(const App(showDebugBanner: false));
    await shot('00_start');

    for (final (i, name) in ['today', 'friends', 'words', 'settings'].indexed) {
      await tester.pumpWidget(
        App(key: ValueKey(name), showDebugBanner: false, initialTab: i),
      );
      await shot('1${i}_tab_$name');
      if (name == 'settings') await scrolledShot('1${i}_tab_${name}_end');
    }
    if (Platform.environment['UI_EMPTY'] != null) {
      await open('22_create_friend', const CreateCharacterScreen());
      await open('50_onboarding', const OnboardingScreen());
      return;
    }

    await open(
      '20_chat',
      ChatScreen(
        character: lead,
        chatRepository: chatRepository,
        aiChatRepository: aiChatRepository,
      ),
      extra: () async {
        await tester.tap(find.byIcon(Icons.more_horiz_rounded).first);
        await shot('20_chat_menu');
        nav().pop();
        await settle();
        final book = find.byIcon(Icons.menu_book_rounded);
        if (book.evaluate().isNotEmpty) {
          await tester.tap(book.first);
          await shot('20_chat_words');
        }
      },
    );
    await open('21_friend_voice', FriendVoiceScreen(character: lead));
    await open('22_create_friend', const CreateCharacterScreen());
    final records = await tester.runAsync(
      () => characterRecordRepository.getMyCharacters(),
    );
    await open(
      '23_edit_friend',
      EditCharacterScreen(record: records!.first),
      scrolled: true,
    );
    await open(
      '30_voice_settings',
      const VoiceSettingsScreen(),
      scrolled: true,
    );
    await open('31_appearance', const AppearanceSettingsScreen());
    await open('32_language', const LanguageSettingsScreen());
    await open('33_profile_edit', const ProfileEditScreen());
    await open('34_model_setup', const OnDeviceModelSetupScreen());
    await open('35_points', const PointsUsageScreen());
    final words = await tester.runAsync(
      () => savedExpressionRepository.listForCurrentUser(
        notebookLang: lead.friendLanguage,
      ),
    );
    if (words != null && words.isNotEmpty) {
      await open(
        '40_study',
        NotebookStudyScreen(
          items: words,
          notebookLanguage: words.first.notebookLang,
        ),
      );
    }
    await open(
      '50_onboarding',
      const OnboardingScreen(),
      extra: () async {
        await tester.tap(find.text('시작하기'));
        await shot('51_onboarding_name');
        await tester.enterText(find.byType(TextField).first, '도영');
        await tester.tap(find.text('다음'));
        await shot('52_onboarding_friend');
        await scrolledShot('52_onboarding_friend_end');
      },
    );
    // Not used: keeps the import for MainShell-only runs.
    expect(MainShell, isNotNull);
  });
}
