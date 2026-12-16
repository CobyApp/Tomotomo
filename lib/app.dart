import 'package:flutter/material.dart';
import 'core/ui/paper/paper_loading.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'core/ads/rewarded_ad_service.dart';
import 'core/di/injection.dart';
import 'core/locale/supported_locales.dart';
import 'data/repositories/local_points_repository_impl.dart';
import 'domain/repositories/chat_repository.dart';
import 'domain/repositories/ai_chat_repository.dart';
import 'domain/repositories/profile_repository.dart';
import 'domain/repositories/character_record_repository.dart';
import 'domain/repositories/saved_expression_repository.dart';
import 'data/celebrity_persona/celebrity_persona_suggester.dart';
import 'data/on_device/on_device_model_manager.dart';
import 'presentation/main_shell/main_shell.dart';
import 'presentation/locale/locale_notifier.dart';
import 'presentation/locale/friend_language_notifier.dart';
import 'presentation/onboarding/onboarding_notifier.dart';
import 'presentation/onboarding/onboarding_screen.dart';
import 'presentation/theme/theme_notifier.dart';
import 'presentation/notebook/word_book_refresh_notifier.dart';
import 'presentation/points/points_balance_notifier.dart';
import 'domain/repositories/points_repository.dart';
import 'core/ui/app_scaffold_messenger.dart';
import 'core/ui/paper/paper_tokens.dart';
import 'core/version/update_gate.dart';
import 'data/voice/voice_pack.dart';

class App extends StatelessWidget {
  const App({super.key, this.showDebugBanner = true, this.initialTab = 0});

  /// Passed through to [MainShell]; see there.
  final int initialTab;

  /// Off only for the store-screenshot entry point, where the debug ribbon would
  /// sit across the corner of every capture. Simulator builds cannot be release
  /// builds, so the ribbon cannot be removed by build mode.
  final bool showDebugBanner;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeNotifier()),
        Provider<ChatRepository>.value(value: chatRepository),
        Provider<AiChatRepository>.value(value: aiChatRepository),
        Provider<ProfileRepository>.value(value: profileRepository),
        Provider<PointsRepository>.value(value: pointsRepository),
        Provider<LocalPointsRepositoryImpl>.value(value: localPointsRepository),
        ChangeNotifierProvider<RewardedAdService>.value(
          value: rewardedAdService,
        ),
        ChangeNotifierProvider<VoicePacks>.value(value: voicePacks),
        ChangeNotifierProvider<OnDeviceModelManager>.value(
          value: onDeviceModelManager,
        ),
        ChangeNotifierProvider(
          create: (c) {
            final n = PointsBalanceNotifier(c.read<PointsRepository>());
            pointsBalanceNotifier = n;
            return n;
          },
        ),
        ChangeNotifierProvider(
          // The language main() already read from the profile, so text shown
          // before the profile reloads (the daily-points notice) is in it.
          create: (c) => LocaleNotifier(
            c.read<ProfileRepository>(),
            initialLanguage: appLanguageCode,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) {
            final n = FriendLanguageNotifier(profileRepository);
            n.load();
            return n;
          },
        ),
        ChangeNotifierProvider(
          create: (_) {
            final n = OnboardingNotifier(
              profileRepository,
              characterRecordRepository,
            );
            n.load();
            return n;
          },
        ),
        Provider<CharacterRecordRepository>.value(
          value: characterRecordRepository,
        ),
        Provider<SavedExpressionRepository>.value(
          value: savedExpressionRepository,
        ),
        ChangeNotifierProvider(create: (_) => WordBookRefreshNotifier()),
        Provider<CelebrityPersonaSuggester>.value(
          value: celebrityPersonaSuggester,
        ),
      ],
      child: Builder(
        builder: (context) {
          return MaterialApp(
            debugShowCheckedModeBanner: showDebugBanner,
            scaffoldMessengerKey: appScaffoldMessengerKey,
            title: 'トモトモ',
            theme: context.watch<ThemeNotifier>().theme,
            darkTheme: context.watch<ThemeNotifier>().darkTheme,
            themeMode: context.watch<ThemeNotifier>().mode,
            locale: context.watch<LocaleNotifier>().locale,
            supportedLocales: kAppSupportedLocales,
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(
                  textScaler: mq.textScaler.clamp(
                    minScaleFactor: 1.0,
                    maxScaleFactor: 1.3,
                  ),
                ),
                // Tap anywhere outside a field to dismiss the keyboard, on
                // every screen. `translucent` so the tap still reaches the
                // widget underneath — buttons and list rows keep working.
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
                  // Best-effort update gate over the whole app
                  // (forced/recommended when online; passes through offline).
                  child: UpdateGate(child: child!),
                ),
              );
            },
            // The model downloads in the background (started during
            // onboarding). The app is not blocked on it: each feature that
            // needs it says so and shows the progress (chat input, X import),
            // and the setup screen lists what waits for it.
            home: Consumer<OnboardingNotifier>(
              builder: (context, onboarding, _) {
                if (onboarding.isLoading) {
                  return const _OnboardingGateLoading();
                }
                if (onboarding.onboarded == false) {
                  return const OnboardingScreen();
                }
                return MainShell(initialTab: initialTab);
              },
            ),
          );
        },
      ),
    );
  }
}

/// Brief paper-colored placeholder while the onboarding gate resolves.
class _OnboardingGateLoading extends StatelessWidget {
  const _OnboardingGateLoading();

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Scaffold(
      backgroundColor: p.paperBg,
      body: Center(child: PaperLoading(size: 9)),
    );
  }
}
