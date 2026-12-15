import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/ui/paper/paper_status_views.dart';
import '../../core/ui/paper/paper_tokens.dart';
import '../../core/ui/paper/paper_theme.dart';
import '../../core/ui/paper/friend_avatar.dart';
import '../../core/ui/paper/paper_dialog.dart';
import '../../core/ui/paper/paper_bottom_sheet.dart';
import '../../core/ui/paper/paper_widgets.dart';
import '../../domain/entities/character.dart';
import '../../domain/repositories/character_record_repository.dart';
import '../../domain/repositories/chat_repository.dart';
import '../character_form/edit_character_screen.dart';
import '../../domain/repositories/ai_chat_repository.dart';
import '../../data/chat_background/chat_background.dart';
import '../../data/chat_background/chat_background_presets.dart';
import '../../data/chat_background/chat_background_store.dart';
import '../../data/on_device/on_device_model_manager.dart';
import '../../domain/on_device/on_device_model_snapshot.dart';
import '../on_device/on_device_model_setup_screen.dart';
import '../locale/l10n_context.dart';
import '../locale/locale_notifier.dart';
import '../points/points_topup_prompt.dart';
import 'friend_voice_screen.dart';
import 'chat_message_report.dart';
import 'chat_background_picker.dart';
import 'chat_viewmodel.dart';
import 'widgets/chat_list.dart';
import 'widgets/chat_input.dart';

class ChatScreen extends StatefulWidget {
  final Character character;
  final ChatRepository chatRepository;
  final AiChatRepository aiChatRepository;

  /// A sentence to put in the composer on open (Today's topic), unsent so the
  /// learner can read and adjust it first.
  final String? initialDraft;

  const ChatScreen({
    super.key,
    required this.character,
    required this.chatRepository,
    required this.aiChatRepository,
    this.initialDraft,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late AnimationController _controller;
  final ScrollController _scrollController = ScrollController();
  late final ChatViewModel _viewModel;
  late final ChatBackgroundStore _bgStore;
  late ChatBackground _background;

  @override
  void initState() {
    super.initState();
    _bgStore = context.read<ChatBackgroundStore>();
    _background = _bgStore.get(widget.character.id);
    _viewModel = ChatViewModel(
      character: widget.character,
      chatRepository: widget.chatRepository,
      aiChatRepository: widget.aiChatRepository,
      onInsufficientPoints: _onInsufficientPoints,
      appUiLanguageCode: context.read<LocaleNotifier>().languageCode,
    );
    final draft = widget.initialDraft?.trim() ?? '';
    if (draft.isNotEmpty) {
      _viewModel.messageController.value = TextEditingValue(
        text: draft,
        selection: TextSelection.collapsed(offset: draft.length),
      );
    }
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    )..forward();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 100), _scrollToBottom);
    });
    WidgetsBinding.instance.addObserver(this);
  }

  void _onInsufficientPoints() {
    if (!mounted) return;
    unawaited(showPointsTopUpPrompt(context));
  }

  @override
  void didChangeMetrics() {
    if (mounted) _scrollToBottom();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed && mounted) {
      _viewModel.onAppResumedSync();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<ChatViewModel>.value(
      value: _viewModel,
      child: Consumer<ChatViewModel>(
        builder: (context, viewModel, child) {
          return _ChatScreenContent(
            character: widget.character,
            scrollController: _scrollController,
            chatRoomId: viewModel.chatRoomId,
            background: _background,
            onReportRoom: (ctx) => confirmAndReportChatRoom(
              ctx,
              character: widget.character,
              chatRoomId: viewModel.chatRoomId,
            ),
            onLeaveRoom: (ctx) => _confirmLeaveRoom(ctx, viewModel),
            onOpenBackground: _openBackgroundPicker,
            onEditFriend: _editFriend,
            onMessageCountChanged: _onMessageCountChanged,
          );
        },
      ),
    );
  }

  /// Edit this friend from the chat, which used to need a long-press on the
  /// Friends list. A saved change reopens the room with the new name and
  /// photo.
  Future<void> _editFriend(BuildContext context) async {
    final repo = context.read<CharacterRecordRepository>();
    final record = await repo.getCharacter(widget.character.id);
    if (record == null || !context.mounted) return;
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EditCharacterScreen(record: record)),
    );
    if (updated != true || !mounted) return;
    final fresh = await repo.getCharacter(widget.character.id);
    if (fresh == null || !mounted) return;
    await Navigator.pushReplacement(
      this.context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          character: Character.fromRecord(fresh),
          chatRepository: widget.chatRepository,
          aiChatRepository: widget.aiChatRepository,
        ),
      ),
    );
  }

  Future<void> _openBackgroundPicker(BuildContext context) async {
    final result = await openChatBackgroundPicker(
      context,
      characterId: widget.character.id,
      current: _background,
      store: _bgStore,
    );
    if (result != null && mounted) {
      setState(() => _background = result);
    }
  }

  Future<void> _confirmLeaveRoom(
    BuildContext context,
    ChatViewModel viewModel,
  ) async {
    final name = widget.character.name;
    final ok = await showPaperConfirm(
      context,
      title: context.tr('chatsDeleteTitle'),
      message: context.tr('chatsDeleteBodyCharacter', params: {'name': name}),
      confirmLabel: context.tr('confirm'),
      // The Chats tab's identical dialog passes this; the entry point with the
      // softest wording and a logout arrow was the one that looked least
      // dangerous, even though it deletes the whole conversation.
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await viewModel.leaveRoom();
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr('chatsRoomDeleted'))));
      Navigator.of(context).pop();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('chatsRoomDeleteFailed'))),
      );
    }
  }

  /// Retries a few times while the list is still attaching, then gives up.
  ///
  /// This used to reschedule itself unconditionally with no `mounted` check. An
  /// empty room renders a Center, not a scrollable, so `hasClients` was never
  /// true and the 10 Hz retry ran for the life of the process — and a new chain
  /// started on every rebuild. Opening a friend's chat, looking, and backing out
  /// leaked a timer every time.
  int _lastMessageCount = -1;

  /// Scrolls to the newest message only when the conversation actually grew.
  void _onMessageCountChanged(int count) {
    if (count == _lastMessageCount) return;
    _lastMessageCount = count;
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  void _scrollToBottom({int attemptsLeft = 10}) {
    if (!mounted) return;
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
      return;
    }
    if (attemptsLeft <= 0) return;
    Future.delayed(
      const Duration(milliseconds: 100),
      () => _scrollToBottom(attemptsLeft: attemptsLeft - 1),
    );
  }

  @override
  void dispose() {
    _viewModel.dispose();
    _controller.dispose();
    _scrollController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

class _ChatScreenContent extends StatelessWidget {
  final Character character;
  final ScrollController scrollController;
  final String? chatRoomId;
  final ChatBackground background;

  /// Lets the stateful parent decide whether the list grew — this widget has no
  /// state of its own, and scrolling on every rebuild yanked a user reading
  /// history down to the newest message.
  final void Function(int count) onMessageCountChanged;
  final Future<void> Function(BuildContext context) onReportRoom;
  final Future<void> Function(BuildContext context) onLeaveRoom;
  final Future<void> Function(BuildContext context) onOpenBackground;

  const _ChatScreenContent({
    required this.character,
    required this.scrollController,
    required this.chatRoomId,
    required this.background,
    required this.onReportRoom,
    required this.onLeaveRoom,
    required this.onOpenBackground,
    required this.onEditFriend,
    required this.onMessageCountChanged,
  });

  final Future<void> Function(BuildContext context) onEditFriend;

  /// Chat options as a reliable bottom sheet (background / report / leave).
  Future<void> _showChatOptions(BuildContext context) async {
    final action = await showPaperSheet<String>(
      context,
      builder: (sheetCtx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PaperSheetAction(
            icon: Icons.edit_outlined,
            label: sheetCtx.tr('chatMenuEditFriend'),
            onTap: () => Navigator.of(sheetCtx).pop('edit'),
          ),
          PaperSheetAction(
            icon: Icons.record_voice_over_outlined,
            label: sheetCtx.tr('chatMenuVoice'),
            onTap: () => Navigator.of(sheetCtx).pop('voice'),
          ),
          PaperSheetAction(
            icon: Icons.wallpaper_rounded,
            label: sheetCtx.tr('chatMenuBackground'),
            onTap: () => Navigator.of(sheetCtx).pop('background'),
          ),
          PaperSheetAction(
            icon: Icons.flag_outlined,
            label: sheetCtx.tr('chatMenuReport'),
            onTap: () => Navigator.of(sheetCtx).pop('report'),
          ),
          PaperSheetAction(
            // Not a logout arrow: this deletes the conversation.
            icon: Icons.delete_outline_rounded,
            label: sheetCtx.tr('chatMenuLeave'),
            destructive: true,
            onTap: () => Navigator.of(sheetCtx).pop('leave'),
          ),
        ],
      ),
    );
    if (action == null || !context.mounted) return;
    switch (action) {
      case 'edit':
        await onEditFriend(context);
      case 'voice':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => FriendVoiceScreen(character: character),
          ),
        );
      case 'background':
        await onOpenBackground(context);
      case 'report':
        await onReportRoom(context);
      case 'leave':
        await onLeaveRoom(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paper;

    return buildChatBackground(
      context,
      background,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shadowColor: Colors.transparent,
          toolbarHeight: 64,
          shape: Border(bottom: BorderSide(color: p.cardEdge)),
          centerTitle: false,
          foregroundColor: p.ink,
          leading: IconButton(
            tooltip: context.tr('back'),
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: p.ink,
              size: 20,
            ),
            onPressed: () => Navigator.pop(context),
          ),
          title: Row(
            children: [
              FriendAvatar(
                name: character.name,
                image: character.hasAvatar ? character.imageProvider : null,
                size: 40,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  character.name,
                  style: cuteDisplay(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                    language: character.friendLanguage,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          actions: [
            // Plain IconButton + bottom-sheet menu — a corner PopupMenuButton is
            // unreliable to hit; this always opens.
            IconButton(
              tooltip: context.tr('chatMoreMenuTooltip'),
              icon: Icon(Icons.more_horiz_rounded, color: p.ink),
              onPressed: () => _showChatOptions(context),
            ),
          ],
        ),
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: Column(
            children: [
              Expanded(
                child: Consumer<ChatViewModel>(
                  builder: (context, viewModel, child) {
                    // Only when the conversation actually grew. Scrolling on every
                    // notify yanked a user who was reading history down to the
                    // newest message on any state change — including each keyboard
                    // movement, via didChangeMetrics.
                    onMessageCountChanged(viewModel.messages.length);
                    // Distinguish "could not read the history" from "no messages
                    // yet". Chat was the one surface with neither a loading nor an
                    // error state, so a failed read told a long-time user to say
                    // hi for the first time.
                    if (viewModel.loadFailed && viewModel.messages.isEmpty) {
                      return PaperErrorBody(
                        message: context.tr('commonLoadFailed'),
                        onRetry: viewModel.retryLoad,
                        retryLabel: context.tr('retry'),
                      );
                    }
                    return ChatList(
                      messages: viewModel.messages,
                      character: character,
                      canChat: context.select<OnDeviceModelManager, bool>(
                        (m) => m.isReady,
                      ),
                      isGenerating: viewModel.isGenerating,
                      scrollController: scrollController,
                      chatRoomId: chatRoomId,
                      // Fills the composer rather than sending, so the learner
                      // can read and adjust the sentence first.
                      onStarterSelected: (phrase) {
                        final c = viewModel.messageController;
                        c.value = TextEditingValue(
                          text: phrase,
                          selection: TextSelection.collapsed(
                            offset: phrase.length,
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              Consumer<OnDeviceModelManager>(
                builder: (context, manager, _) {
                  // Until the on-device model is ready, replace the input with
                  // a friendly "preparing" bar so chat never silently fails.
                  if (!manager.isReady) {
                    // The retry notice normally lives inside ChatInput, which
                    // this bar replaces — so keep the explanation for the room's
                    // silence visible here too, minus an action that cannot work
                    // until the model is loaded.
                    return Selector<ChatViewModel, bool>(
                      selector: (_, vm) => vm.awaitingRetry,
                      builder: (context, awaitingRetry, _) => Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (awaitingRetry)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: ChatRetryNotice(),
                            ),
                          _ModelGateBar(snapshot: manager.snapshot),
                        ],
                      ),
                    );
                  }
                  return Consumer<ChatViewModel>(
                    builder: (context, viewModel, child) {
                      return ChatInput(
                        controller: viewModel.messageController,
                        onSend: () {
                          if (viewModel.messageController.text
                              .trim()
                              .isNotEmpty) {
                            viewModel.sendMessage();
                          }
                        },
                        isGenerating: viewModel.isGenerating,
                        character: character,
                        canSendMessage: !viewModel.isGenerating,
                        // The registry is in memory, so a termination during the
                        // multi-second inference loses the reply. The room then
                        // showed the learner's message followed by silence, with
                        // nothing to tap.
                        showRetry: viewModel.awaitingRetry,
                        onRetry: viewModel.retryLastMessage,
                      );
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown in place of the chat input while the on-device model is downloading
/// or missing, so the user knows chat will unlock shortly.
class _ModelGateBar extends StatelessWidget {
  const _ModelGateBar({required this.snapshot});

  final OnDeviceModelSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final downloading =
        snapshot.phase == OnDeviceModelPhase.downloading ||
        snapshot.phase == OnDeviceModelPhase.finalizing;
    final pct = (snapshot.progress.clamp(0.0, 1.0) * 100).round();
    final checking = snapshot.phase == OnDeviceModelPhase.checking;
    // `checking` is the install probe at cold start — a second or two during
    // which the model may well be present. Telling the user to go download it,
    // with the same wording as a genuinely missing model, sent people to Settings
    // to re-download 2.6 GB they already had.
    final label = downloading
        ? context.tr('chatModelPreparing', params: {'progress': '$pct'})
        : snapshot.phase == OnDeviceModelPhase.checking
        ? context.tr('chatModelChecking')
        : context.tr('chatModelNotReady');

    // The card colour runs under the home indicator too: SafeArea inside a
    // plain box left a strip of page background below the bar.
    final bar = ColoredBox(
      color: p.card,
      child: SafeArea(
        top: false,
        child: InkWell(
          // Downloading or checking: nothing to do yet, so not a button.
          onTap: downloading || checking
              ? null
              : () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => const OnDeviceModelSetupScreen(),
                  ),
                ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: p.card,
              border: Border(top: BorderSide(color: p.cardEdge)),
            ),
            child: Row(
              children: [
                // The bar above and the percentage say it is downloading;
                // a spinner beside them was a third way of saying it.
                if (!downloading && !checking) ...[
                  Icon(Icons.download_rounded, size: 18, color: p.coralDeep),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: p.inkSoft,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                ),
                if (!downloading && !checking)
                  Icon(Icons.chevron_right_rounded, color: p.inkSoft),
              ],
            ),
          ),
        ),
      ),
    );
    if (!downloading) return bar;
    // While it downloads, the same moving bar the main screen shows. Stretched:
    // a Column centres its children by default, so the bar shrank to its fill
    // and 64% looked like a full, centred line with no track.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaperProgressBar(
          value: snapshot.phase == OnDeviceModelPhase.finalizing
              ? null
              : snapshot.progress.clamp(0.0, 1.0),
          height: 3,
        ),
        bar,
      ],
    );
  }
}
