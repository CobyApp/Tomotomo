import 'dart:async';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/learning/speaker.dart';
import '../../../core/learning/starter_phrases.dart';
import '../../../../core/ui/paper/paper_tokens.dart';
import '../../../../core/ui/paper/friend_avatar.dart';
import '../../../../core/ui/paper/paper_widgets.dart';
import '../../../../domain/entities/character.dart';
import '../../../../domain/entities/chat_message.dart' show ChatMessage;
import '../../locale/l10n_context.dart';
import '../chat_expression_sheet.dart';
import '../chat_message_report.dart';
import 'chat_bubble.dart';

class ChatList extends StatefulWidget {
  final List<ChatMessage> messages;
  final Character character;
  final bool isGenerating;
  final ScrollController scrollController;
  final String? chatRoomId;

  /// Puts a suggested first sentence into the composer. When null, the empty
  /// room shows no suggestions.
  final ValueChanged<String>? onStarterSelected;

  /// False while the chat engine isn't ready: there is no composer then, so
  /// the empty room says so instead of "type below", and offers no starters.
  final bool canChat;

  const ChatList({
    super.key,
    required this.messages,
    required this.character,
    required this.isGenerating,
    required this.scrollController,
    this.chatRoomId,
    this.onStarterSelected,
    this.canChat = true,
  });

  @override
  State<ChatList> createState() => _ChatListState();
}

class _ChatListState extends State<ChatList> {
  bool _isFromCurrentUser(ChatMessage message) {
    // Single local user: user messages are role 'user'.
    return message.role == 'user';
  }

  @override
  Widget build(BuildContext context) {
    if (widget.messages.isEmpty && !widget.isGenerating) {
      return _EmptyChat(
        character: widget.character,
        canChat: widget.canChat,
        onStarterSelected: widget.canChat ? widget.onStarterSelected : null,
      );
    }
    return ListView.builder(
      controller: widget.scrollController,
      padding: const EdgeInsets.symmetric(vertical: 16),
      itemCount: widget.messages.length + (widget.isGenerating ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == widget.messages.length) {
          return _entrance(_buildLoadingIndicator());
        }
        final message = widget.messages[index];
        final isUser = _isFromCurrentUser(message);
        final showExpression = message.role != 'user';
        // A real reply carries its study sheet; the canned error bubble does
        // not, and reading that aloud in the friend's voice would be odd.
        final isReply =
            !isUser &&
            ((message.lineTranslation?.trim().isNotEmpty ?? false) ||
                (message.vocabulary?.isNotEmpty ?? false));
        // The friend's reply carries the suggestion for the message before it.
        final next = index + 1 < widget.messages.length
            ? widget.messages[index + 1]
            : null;
        final fix = isUser && next != null && next.role != 'user'
            ? next.correction
            : null;
        return _entrance(
          ChatBubble(
            message: message,
            character: widget.character,
            isUser: isUser,
            onListen: isReply
                ? () => Speaker.instance.speak(
                    message.content,
                    widget.character.friendLanguage,
                    friendId: widget.character.id,
                  )
                : null,
            correction: fix,
            correctionNote: fix == null ? null : next!.correctionNote,
            onExplanationTap: showExpression
                ? () => showChatExpressionSheet(
                    context,
                    message: message,
                    character: widget.character,
                    chatRoomId: widget.chatRoomId,
                  )
                : null,
            // Reporting is for the friend's messages. This was wired for every
            // bubble, so long-pressing your own text opened a report draft
            // containing what you had just written.
            onLongPressReport: isUser
                ? null
                : () => confirmAndReportChatMessage(
                    context,
                    message: message,
                    character: widget.character,
                  ),
          ),
        );
      },
    );
  }

  /// Springy pop-in for each row: newly inserted bubbles fade + rise + scale
  /// with a gentle overshoot; reused rows (already on screen) stay put.
  Widget _entrance(Widget child) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutBack,
      builder: (context, t, child) {
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 14),
            child: Transform.scale(
              scale: 0.9 + 0.1 * t,
              alignment: Alignment.bottomCenter,
              child: child,
            ),
          ),
        );
      },
      child: child,
    );
  }

  Widget _buildLoadingIndicator() {
    final p = context.paper;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FriendAvatar(
            name: widget.character.name,
            image: widget.character.hasAvatar
                ? widget.character.imageProvider
                : null,
            size: 32,
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: p.card,
                    borderRadius: BorderRadius.circular(PaperRadii.card),
                    boxShadow: paperCardShadow(context),
                  ),
                  child: _TypingDots(color: p.coralDeep),
                ),
                const SlowReplyHint(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Friendly placeholder shown before the first message so the chat room never
/// opens to a blank void — the friend's avatar plus a short prompt.
class _EmptyChat extends StatelessWidget {
  const _EmptyChat({
    required this.character,
    required this.canChat,
    this.onStarterSelected,
  });

  final Character character;
  final bool canChat;
  final ValueChanged<String>? onStarterSelected;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    // Scrolls: with the keyboard up on a small phone the avatar, text and
    // starters did not fit.
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FriendAvatar(
              name: character.name,
              image: character.hasAvatar ? character.imageProvider : null,
              size: 80,
            ),
            const SizedBox(height: 20),
            Text(
              context.tr('chatEmptyTitle'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
            // "Type a message below" only repeated the input's placeholder;
            // the line is kept for what the user cannot see: the engine.
            if (!canChat) ...[
              const SizedBox(height: 8),
              Text(
                context.tr('chatEmptyWaitingEngine'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, height: 1.45, color: p.inkSoft),
              ),
            ],
            if (onStarterSelected != null) ...[
              const SizedBox(height: 28),
              Text(
                context.tr('chatStarterTitle'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: p.inkSoft,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final phrase in starterPhrasesFor(
                    character.friendLanguage,
                  ))
                    _StarterChip(
                      label: phrase,
                      onTap: () => onStarterSelected!(phrase),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StarterChip extends StatelessWidget {
  const _StarterChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Material(
      color: p.card,
      shape: StadiumBorder(side: BorderSide(color: p.cardEdge, width: 1.5)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: p.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A line under the typing dots once a reply is taking a while. The first
/// reply after launch loads the 2.6 GB engine into memory, which can take tens
/// of seconds on an older phone; three dots alone looked frozen.
class SlowReplyHint extends StatefulWidget {
  const SlowReplyHint({super.key});

  static const delay = Duration(seconds: 8);

  @override
  State<SlowReplyHint> createState() => _SlowReplyHintState();
}

class _SlowReplyHintState extends State<SlowReplyHint> {
  Timer? _timer;
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(SlowReplyHint.delay, () {
      if (mounted) setState(() => _show = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      alignment: Alignment.topLeft,
      child: !_show
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 8, left: 4, right: 8),
              child: Text(
                context.tr('chatSlowReply'),
                style: TextStyle(
                  color: context.paper.inkSoft,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
            ),
    );
  }
}

/// Repeating “typing…” dots while waiting for the assistant reply.
class _TypingDots extends StatefulWidget {
  final Color color;

  const _TypingDots({required this.color});

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value * 2 * math.pi;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              _dot(i, t),
            ],
          ],
        );
      },
    );
  }

  Widget _dot(int index, double t) {
    // Staggered sine wave so dots pulse in sequence (typing rhythm).
    final phase = t + index * 0.85;
    final wave = (math.sin(phase) + 1) * 0.5;
    final opacity = 0.2 + wave * 0.65;
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(
        color: widget.color.withValues(alpha: opacity.clamp(0.15, 1.0)),
        shape: BoxShape.circle,
      ),
    );
  }
}
