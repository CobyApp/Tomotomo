import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/report/report_outbox.dart';
import '../../core/home_widget/notebook_home_widget_sync.dart';
import '../../core/notifications/local_notifications.dart';
import '../../domain/entities/character.dart';
import '../../domain/repositories/ai_chat_repository.dart';
import '../../domain/repositories/character_record_repository.dart';
import '../../domain/repositories/chat_repository.dart';
import '../chat/chat_screen.dart';
import '../../core/platform/ios_post_layout_frames.dart';
import '../../domain/repositories/saved_expression_repository.dart';
import '../../core/ui/paper/paper_nav_bar.dart';
import '../../core/ui/paper/paper_scaffold.dart';
import '../../domain/repositories/profile_repository.dart';
import '../points/points_balance_notifier.dart';
import '../locale/friend_language_notifier.dart';
import '../locale/l10n_context.dart';
import '../locale/locale_notifier.dart';
import 'tabs/characters_tab.dart';
import 'tabs/today_tab.dart';
import 'tabs/settings_tab.dart';
import '../notebook/word_book_screen.dart';
import '../on_device/model_download_banner.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key, this.initialTab = 0});

  /// Which tab to open on. Used by the store-screenshot entry point so a capture
  /// run needs no simulated taps; the app always starts on Friends otherwise.
  final int initialTab;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  late int _index = widget.initialTab;
  static const String _localUserId = 'local';
  final GlobalKey<WordBookScreenState> _wordBookKey =
      GlobalKey<WordBookScreenState>();
  final GlobalKey<CharactersTabState> _charactersTabKey =
      GlobalKey<CharactersTabState>();
  final GlobalKey<TodayTabState> _todayTabKey = GlobalKey<TodayTabState>();
  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    LocalNotifications.openedFriend.addListener(_openNotifiedChat);
    _pages = [
      TodayTab(key: _todayTabKey, onOpenVocabulary: () => _onNavSelect(2)),
      CharactersTab(key: _charactersTabKey),
      WordBookScreen(key: _wordBookKey),
      const SettingsTab(),
    ];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(() async {
        await waitIosPostLayoutFrames(frames: 2);
        if (!mounted) return;
        unawaited(_ensureProfile());
        // Reports made offline, or on a build without a report form.
        unawaited(ReportOutbox().flush());
        if (!mounted) return;
        // A tap that launched the app, or one made before this screen existed.
        await LocalNotifications.listenForTaps();
        _openNotifiedChat();
        if (!mounted) return;
        _locale = context.read<LocaleNotifier>()..addListener(_onLocale);
        _shownLanguage = _locale!.languageCode;
        _syncHomeWidget();
      }());
    });
  }

  LocaleNotifier? _locale;
  String? _shownLanguage;

  /// The home widget's text is pushed from here, so it would stay in the old
  /// language after a change — from Settings or from the phone itself.
  void _onLocale() {
    final lang = _locale?.languageCode;
    if (lang == null || lang == _shownLanguage) return;
    _shownLanguage = lang;
    _syncHomeWidget();
  }

  void _syncHomeWidget() {
    if (!mounted) return;
    final repo = context.read<SavedExpressionRepository>();
    final appLang = context.read<LocaleNotifier>().languageCode;
    final friendLang = context.read<FriendLanguageNotifier>().resolve(appLang);
    syncNotebookToHomeWidget(
      repo,
      defaultLangIfUnset: friendLang,
    ).catchError((_) {});
  }

  @override
  void dispose() {
    _locale?.removeListener(_onLocale);
    WidgetsBinding.instance.removeObserver(this);
    LocalNotifications.openedFriend.removeListener(_openNotifiedChat);
    super.dispose();
  }

  Future<void> _ensureProfile() async {
    if (!mounted) return;
    try {
      final repo = context.read<ProfileRepository>();
      // Local profile is created with defaults if absent.
      await repo.getProfile(_localUserId);
      if (!mounted) return;
      await _claimDailyPoints();
      if (!mounted) return;
      context.read<LocaleNotifier>().loadFromProfile(_localUserId);
    } catch (_) {}
  }

  /// A new day while the app sat in the background: hand out that day's free
  /// points without needing a restart. (Today reloads itself on resume.)
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_claimDailyPoints());
    }
  }

  /// Loads the wallet, which grants the day's free points once per day, and
  /// says so when it did.
  Future<void> _claimDailyPoints() async {
    try {
      final points = context.read<PointsBalanceNotifier>();
      await points.loadInitial();
      if (!mounted) return;
      // Say why the balance went up. A silent increase reads as a bug, and this
      // is the one top-up that needs neither an ad nor a network.
      if (points.lastDailyGrant > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.trRead(
                'pointsDailyFree',
                params: {'points': '${points.lastDailyGrant}'},
              ),
            ),
          ),
        );
      }
    } catch (_) {}
  }

  /// Opens the chat of the friend whose reply notification was tapped, on top
  /// of the main screen (closing whatever was open, another chat included).
  Future<void> _openNotifiedChat() async {
    final id = LocalNotifications.openedFriend.value;
    if (id == null || !mounted) return;
    LocalNotifications.openedFriend.value = null;
    final records = context.read<CharacterRecordRepository>();
    final chats = context.read<ChatRepository>();
    final ai = context.read<AiChatRepository>();
    final record = await records.getCharacter(id);
    // The friend was deleted since: there is no chat to open.
    if (record == null || !mounted) return;
    final navigator = Navigator.of(context);
    navigator.popUntil((route) => route.isFirst);
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => ChatScreen(
            character: Character.fromRecord(record),
            chatRepository: chats,
            aiChatRepository: ai,
          ),
        ),
      ),
    );
  }

  void _onNavSelect(int i) {
    setState(() => _index = i);
    if (i == 0) _todayTabKey.currentState?.reloadFromTabSelection();
    if (i == 1) _charactersTabKey.currentState?.reloadFromTabSelection();
    if (i == 2) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _wordBookKey.currentState?.reloadWhenTabSelected();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // One continuous gradient behind every tab (tabs render transparent via
    // showBackground:false) so there's no seam where the nav floats.
    return PaperBackground(
      child: Scaffold(
        extendBody: false,
        backgroundColor: Colors.transparent,
        body: Padding(
          padding: EdgeInsets.zero,
          child: IndexedStack(index: _index, children: _pages),
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ModelDownloadBanner(),
            PaperNavBar(
              currentIndex: _index,
              onSelect: _onNavSelect,
              items: [
                NavItemData(
                  icon: Icons.wb_sunny_outlined,
                  selectedIcon: Icons.wb_sunny_rounded,
                  label: context.tr('tabToday'),
                ),
                NavItemData(
                  glyph: NavGlyph.friends,
                  label: context.tr('tabCharacters'),
                ),
                NavItemData(
                  glyph: NavGlyph.vocab,
                  label: context.tr('tabNotebook'),
                ),
                NavItemData(
                  glyph: NavGlyph.settings,
                  label: context.tr('tabSettings'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
