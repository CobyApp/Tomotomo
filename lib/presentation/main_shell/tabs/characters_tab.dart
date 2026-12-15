import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/learning/speaker.dart';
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
import '../../../core/storage/app_image_path.dart';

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
    return FileImage(File(AppImagePath.resolve(url)));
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
      // One way to add a friend: a small labelled pill in the header, so the
      // list is only friends.
      actions: (_loading || _error != null || friends.isEmpty)
          ? null
          : [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _AddFriendPill(onTap: _openCreateCharacter),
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
          : friends.isEmpty
          // Centred, like the word book's empty state, with the one way to
          // add a friend right under the text.
          ? Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.pageH,
                  vertical: AppSpacing.pageTop,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PaperEmptyState(
                      icon: Icons.person_add_alt_1_rounded,
                      title: context.tr('charactersEmptyTitle'),
                      subtitle: context.tr('charactersEmptyHint'),
                    ),
                    const SizedBox(height: 16),
                    PaperButton(
                      label: context.tr('friendsNew'),
                      icon: Icons.add_rounded,
                      expand: false,
                      onPressed: _openCreateCharacter,
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageH,
                AppSpacing.pageTop,
                AppSpacing.pageH,
                AppSpacing.pageBottom,
              ),
              children: [
                for (final r in friends) ...[
                  _friendCard(r),
                  const SizedBox(height: AppSpacing.listGap),
                ],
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

  /// Messenger-style relative time for the row.
  String _timeLabel(DateTime? t) {
    if (t == null) return '';
    final loc = Localizations.localeOf(context).toString();
    final now = DateTime.now();
    final d = t.toLocal();
    final diffDays = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(d.year, d.month, d.day)).inDays;
    if (diffDays == 0) return DateFormat.Hm(loc).format(d);
    if (diffDays == 1) return context.tr('chatsTimeYesterday');
    if (diffDays < 7) return DateFormat.E(loc).format(d);
    if (d.year == now.year) return DateFormat.Md(loc).format(d);
    return DateFormat.yMd(loc).format(d);
  }

  /// One friend as a card: a big avatar, their one-line intro, and tags for
  /// language, level and how recently you talked.
  Widget _friendCard(CharacterRecord r) {
    final p = context.paper;
    final room = _rooms[r.id];
    final time = _timeLabel(room?.lastMessageAt);
    final hasChat = (room?.lastMessageContent?.trim() ?? '').isNotEmpty;
    final typing = ChatGenerationRegistry.instance.isGenerating(r.id);
    final tagline = r.tagline?.trim() ?? '';
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(
          label: context.tr('friendsActions', params: {'name': r.name}),
        ): () =>
            _showFriendActions(r),
      },
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(PaperRadii.card),
          boxShadow: paperCardShadow(context),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(PaperRadii.card),
            onTap: () => _pushChatWithRecord(r),
            onLongPress: () => _showFriendActions(r),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FriendAvatar(
                    name: r.name,
                    image: _avatarImage(r.avatarUrl),
                    size: 68,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                r.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style:
                                    AppTextStyles.listTitle(
                                      context,
                                      language: r.language,
                                    ).copyWith(
                                      color: p.ink,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                            if (time.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Text(
                                time,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: p.inkSoft,
                                ),
                              ),
                            ],
                          ],
                        ),
                        // The friend's own intro, in their language and font.
                        if (tagline.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            tagline,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: bodyFontFamily(r.language),
                              fontSize: 14,
                              height: 1.45,
                              color: p.inkSoft,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _Tag(
                              icon: Icons.translate_rounded,
                              label: languageEndonym(r.language),
                            ),
                            _Tag(
                              icon: Icons.signal_cellular_alt_rounded,
                              label: _levelLabel(r.level),
                            ),
                            if (typing)
                              _Tag(
                                label: context.tr('chatsTyping'),
                                accent: true,
                              )
                            else if (!hasChat)
                              _Tag(
                                icon: Icons.waving_hand_rounded,
                                label: context.tr('friendsTagNew'),
                                accent: true,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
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
      // And the voice picked for them.
      await Speaker.instance.friendVoices?.remove(r.id);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr('charactersDeleted'))));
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

/// A small info tag on a friend card.
class _Tag extends StatelessWidget {
  const _Tag({required this.label, this.icon, this.accent = false});

  final String label;
  final IconData? icon;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final fg = accent ? p.coralDeep : p.ink.withValues(alpha: 0.75);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: accent ? p.stampBlue : p.cardEdge.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact "+ Add" pill in the header for making another friend.
class _AddFriendPill extends StatelessWidget {
  const _AddFriendPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Semantics(
      button: true,
      label: context.tr('friendsNew'),
      excludeSemantics: true,
      child: Tooltip(
        message: context.tr('friendsNew'),
        excludeFromSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: kMinTapTarget),
            child: Center(
              widthFactor: 1,
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 7, 14, 7),
                decoration: BoxDecoration(
                  color: p.stampBlue,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, size: 18, color: p.coralDeep),
                    const SizedBox(width: 4),
                    Text(
                      context.tr('friendsAdd'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: p.coralDeep,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
