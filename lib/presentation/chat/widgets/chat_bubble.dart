import 'package:flutter/material.dart';

import '../../../core/learning/speaker.dart';
import '../../../core/ui/app_tokens.dart';
import '../../../core/ui/paper/paper_tokens.dart';
import '../../../core/ui/paper/paper_widgets.dart';
import '../../../core/ui/paper/friend_avatar.dart';
import '../../../domain/entities/character.dart';
import '../../../domain/entities/chat_message.dart';
import '../../locale/l10n_context.dart';

class ChatBubble extends StatelessWidget {
  final ChatMessage message;
  final Character character;
  final bool isUser;
  final VoidCallback? onExplanationTap;

  /// Long-press the bubble to open report confirmation (optional).
  final VoidCallback? onLongPressReport;

  /// Reads a friend message aloud. When null, no listen button is shown.
  final VoidCallback? onListen;

  /// A more natural way to say the learner's own message, shown under it.
  final String? correction;

  /// Why [correction] is better, in the learner's language.
  final String? correctionNote;

  const ChatBubble({
    super.key,
    required this.message,
    required this.character,
    required this.isUser,
    this.onExplanationTap,
    this.onLongPressReport,
    this.onListen,
    this.correction,
    this.correctionNote,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    // My messages get a solid coral fill; tutor messages sit on a cream card.
    final userTextColor = paperOnAccent(context);
    final botTextColor = p.ink;

    final bubbleRadius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(isUser ? 18 : 6),
      bottomRight: Radius.circular(isUser ? 6 : 18),
    );

    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        mainAxisAlignment: isUser
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isUser) ...[
            FriendAvatar(
              name: character.name,
              image: character.hasAvatar ? character.imageProvider : null,
              size: 36,
            ),
            const SizedBox(width: 10),
          ],
          if (isUser && onExplanationTap != null) ...[
            _NoteButton(onTap: onExplanationTap!),
            const SizedBox(width: 2),
          ],
          Flexible(
            child: GestureDetector(
              onLongPress: onLongPressReport,
              behavior: HitTestBehavior.opaque,
              child: Container(
                decoration: BoxDecoration(
                  // My bubble is the accent colour, the friend's is the card
                  // colour with a hairline edge.
                  gradient: isUser
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [p.coralDeep, p.coralDeep],
                        )
                      : null,
                  color: isUser ? null : p.card,
                  borderRadius: bubbleRadius,
                  border: isUser ? null : Border.all(color: p.cardEdge),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Text(
                    message.content,
                    style: TextStyle(
                      fontSize: 15.5,
                      height: 1.5,
                      color: isUser ? userTextColor : botTextColor,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (!isUser && (onExplanationTap != null || onListen != null)) ...[
            const SizedBox(width: 2),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (onListen != null) _ListenButton(onTap: onListen!),
                if (onExplanationTap != null)
                  _NoteButton(onTap: onExplanationTap!),
              ],
            ),
          ],
        ],
      ),
    );
    final fix = correction?.trim() ?? '';
    if (!isUser || fix.isEmpty) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        row,
        _CorrectionCard(
          natural: fix,
          note: correctionNote?.trim(),
          language: character.friendLanguage,
        ),
      ],
    );
  }
}

/// "More natural" suggestion under the learner's own message. Gentle by
/// design: it offers a better phrasing instead of marking an error.
class _CorrectionCard extends StatelessWidget {
  const _CorrectionCard({
    required this.natural,
    required this.note,
    required this.language,
  });

  final String natural;
  final String? note;
  final String language;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? const Color(0xFFF3A9CB) : const Color(0xFFB0175F);
    return Padding(
      padding: const EdgeInsets.fromLTRB(56, 0, 16, 6),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        decoration: BoxDecoration(
          color: p.tape,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('chatCorrectionLabel'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    natural,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.45,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                  if (note != null && note!.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      note!,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: p.inkSoft,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: context.tr('chatListen'),
              onPressed: () => Speaker.instance.speak(natural, language),
              icon: Icon(Icons.volume_up_rounded, size: 20, color: accent),
            ),
          ],
        ),
      ),
    );
  }
}

/// Reads the friend's message aloud.
class _ListenButton extends StatelessWidget {
  const _ListenButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _BubblePill(
      icon: Icons.volume_up_rounded,
      label: context.tr('chatListen'),
      semanticsLabel: context.tr('chatListenA11y'),
      onTap: onTap,
    );
  }
}

/// Opens the learning note (translation + vocabulary) for one message.
///
/// A small sticker pill — ink border, hard offset shadow — with a book glyph
/// and a "Note" label, so it says what it opens; the bare (i) it replaces
/// read as "info" and was a 34pt target. The visible pill stays compact, but
/// the transparent padding around it makes the whole hit area 44 by 44.
class _NoteButton extends StatelessWidget {
  const _NoteButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _BubblePill(
      icon: Icons.menu_book_rounded,
      label: context.tr('chatNoteButton'),
      semanticsLabel: context.tr('chatNoteButtonA11y'),
      onTap: onTap,
    );
  }
}

/// Compact pill beside a bubble, padded to a 44 by 44 hit area.
class _BubblePill extends StatelessWidget {
  const _BubblePill({
    required this.icon,
    required this.label,
    required this.semanticsLabel,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String semanticsLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Semantics(
      button: true,
      label: semanticsLabel,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: kMinTapTarget,
            minHeight: kMinTapTarget,
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 7, 9),
              child: Container(
                padding: const EdgeInsets.fromLTRB(7, 4, 9, 4),
                decoration: BoxDecoration(
                  color: p.card,
                  borderRadius: BorderRadius.circular(PaperRadii.pill),
                  border: Border.all(color: p.cardEdge, width: 1.5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 14,
                      color: p.coralDeep,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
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
