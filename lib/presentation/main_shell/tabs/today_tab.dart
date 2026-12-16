import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/learning/activity_log.dart';
import '../../../core/learning/review_schedule.dart';
import '../../../core/learning/starter_phrases.dart';
import '../../../core/locale/languages.dart';
import '../../../core/ui/app_tokens.dart';
import '../../../core/ui/paper/friend_avatar.dart';
import '../../../core/ui/paper/paper_tokens.dart';
import '../../../core/ui/paper/paper_widgets.dart';
import '../../../core/widgets/on_app_resumed_mixin.dart';
import '../../../domain/entities/character.dart';
import '../../../domain/entities/character_record.dart';
import '../../../domain/entities/saved_expression.dart';
import '../../../domain/repositories/ai_chat_repository.dart';
import '../../../domain/repositories/character_record_repository.dart';
import '../../../domain/repositories/chat_repository.dart';
import '../../../domain/repositories/profile_repository.dart';
import '../../../domain/repositories/saved_expression_repository.dart';
import '../../character_form/create_character_screen.dart';
import '../../chat/chat_screen.dart';
import '../../locale/l10n_context.dart';
import '../../notebook/notebook_study_screen.dart';
import '../../points/points_balance_notifier.dart';
import '../../points/points_usage_screen.dart';
import '../../../core/storage/app_image_path.dart';

/// Home: a greeting, this week's chat streak, a conversation topic for today
/// with the friend talked to most recently, and the vocabulary to review. Built
/// only from what the app already stores on the device.
class TodayTab extends StatefulWidget {
  const TodayTab({super.key, required this.onOpenVocabulary});

  /// Switches the shell to the vocabulary tab.
  final VoidCallback onOpenVocabulary;

  @override
  TodayTabState createState() => TodayTabState();
}

class TodayTabState extends State<TodayTab>
    with WidgetsBindingObserver, OnAppResumedMixin {
  static const _localUserId = 'local';

  String? _name;
  Set<String> _activeDays = const {};
  CharacterRecord? _friend;
  int _wordCount = 0;
  int _dueCount = 0;

  /// The notebook with the most words due, which the review card opens.
  String? _dueLang;
  List<SavedExpression> _dueItems = const [];
  bool _loaded = false;

  void reloadFromTabSelection() => unawaited(_load());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  @override
  void onAppResumed() => unawaited(_load());

  Future<void> _load() async {
    final profiles = context.read<ProfileRepository>();
    final characters = context.read<CharacterRecordRepository>();
    final chats = context.read<ChatRepository>();
    final words = context.read<SavedExpressionRepository>();
    try {
      final profile = await profiles.getProfile(_localUserId);
      final days = await ActivityLog.activeDays();
      final friends = await characters.getMyCharacters();
      final rooms = await chats.getRecentRooms();
      // The friend of the most recent conversation, else the first friend.
      CharacterRecord? friend;
      for (final room in rooms) {
        final match = friends.where((f) => f.id == room.roomId);
        if (match.isNotEmpty) {
          friend = match.first;
          break;
        }
      }
      friend ??= friends.isEmpty ? null : friends.first;
      final schedule = await ReviewSchedule.load();
      final now = DateTime.now();
      var count = 0;
      var due = 0;
      String? dueLang;
      var dueItems = const <SavedExpression>[];
      var mostDue = 0;
      for (final lang in kSupportedLanguages) {
        final items = await words.listForCurrentUser(notebookLang: lang);
        count += items.length;
        final langDue = items.where((e) => schedule.isDue(e.id, now)).length;
        due += langDue;
        if (langDue > mostDue) {
          mostDue = langDue;
          dueLang = lang;
          dueItems = items;
        }
      }
      if (!mounted) return;
      setState(() {
        _name = profile?.displayName?.trim();
        _activeDays = days;
        _friend = friend;
        _wordCount = count;
        _dueCount = due;
        _dueLang = dueLang;
        _dueItems = dueItems;
        _loaded = true;
      });
    } catch (e) {
      debugPrint('today_tab failed: $e');
      if (mounted) setState(() => _loaded = true);
    }
  }

  Future<void> _openChat(CharacterRecord r, {String? draft}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          character: Character.fromRecord(r),
          chatRepository: context.read<ChatRepository>(),
          aiChatRepository: context.read<AiChatRepository>(),
          initialDraft: draft,
        ),
      ),
    );
    if (mounted) unawaited(_load());
  }

  Future<void> _createFriend() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CreateCharacterScreen()),
    );
    if (created == true && mounted) unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final today = DateTime.now();
    final streak = ActivityLog.streak(_activeDays, today);
    final name = _name ?? '';
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          12,
          AppSpacing.pageH,
          AppSpacing.pageBottom,
        ),
        children: [
          // Greeting and balance share one line: the pill alone on its own
          // row left an empty strip above the greeting.
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  name.isEmpty
                      ? context.tr('todayGreetingNoName')
                      : context.tr('todayGreeting', params: {'name': name}),
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    letterSpacing: -0.5,
                    color: p.ink,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              _PointsPill(),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            context.tr('todaySubtitle'),
            style: TextStyle(fontSize: 15, height: 1.4, color: p.inkSoft),
          ),
          const SizedBox(height: 20),
          _StreakCard(activeDays: _activeDays, today: today, streak: streak),
          const SizedBox(height: AppSpacing.listGap),
          if (_loaded)
            _friend == null
                ? _NoFriendCard(onCreate: _createFriend)
                : _TopicCard(
                    friend: _friend!,
                    // Opens with today's line ready in the composer: the
                    // button said "start" on a topic, then dropped it.
                    onStart: (line) => _openChat(_friend!, draft: line),
                  ),
          const SizedBox(height: AppSpacing.listGap),
          if (_loaded)
            _WordsCard(
              count: _wordCount,
              due: _dueCount,
              // "Review them with cards": open the cards, not the list.
              onTap: _dueLang == null
                  ? widget.onOpenVocabulary
                  : () async {
                      await Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => NotebookStudyScreen(
                            items: List<SavedExpression>.of(_dueItems),
                            notebookLanguage: _dueLang!,
                          ),
                        ),
                      );
                      if (mounted) unawaited(_load());
                    },
            ),
        ],
      ),
    );
  }
}

class _PointsPill extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final balance = context.watch<PointsBalanceNotifier>().balance;
    if (balance == null) return const SizedBox(height: 32);
    // Looks like a button, so it is one: what points are for and how to get
    // more.
    return Material(
      color: p.card,
      shape: const StadiumBorder(),
      elevation: 0,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => Navigator.push<void>(
          context,
          MaterialPageRoute(builder: (_) => const PointsUsageScreen()),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: ShapeDecoration(
            shape: StadiumBorder(side: BorderSide(color: p.cardEdge)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bolt_rounded, size: 16, color: p.coralDeep),
              const SizedBox(width: 4),
              Text(
                '$balance P',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StreakCard extends StatelessWidget {
  const _StreakCard({
    required this.activeDays,
    required this.today,
    required this.streak,
  });

  final Set<String> activeDays;
  final DateTime today;
  final int streak;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    // Calendar days, not 24-hour steps, so a daylight-saving week neither
    // repeats a day nor skips one.
    final week = List.generate(
      7,
      (i) =>
          DateTime(today.year, today.month, today.day - today.weekday + 1 + i),
    );
    final weekCount = week
        .where((d) => ActivityLog.isActive(activeDays, d))
        .length;
    final loc = Localizations.localeOf(context).toString();
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  streak == 0
                      ? context.tr('todayStreakZero')
                      : context.tr('todayStreak', params: {'n': '$streak'}),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
              ),
              Text(
                context.tr('todayWeek', params: {'n': '$weekCount'}),
                style: TextStyle(fontSize: 13, color: p.inkSoft),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final d in week)
                _DayDot(
                  label: _weekdayShort(d, loc),
                  done: ActivityLog.isActive(activeDays, d),
                  isToday:
                      d.year == today.year &&
                      d.month == today.month &&
                      d.day == today.day,
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _weekdayShort(DateTime d, String loc) {
    const ko = ['월', '화', '수', '목', '금', '토', '일'];
    const ja = ['月', '火', '水', '木', '金', '土', '日'];
    const zh = ['一', '二', '三', '四', '五', '六', '日'];
    const en = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final i = d.weekday - 1;
    if (loc.startsWith('ko')) return ko[i];
    if (loc.startsWith('ja')) return ja[i];
    if (loc.startsWith('zh')) return zh[i];
    return en[i];
  }
}

class _DayDot extends StatelessWidget {
  const _DayDot({
    required this.label,
    required this.done,
    required this.isToday,
  });

  final String label;
  final bool done;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
            color: isToday ? p.ink : p.inkSoft,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? p.coralDeep : p.paperBg,
            border: isToday && !done
                ? Border.all(color: p.coralDeep, width: 1.5)
                : null,
          ),
          child: done
              ? Icon(
                  Icons.check_rounded,
                  size: 18,
                  color: paperOnAccent(context),
                )
              : null,
        ),
      ],
    );
  }
}

class _TopicCard extends StatelessWidget {
  const _TopicCard({required this.friend, required this.onStart});

  final CharacterRecord friend;
  final ValueChanged<String> onStart;

  ImageProvider? get _image {
    final url = friend.avatarUrl;
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('http')) return NetworkImage(url);
    if (url.startsWith('assets/')) return AssetImage(url);
    return FileImage(File(AppImagePath.resolve(url)));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final topic = topicForDay(DateTime.now());
    final uiLang = Localizations.localeOf(context).languageCode;
    final line = topic.lineFor(friend.language);
    final gloss = topic.glossFor(uiLang);
    final showGloss = normalizeLang(friend.language) != normalizeLang(uiLang);
    return PaperCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              FriendAvatar(name: friend.name, image: _image, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  context.tr('todayTopicLabel', params: {'name': friend.name}),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: p.inkSoft),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            line,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              height: 1.35,
              color: p.ink,
            ),
          ),
          if (showGloss) ...[
            const SizedBox(height: 4),
            Text(gloss, style: TextStyle(fontSize: 14, color: p.inkSoft)),
          ],
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: PaperButton(
              label: context.tr('todayStartChat'),
              onPressed: () => onStart(line),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoFriendCard extends StatelessWidget {
  const _NoFriendCard({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return PaperCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('todayNoFriendTitle'),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: PaperButton(
              label: context.tr('todayNoFriendCta'),
              onPressed: onCreate,
            ),
          ),
        ],
      ),
    );
  }
}

class _WordsCard extends StatelessWidget {
  const _WordsCard({
    required this.count,
    required this.due,
    required this.onTap,
  });

  final int count;
  final int due;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return PaperCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: p.tape,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.menu_book_rounded,
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFFF3A9CB)
                  : const Color(0xFFB0175F),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  count == 0
                      ? context.tr('todayWords', params: {'n': '0'})
                      : due > 0
                      ? context.tr('todayDue', params: {'n': '$due'})
                      : context.tr('todayDueNone', params: {'n': '$count'}),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  count == 0
                      ? context.tr('todayWordsEmpty')
                      : context.tr('todayWordsSub'),
                  style: TextStyle(fontSize: 13, color: p.inkSoft),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: p.inkSoft),
        ],
      ),
    );
  }
}
