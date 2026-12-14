import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import '../../data/on_device/on_device_model_config.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../core/image/image_crop.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/locale/languages.dart';
import '../../core/ui/app_tokens.dart';
import '../../core/ui/paper/friend_avatar.dart';
import '../../core/ui/paper/paper_loading.dart';
import '../../core/ui/paper/paper_scaffold.dart';
import '../../core/ui/paper/paper_theme.dart';
import '../../core/ui/paper/paper_tokens.dart';
import '../../core/ui/paper/paper_widgets.dart';
import '../../data/character/characters_data.dart';
import '../../data/on_device/on_device_model_manager.dart';
import '../../domain/entities/character_record.dart';
import '../../domain/repositories/character_record_repository.dart';
import '../../domain/repositories/profile_repository.dart';
import '../locale/friend_language_notifier.dart';
import '../locale/l10n_context.dart';
import '../../core/network/network_kind.dart';
import '../../domain/on_device/on_device_model_snapshot.dart';
import '../on_device/model_download_banner.dart';
import '../on_device/start_model_download.dart';
import '../locale/locale_notifier.dart';
import 'onboarding_notifier.dart';
import '../../core/storage/app_image_path.dart';

/// Single local user id (no auth).
const String _localUserId = 'local';

/// First run, in four short steps: welcome → your name → the language to
/// learn → your first friend. Navigation is by the buttons only (no swiping),
/// so a step can't be skipped past its requirement, and system back steps back
/// instead of leaving the app. The chat engine downloads in the background the
/// whole time (or waits for Wi-Fi on mobile data).
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pageController = PageController();
  int _page = 0;
  late String _studyLanguage;
  bool _saving = false;

  // The learner's own name — saved to their profile so friends address them by
  // name from the very first message.
  final _myNameController = TextEditingController();
  final _myNameFocus = FocusNode();

  // First friend: a packaged example for the chosen study language. Only the
  // name, photo and level are asked here; personality and speech style come
  // from the example and can be changed later on the friend's screen.
  final _nameController = TextEditingController();
  String _tagline = '';
  String _persona = '';
  String _level = 'beginner';
  String? _avatarPath;
  String? _prefillLang;
  bool _pickingAvatar = false;

  /// True once the user renamed the friend; switching language keeps it.
  bool _userRenamedFriend = false;
  bool _applyingPrefill = false;

  /// On mobile data the chat-engine download waits for Wi-Fi instead of
  /// starting on its own (it is ~2.6 GB).
  bool _waitingForWifi = false;
  StreamSubscription<bool>? _wifiSub;

  /// Notification permission is asked once, when the user leaves the welcome
  /// step (which says the engine downloads), not on first paint.
  bool _askedNotifications = false;

  static const _welcomePage = 0;
  static const _namePage = 1;
  static const _friendPage = 3; // after the language step (2)
  static const _pageCount = 4;
  bool get _onLastPage => _page == _friendPage;

  bool get _nextBlocked => switch (_page) {
    _namePage => _myNameController.text.trim().isEmpty,
    _friendPage => _nameController.text.trim().isEmpty,
    _ => false,
  };

  @override
  void initState() {
    super.initState();
    _studyLanguage = defaultStudyLanguage(
      normalizeLang(
        WidgetsBinding.instance.platformDispatcher.locale.languageCode,
      ),
    );
    void rebuild() {
      if (mounted) setState(() {});
    }

    _myNameController.addListener(rebuild);
    _nameController.addListener(rebuild);
    _nameController.addListener(() {
      if (!_applyingPrefill) _userRenamedFriend = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_bootstrap());
    });
  }

  @override
  void dispose() {
    _wifiSub?.cancel();
    _pageController.dispose();
    _nameController.dispose();
    _myNameController.dispose();
    _myNameFocus.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    // 1) App language follows the device locale (no question asked).
    try {
      final p = await context.read<ProfileRepository>().getProfile(
        _localUserId,
      );
      if (p != null && mounted) {
        final devLang = normalizeLang(
          WidgetsBinding.instance.platformDispatcher.locale.languageCode,
        );
        await context.read<LocaleNotifier>().setAppLanguage(devLang, p);
        // Pre-fill the learner's name if a profile already has one.
        final existingName = p.displayName?.trim() ?? '';
        if (existingName.isNotEmpty && _myNameController.text.isEmpty) {
          _myNameController.text = existingName;
        }
      }
    } catch (_) {}
    // 2) Start the model download in the background while the user onboards.
    if (!mounted) return;
    final manager = context.read<OnDeviceModelManager>();
    if (manager.isReady) return;
    if (await NetworkKind.isOnMobileData()) {
      if (!mounted) return;
      setState(() => _waitingForWifi = true);
      _wifiSub = NetworkKind.unmeteredChanges().listen((unmetered) {
        if (!unmetered || !mounted) return;
        _stopWaitingForWifi();
        if (manager.snapshot.phase == OnDeviceModelPhase.notInstalled) {
          unawaited(manager.install());
        }
      });
      return;
    }
    unawaited(manager.install());
  }

  void _stopWaitingForWifi() {
    _wifiSub?.cancel();
    _wifiSub = null;
    if (mounted && _waitingForWifi) setState(() => _waitingForWifi = false);
  }

  void _maybeAskNotifications() {
    if (_askedNotifications) return;
    _askedNotifications = true;
    // Nothing to announce if the engine is already here.
    if (context.read<OnDeviceModelManager>().isReady) return;
    unawaited(
      prepareDownloadNotifications(context.read<LocaleNotifier>().languageCode),
    );
  }

  void _goTo(int page) {
    FocusScope.of(context).unfocus();
    setState(() => _page = page);
    if (page == _friendPage) _prefillFirstFriend();
    _pageController
        .animateToPage(
          page,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        )
        .then((_) {
          // Land on the name step ready to type.
          if (mounted && _page == _namePage) _myNameFocus.requestFocus();
        });
  }

  void _next() {
    if (_nextBlocked || _saving) return;
    if (_page == _welcomePage) _maybeAskNotifications();
    if (_onLastPage) {
      FocusScope.of(context).unfocus();
      unawaited(_finish());
      return;
    }
    _goTo(_page + 1);
  }

  void _back() {
    if (_page == 0 || _saving) return;
    _goTo(_page - 1);
  }

  /// Fills the first friend from the packaged example for the chosen study
  /// language. Runs on arriving at the friend step, and again if the user went
  /// back and picked another language. A name the user typed is kept.
  ///
  /// The personality memo follows the app UI language (an English-UI user must
  /// be able to read and edit it later); the tagline and speech-style phrases
  /// are in the friend's language — the tagline is the friend's own line.
  void _prefillFirstFriend() {
    final lang = _studyLanguage;
    if (_prefillLang == lang) return;
    final match = characters.where((c) => c.friendLanguage == lang);
    if (match.isEmpty) return;
    final c = match.first;
    if (!_userRenamedFriend) {
      _applyingPrefill = true;
      _nameController.text = c.name;
      _applyingPrefill = false;
    }
    setState(() {
      _tagline = AppStrings.of(lang, 'tplTagline_$lang');
      _persona = [
        context.trRead('tplPersona_$lang'),
        c.speechStyle.trim(),
      ].where((s) => s.isNotEmpty).join('\n');
      _level = c.level;
      _prefillLang = lang;
    });
  }

  /// Gallery pick → square crop → copy into the app's avatars dir.
  /// Returns the stored path, or null when cancelled/failed.
  Future<String?> _pickAndStoreAvatar() async {
    final String? cropped;
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        imageQuality: 85,
      );
      if (x == null || !mounted) return null;
      cropped = await cropImagePath(x.path, square: true);
    } catch (e) {
      // Same unguarded pick as the editor had: a denied Photos permission made
      // the tap do nothing at all.
      debugPrint('Picking an avatar failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.trRead('photoAccessFailed'))),
        );
      }
      return null;
    }
    if (cropped == null || !mounted) return null;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final avatarsDir = Directory('${dir.path}/avatars');
      if (!await avatarsDir.exists()) {
        await avatarsDir.create(recursive: true);
      }
      final ext = cropped.contains('.') ? cropped.split('.').last : 'jpg';
      final dest =
          '${avatarsDir.path}/avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';
      await File(cropped).copy(dest);
      return dest;
    } catch (_) {
      return null;
    }
  }

  Future<void> _pickFirstFriendAvatar() async {
    setState(() => _pickingAvatar = true);
    final dest = await _pickAndStoreAvatar();
    if (!mounted) return;
    setState(() {
      if (dest != null) _avatarPath = dest;
      _pickingAvatar = false;
    });
  }

  /// Set once the first friend exists, so retrying after a later failure does not
  /// create a second one. complete() used to sit in the same try as
  /// createCharacter: if it threw, the friend was already saved but the user was
  /// still on onboarding, and tapping Get Started again made a duplicate.
  bool _friendCreated = false;

  Future<void> _finish() async {
    final lang = _studyLanguage;
    final name = _nameController.text.trim();
    if (name.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      // Create the user's own first friend from the (pre-filled, editable)
      // form — no built-in seeding, no points cost on first run.
      final repo = context.read<CharacterRecordRepository>();
      final profileRepo = context.read<ProfileRepository>();
      final friendLanguage = context.read<FriendLanguageNotifier>();
      final tagline = _tagline.trim();
      final persona = _persona.trim();
      if (!_friendCreated) {
        await repo.createCharacter(
          CharacterRecord.draft(
            name: name,
            avatarUrl: _avatarPath,
            tagline: tagline.isEmpty ? null : tagline,
            speechStyle: persona.isEmpty ? null : persona,
            language: lang,
            level: _level,
          ),
        );
        _friendCreated = true;
      }
      // Remember WHICH language they chose to study. Without this the choice
      // lived only in this widget's state, so afterwards the word book opened
      // the wrong segment and new friends defaulted to a language the user
      // never picked (studyLanguageForApp guesses Japanese for en/zh UIs).
      //
      // Guarded like the profile write below: the friend is already saved at this
      // point, so letting this throw would abort before `complete()` and a second
      // tap on Finish would create a duplicate friend. A missed write here only
      // costs the fallback guess.
      try {
        await friendLanguage.setLanguage(lang);
      } catch (_) {}
      // Save the learner's own name to their profile so friends greet them by
      // name from the first message.
      final myName = _myNameController.text.trim();
      if (myName.isNotEmpty) {
        try {
          // getProfile creates+persists a default profile when absent.
          final existing = await profileRepo.getProfile(_localUserId);
          if (existing != null) {
            await profileRepo.updateProfile(
              existing.copyWith(displayName: myName),
            );
          }
        } catch (_) {}
      }
      if (!mounted) return;
      await context.read<OnboardingNotifier>().complete();
    } catch (e) {
      // The spinner stopped and the button came back with no explanation, so the
      // only reading available was "the button is broken".
      debugPrint('Finishing onboarding failed: $e');
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('onboardingFinishFailed'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // System back steps back through onboarding instead of closing the app.
      canPop: _page == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: PaperScaffold(
        title: 'トモトモ',
        useWordmark: true,
        transparentBackground: false,
        body: SafeArea(
          child: Column(
            children: [
              if (_page > 0)
                _StepHeader(
                  step: _page,
                  total: _pageCount - 1,
                  onBack: _saving ? null : _back,
                ),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  // Buttons only: swiping skipped past the name requirement.
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    const WelcomePage(),
                    _ProfilePage(
                      myNameController: _myNameController,
                      focusNode: _myNameFocus,
                      onSubmitted: _next,
                    ),
                    _StudyLanguagePage(
                      selected: _studyLanguage,
                      onSelected: (code) =>
                          setState(() => _studyLanguage = code),
                    ),
                    _FirstFriendPage(
                      nameController: _nameController,
                      tagline: _tagline,
                      level: _level,
                      onLevel: (v) => setState(() => _level = v),
                      avatarPath: _avatarPath,
                      pickingAvatar: _pickingAvatar,
                      onPickAvatar: _pickFirstFriendAvatar,
                      onClearAvatar: () => setState(() => _avatarPath = null),
                    ),
                  ],
                ),
              ),
              _DownloadStatus(
                waitingForWifi: _waitingForWifi,
                onStarted: _stopWaitingForWifi,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageH,
                  6,
                  AppSpacing.pageH,
                  16,
                ),
                child: _saving
                    ? SizedBox(
                        height: 54,
                        child: Center(child: PaperLoading(size: 9)),
                      )
                    : PaperButton(
                        label: context.tr(switch (_page) {
                          _welcomePage => 'onboardingStart',
                          _friendPage => 'onboardingStartChat',
                          _ => 'onboardingNext',
                        }),
                        icon: _onLastPage ? Icons.chat_bubble_rounded : null,
                        onPressed: _nextBlocked ? null : _next,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The study language to pre-select: not the one the user already speaks.
/// トモトモ is Japanese-first, so Japanese unless the user is Japanese.
@visibleForTesting
String defaultStudyLanguage(String appLanguage) =>
    appLanguage == 'ja' ? 'ko' : 'ja';

/// Back arrow and "1 / 3" above steps 1–3.
class _StepHeader extends StatelessWidget {
  const _StepHeader({
    required this.step,
    required this.total,
    required this.onBack,
  });

  final int step;
  final int total;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, AppSpacing.pageH, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            tooltip: context.tr('back'),
            icon: Icon(Icons.arrow_back_rounded, color: p.ink),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: step / total),
                duration: const Duration(milliseconds: 260),
                builder: (context, v, _) => LinearProgressIndicator(
                  value: v,
                  minHeight: 5,
                  color: p.coralDeep,
                  backgroundColor: p.cardEdge,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '$step / $total',
            style: TextStyle(
              color: p.inkSoft,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _DownloadStatus extends StatelessWidget {
  const _DownloadStatus({
    required this.waitingForWifi,
    required this.onStarted,
  });

  final bool waitingForWifi;
  final VoidCallback onStarted;

  @override
  Widget build(BuildContext context) {
    return Consumer<OnDeviceModelManager>(
      builder: (context, manager, _) {
        // Once a download is under way, the Wi-Fi wait is over.
        if (waitingForWifi &&
            manager.snapshot.phase != OnDeviceModelPhase.notInstalled) {
          WidgetsBinding.instance.addPostFrameCallback((_) => onStarted());
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageH,
            2,
            AppSpacing.pageH,
            8,
          ),
          child: ModelDownloadPill(
            manager: manager,
            waitingForWifi: waitingForWifi,
          ),
        );
      },
    );
  }
}

/// Step 0: what the app is, in one screen. Public so the text-scale overflow
/// test can pump it at large sizes in every language.
class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    // Scrollable, because the PageView gives this a fixed height and a Column
    // cannot shrink at large text sizes. The minimum height is the viewport so
    // the content still centres when it fits.
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 8, 28, 8),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight - 16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(26),
                    image: const DecorationImage(
                      image: AssetImage('assets/images/app_icon.png'),
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                context.tr('onboardingIntro1Title'),
                textAlign: TextAlign.center,
                style: cuteDisplay(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
              const SizedBox(height: 32),
              _Point(
                icon: Icons.forum_rounded,
                text: context.tr('onboardingPointChat'),
              ),
              _Point(
                icon: Icons.bookmark_rounded,
                text: context.tr('onboardingPointWords'),
              ),
              _Point(
                icon: Icons.lock_rounded,
                text: context.tr('onboardingPointPrivate', params: {'size': OnDeviceModelConfig.sizeGb}),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: p.stampBlue,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: p.coralDeep),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 9),
              child: Text(
                text,
                style: TextStyle(
                  color: p.ink,
                  fontSize: 15,
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A step's title and one line under it.
class _StepTitle extends StatelessWidget {
  const _StepTitle({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: cuteDisplay(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: p.ink,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: p.inkSoft, height: 1.45),
        ),
      ],
    );
  }
}

const _stepPadding = EdgeInsets.fromLTRB(
  AppSpacing.pageH,
  20,
  AppSpacing.pageH,
  AppSpacing.pageBottom,
);

/// Step 1: what friends should call the learner.
class _ProfilePage extends StatelessWidget {
  const _ProfilePage({
    required this.myNameController,
    required this.focusNode,
    required this.onSubmitted,
  });

  final TextEditingController myNameController;
  final FocusNode focusNode;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return ListView(
      padding: _stepPadding,
      children: [
        _StepTitle(
          title: context.tr('onboardingProfileTitle'),
          subtitle: context.tr('onboardingProfileSubtitle'),
        ),
        const SizedBox(height: 28),
        TextField(
          controller: myNameController,
          focusNode: focusNode,
          textCapitalization: TextCapitalization.words,
          // The only field: Return moves on once a name is entered.
          textInputAction: TextInputAction.next,
          onSubmitted: (_) {
            if (myNameController.text.trim().isNotEmpty) {
              onSubmitted();
            } else {
              FocusScope.of(context).unfocus();
            }
          },
          style: TextStyle(
            color: p.ink,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
          decoration: paperInputDecoration(
            context,
            hintText: context.tr('onboardingYourNameHint'),
          ),
        ),
      ],
    );
  }
}

/// Step 2: the language to learn.
class _StudyLanguagePage extends StatelessWidget {
  const _StudyLanguagePage({required this.selected, required this.onSelected});

  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: _stepPadding,
      children: [
        _StepTitle(
          title: context.tr('onboardingStudyTitle'),
          subtitle: context.tr('onboardingStudySubtitle'),
        ),
        const SizedBox(height: 22),
        for (final code in kSupportedLanguageList) ...[
          _LangCard(
            symbol: _stampSymbol(code),
            label: languageEndonym(code),
            selected: selected == code,
            onTap: () => onSelected(code),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  static String _stampSymbol(String code) => switch (code) {
    'ja' => 'あ',
    'en' => 'A',
    'zh' => '中',
    _ => '한',
  };
}

class _LangCard extends StatelessWidget {
  const _LangCard({
    required this.symbol,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String symbol;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    // Opaque light-pink tint when selected (pre-blended so it never composites
    // dark over the Material below), plus a coral border for a clear state.
    final selectedFill = p.stampBlue;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? selectedFill : p.card,
          borderRadius: BorderRadius.circular(PaperRadii.card),
          border: Border.all(
            color: selected ? p.coralDeep : Colors.transparent,
            width: 2,
          ),
          boxShadow: selected ? null : paperCardShadow(context),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? p.card : p.stampBlue,
                shape: BoxShape.circle,
              ),
              child: Text(
                symbol,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: p.coralDeep,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded, color: p.coralDeep, size: 24),
          ],
        ),
      ),
    );
  }
}

/// Step 3: meet the first friend. Name, photo and level only; the rest comes
/// from the example and is edited later on the friend's screen.
class _FirstFriendPage extends StatelessWidget {
  const _FirstFriendPage({
    required this.nameController,
    required this.tagline,
    required this.level,
    required this.onLevel,
    required this.avatarPath,
    required this.pickingAvatar,
    required this.onPickAvatar,
    required this.onClearAvatar,
  });

  final TextEditingController nameController;
  final String tagline;
  final String level;
  final ValueChanged<String> onLevel;
  final String? avatarPath;
  final bool pickingAvatar;
  final VoidCallback onPickAvatar;
  final VoidCallback onClearAvatar;

  static const _levels = [
    ('beginner', 'levelBeginner'),
    ('intermediate', 'levelIntermediate'),
    ('advanced', 'levelAdvanced'),
    ('business', 'levelBusiness'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final hasAvatar = avatarPath != null && avatarPath!.isNotEmpty;
    return ListView(
      padding: _stepPadding,
      children: [
        _StepTitle(
          title: context.tr('onboardingFriendTitle'),
          subtitle: context.tr('onboardingFriendSubtitle'),
        ),
        const SizedBox(height: 20),
        PaperCard(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
          child: Column(
            children: [
              GestureDetector(
                onTap: pickingAvatar ? null : onPickAvatar,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    SizedBox(
                      width: 96,
                      height: 96,
                      child: pickingAvatar
                          ? DecoratedBox(
                              decoration: BoxDecoration(
                                color: p.stampBlue,
                                shape: BoxShape.circle,
                              ),
                              child: const Center(child: PaperLoading(size: 8)),
                            )
                          : hasAvatar
                          ? CircleAvatar(
                              backgroundImage: FileImage(
                                File(AppImagePath.resolve(avatarPath!)),
                              ),
                            )
                          // The initial avatar the friend list will show.
                          : ValueListenableBuilder<TextEditingValue>(
                              valueListenable: nameController,
                              builder: (context, value, _) =>
                                  FriendAvatar(name: value.text, size: 96),
                            ),
                    ),
                    Positioned(
                      bottom: -2,
                      right: -2,
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: p.coralDeep,
                          border: Border.all(color: p.card, width: 2.5),
                        ),
                        child: Icon(
                          Icons.camera_alt_rounded,
                          size: 15,
                          color: paperOnAccent(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (hasAvatar)
                TextButton(
                  onPressed: onClearAvatar,
                  style: TextButton.styleFrom(foregroundColor: p.inkSoft),
                  child: Text(context.tr('characterRemoveAvatar')),
                )
              else
                const SizedBox(height: 16),
              TextField(
                controller: nameController,
                textAlign: TextAlign.center,
                textInputAction: TextInputAction.done,
                style: TextStyle(
                  color: p.ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
                decoration: paperInputDecoration(
                  context,
                  hintText: context.tr('name'),
                ),
              ),
              if (tagline.isNotEmpty) ...[
                const SizedBox(height: 12),
                // The friend's own line, in their language.
                Text(
                  tagline,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.inkSoft, fontSize: 14, height: 1.4),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 22),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
          child: Text(
            context.tr('levelSectionTitle'),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (value, key) in _levels)
              PaperChip(
                label: context.tr(key),
                selected: level == value,
                onTap: () => onLevel(value),
              ),
          ],
        ),
      ],
    );
  }
}
