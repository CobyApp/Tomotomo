import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/locale/languages.dart';
import '../../../core/widgets/on_app_resumed_mixin.dart';
import '../../../data/chat_background/chat_background_store.dart';
import '../../../domain/entities/character.dart';
import '../../../domain/entities/character_record.dart';
import '../../../domain/entities/chat_room_summary.dart';
import '../../../domain/repositories/chat_repository.dart';
import '../../../domain/repositories/ai_chat_repository.dart';
import '../../../domain/repositories/character_record_repository.dart';
import '../../../core/ui/ui.dart';
import '../../../core/ui/paper/paper_theme.dart';
import '../../../core/ui/paper/paper_tokens.dart';
import '../../../core/ui/paper/paper_widgets.dart';
import '../../../core/ui/paper/friend_avatar.dart';
import '../../../core/ui/paper/paper_bottom_sheet.dart';
import '../../../core/ui/paper/paper_dialog.dart';
import '../../../core/ui/paper/paper_scaffold.dart';
import '../../../core/ui/paper/paper_status_views.dart';
import '../../chat/chat_generation_registry.dart';
import '../../chat/chat_screen.dart';
import '../../character_form/create_character_screen.dart';
import '../../character_form/edit_character_screen.dart';
import '../../locale/l10n_context.dart';

/// Friends and their conversations in one messenger-style list: each row shows
/// the friend with the last message and its time, most recent chat first.
/// (Chats used to be a tab of their own that listed the same people again.)
class CharactersTab extends StatefulWidget {
  const CharactersTab({super.key});

  @override
  CharactersTabState createState() => CharactersTabState();
}

class CharactersTabState extends State<CharactersTab>
    with WidgetsBindingObserver, OnAppResumedMixin {
  /// Called when the bottom nav selects the Friends tab.
  void reloadFromTabSelection() {
    unawaited(_load(silent: true));
  }

  List<CharacterRecord> _myCharacters = [];
  Map<String, ChatRoomSummary> _rooms = {};
  bool _loading = true;
  String? _error;

  /// A reply finishing while the learner is elsewhere lands on disk without a
  /// reload; this keeps the row's preview current.
  int _seenCompletions = ChatGenerationRegistry.instance.completions;

  @override
  void initState() {
    super.initState();
    ChatGenerationRegistry.instance.addListener(_onGenerationChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _load();
    });
  }

  @override
  void dispose() {
    ChatGenerationRegistry.instance.removeListener(_onGenerationChanged);
    super.dispose();
  }

  void _onGenerationChanged() {
    if (!mounted) return;
    final registry = ChatGenerationRegistry.instance;
    if (registry.completions != _seenCompletions) {
      _seenCompletions = registry.completions;
      unawaited(_load(silent: true));
    } else {
      setState(() {});
    }
  }

  @override
  void onAppResumed() => unawaited(_load(silent: true));

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final repo = context.read<CharacterRecordRepository>();
      final chats = context.read<ChatRepository>();
      final my = await repo.getMyCharacters();
      final rooms = await chats.getRecentRooms();
      if (!mounted) return;
      setState(() {
        _myCharacters = my;
        _rooms = {for (final r in rooms) r.roomId: r};
        _loading = false;
        _error = null;
      });
    } catch (e) {
      debugPrint('characters_tab failed: $e');
      if (!mounted) return;
      setState(() {
        if (!silent) _error = context.trRead('commonLoadFailed');
        _loading = false;
      });
    }
  }

  Future<void> _pushChatWithRecord(CharacterRecord r) async {
    final character = Character.fromRecord(r);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          character: character,
          chatRepository: context.read<ChatRepository>(),
          aiChatRepository: context.read<AiChatRepository>(),
        ),
      ),
    );
    if (mounted) unawaited(_load(silent: true));
  }

  Future<void> _openCreateCharacter() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CreateCharacterScreen()),
    );
    if (created == true) unawaited(_load());
  }

  ImageProvider? _avatarImage(String? url) {
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('http')) return NetworkImage(url);
    if (url.startsWith('assets/')) return AssetImage(url);
    return FileImage(File(url));
  }

  /// Friends with a conversation first, most recent first; the rest after, in
  /// their stored order.
  List<CharacterRecord> get _sorted {
    final list = [..._myCharacters];
    final order = {for (final e in _myCharacters.indexed) e.$2.id: e.$1};
    list.sort((a, b) {
      final ta = _rooms[a.id]?.lastMessageAt;
      final tb = _rooms[b.id]?.lastMessageAt;
      if (ta != null && tb != null) return tb.compareTo(ta);
      if (ta != null) return -1;
      if (tb != null) return 1;
      return order[a.id]!.compareTo(order[b.id]!);
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final friends = _sorted;
    return PaperScaffold(
      title: context.tr('tabCharacters'),
      showBackground: false,
      actions: (_loading || _error != null)
          ? null
          : [
              PaperRoundButton(
                icon: Icons.add_rounded,
                onPressed: _openCreateCharacter,
                tooltip: context.tr('friendsNew'),
              ),
            ],
      body: _loading
          ? const PaperLoadingBody()
          : _error != null
          ? PaperErrorBody(
              message: _error!,
              onRetry: _load,
              retryLabel: context.tr('retry'),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageH,
                AppSpacing.pageTop,
                AppSpacing.pageH,
                AppSpacing.pageBottom,
              ),
              children: [
                if (friends.isEmpty)
                  PaperEmptyState(
                    icon: Icons.person_add_alt_1_rounded,
                    title: context.tr('charactersEmptyTitle'),
                    subtitle: context.tr('charactersEmptyHint'),
                  )
                else
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: context.paper.card,
                      borderRadius: BorderRadius.circular(PaperRadii.card),
                      boxShadow: paperCardShadow(context),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(PaperRadii.card),
                      child: Column(
                        children: [
                          for (final e in friends.indexed)
                            _friendRow(e.$2, last: e.$1 == friends.length - 1),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: AppSpacing.listGap),
                _NewFriendButton(onTap: _openCreateCharacter),
              ],
            ),
    );
  }

  String _levelLabel(String level) => switch (level) {
    'beginner' => context.tr('levelBeginner'),
    'advanced' => context.tr('levelAdvanced'),
    'business' => context.tr('levelBusiness'),
    _ => context.tr('levelIntermediate'),
  };

  String _preview(CharacterRecord r) {
    if (ChatGenerationRegistry.instance.isGenerating(r.id)) {
      return context.tr('chatsTyping');
    }
    final raw = _rooms[r.id]?.lastMessageContent?.trim() ?? '';
    return raw.isEmpty ? context.tr('friendsNoChatYet') : raw;
  }

  /// Messenger-style relative time for the row.
  String _timeLabel(DateTime? t) {
    if (t == null) return '';
    final loc = Localizations.localeOf(context).toString();
    final now = DateTime.now();
    final d = t.toLocal();
    final diffDays = DateTime(now.year, now.month, now.day)
        .difference(DateTime(d.year, d.month, d.day))
        .inDays;
    if (diffDays == 0) return DateFormat.Hm(loc).format(d);
    if (diffDays == 1) return context.tr('chatsTimeYesterday');
    if (diffDays < 7) return DateFormat.E(loc).format(d);
    if (d.year == now.year) return DateFormat.Md(loc).format(d);
    return DateFormat.yMd(loc).format(d);
  }

  Widget _friendRow(CharacterRecord r, {required bool last}) {
    final p = context.paper;
    final time = _timeLabel(_rooms[r.id]?.lastMessageAt);
    final hasChat = (_rooms[r.id]?.lastMessageContent?.trim() ?? '').isNotEmpty;
    final tagline = r.tagline?.trim() ?? '';
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(
          label: context.tr('friendsActions', params: {'name': r.name}),
        ): () => _showFriendActions(r),
      },
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _pushChatWithRecord(r),
          onLongPress: () => _showFriendActions(r),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              border: last
                  ? null
                  : Border(bottom: BorderSide(color: p.cardEdge)),
            ),
            child: Row(
              children: [
                FriendAvatar(name: r.name, image: _avatarImage(r.avatarUrl)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              r.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.listTitle(
                                context,
                                language: r.language,
                              ).copyWith(
                                color: p.ink,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _LangPill(
                            '${languageEndonym(r.language)} · ${_levelLabel(r.level)}',
                          ),
                        ],
                      ),
                      // The friend's own one-liner, which the editor promises
                      // is shown in this list. It is in the friend's language,
                      // so it takes that language's font.
                      if (tagline.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          tagline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: bodyFontFamily(r.language),
                            fontSize: 13,
                            height: 1.35,
                            fontWeight: FontWeight.w500,
                            color: p.ink,
                          ),
                        ),
                      ],
                      const SizedBox(height: 3),
                      Text(
                        _preview(r),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          color: hasChat ? p.inkSoft : p.inkSoft.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
                if (time.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Text(time, style: TextStyle(fontSize: 12, color: p.inkSoft)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showFriendActions(CharacterRecord r) async {
    final choice = await showPaperSheet<String>(
      context,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PaperSheetAction(
            icon: Icons.edit_outlined,
            label: sheetContext.tr('charactersEdit'),
            onTap: () => Navigator.pop(sheetContext, 'edit'),
          ),
          PaperSheetAction(
            icon: Icons.delete_outline_rounded,
            label: sheetContext.tr('charactersDelete'),
            destructive: true,
            onTap: () => Navigator.pop(sheetContext, 'delete'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'edit') {
      final updated = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => EditCharacterScreen(record: r)),
      );
      if (updated == true) unawaited(_load());
    } else if (choice == 'delete') {
      await _deleteFriend(r);
    }
  }

  Future<void> _deleteFriend(CharacterRecord r) async {
    final confirm = await showPaperConfirm(
      context,
      title: context.tr('charactersDeleteTitle'),
      message: context.tr('charactersDeleteBody', params: {'name': r.name}),
      confirmLabel: context.tr('charactersDelete'),
      destructive: true,
    );
    if (!confirm || !mounted) return;
    try {
      final chats = context.read<ChatRepository>();
      final backgrounds = context.read<ChatBackgroundStore>();
      await context.read<CharacterRecordRepository>().deleteCharacter(r.id);
      // The conversation is keyed by the same id; leaving it behind would keep
      // an un-openable conversation around.
      await chats.deleteRoom(r.id);
      // And the room's background, whose entry would keep the picked photo
      // alive on disk.
      await backgrounds.remove(r.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('charactersDeleted'))),
      );
      unawaited(_load());
    } catch (e) {
      // The localized message only: the exception text is untranslated.
      debugPrint('Deleting a friend failed: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('charactersDeleteFailed'))),
      );
    }
  }
}

/// Neutral pill with the friend's language and level.
class _LangPill extends StatelessWidget {
  const _LangPill(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: p.stampBlue,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(fontSize: 12, color: p.ink.withValues(alpha: 0.8)),
      ),
    );
  }
}

/// Dashed-outline row at the end of the list for making another friend.
class _NewFriendButton extends StatelessWidget {
  const _NewFriendButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(PaperRadii.card),
        child: CustomPaint(
          painter: _DashedBorderPainter(color: p.cardEdge, radius: PaperRadii.card),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: p.stampBlue,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.add_rounded, color: p.coralDeep),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('friendsNew'),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: p.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.tr('friendsNewSub'),
                        style: TextStyle(fontSize: 13, color: p.inkSoft),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ),
      );
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
        d += 11;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) =>
      old.color != color || old.radius != radius;
}
