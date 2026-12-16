import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

import 'app.dart';
import 'core/di/injection.dart';
import 'core/local/hive_boxes.dart';
import 'store_shots/seed_demo.dart';

/// Entry point used only to capture App Store / Play Store screenshots.
///
/// Not referenced by any release build — `flutter build` targets `lib/main.dart`
/// unless `-t` says otherwise — so nothing here ships.
///
/// It exists because the real launch path cannot produce a usable screenshot on
/// a simulator: chat needs the 2.6 GB on-device model, which no simulator has,
/// so every chat screen would show the "preparing" bar; a fresh install starts
/// in onboarding; and the debug banner sits over the top-right corner.
///
/// Build once, then drive each capture by writing `shot_config.json` into the
/// app's documents directory and relaunching — no rebuild per language or
/// screen:
/// ```
/// flutter build ios --simulator --debug -t lib/main_store_shots.dart
/// echo '{"lang":"ja","screen":"words"}' > "$(xcrun simctl get_app_container \
///   <dev> com.dime.tomotomo data)/Documents/shot_config.json"
/// ```
/// A plain file rather than shared_preferences: `simctl spawn … defaults write`
/// lands in the simulator's own preferences directory, not the app container, so
/// the app never saw it. See `tool/store_shots.sh`.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Hive.initFlutter();
  await openAllBoxes();
  setupInjection();

  final config = await _readConfig();
  final lang = config['lang'] as String? ?? 'ko';
  final screen = config['screen'] as String? ?? 'friends';
  appLanguageCode = lang;
  // Google Play captures are taken on the iOS simulator too (there is no
  // emulator in the toolchain), drawn as Android draws them: Material back
  // arrows, Android wording ("phone voices"), Android scrolling.
  if (config['platform'] == 'android') {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  }

  // The script wipes the container between languages, so an empty store means
  // this language has not been seeded yet.
  final seeded = Hive.box(HiveBoxes.settings).get('shot_seeded_lang');
  if (seeded != lang) {
    await seedDemoContent(lang);
    await Hive.box(HiveBoxes.settings).put('shot_seeded_lang', lang);
  }

  // No notification prompt, no model download, no ad SDK: each would put
  // something over the screen that does not belong in a store listing.
  onDeviceModelManager.debugMarkReadyForScreenshots();

  runApp(
    _ShotApp(screen: screen),
  );
}

/// Reads `<documents>/shot_config.json`, or an empty map when absent.
Future<Map<String, dynamic>> _readConfig() async {
  try {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/shot_config.json');
    if (!await file.exists()) return const {};
    return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
  } catch (e) {
    debugPrint('No screenshot config: $e');
    return const {};
  }
}

/// Opens the app straight onto the screen named by the config.
class _ShotApp extends StatelessWidget {
  const _ShotApp({required this.screen});

  final String screen;

  /// `chat` opens the Chats tab; the capture script taps its single row to enter
  /// the room. Pushing the route from here would mean adding a navigator
  /// callback to the production App for a screenshot-only need, and one tap is
  /// cheaper than that.
  static const _tabs = {
    'today': 0,
    'friends': 1,
    // Conversations now live in the Friends list.
    'chats': 1,
    'chat': 1,
    'words': 2,
    'settings': 3,
  };

  @override
  Widget build(BuildContext context) =>
      App(showDebugBanner: false, initialTab: _tabs[screen] ?? 0);
}
