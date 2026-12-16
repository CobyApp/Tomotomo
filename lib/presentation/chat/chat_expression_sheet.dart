import 'package:flutter/material.dart';
import '../../core/ui/paper/paper_loading.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/learning/furigana.dart';
import 'widgets/ruby_word.dart';
import '../../core/learning/speaker.dart';
import '../../core/locale/languages.dart';

import '../../core/ui/app_tokens.dart';
import '../../core/ui/paper/paper_theme.dart';
import '../../core/ui/paper/paper_tokens.dart';
import '../../core/ui/paper/paper_widgets.dart';
import '../../domain/entities/character.dart';
import '../../domain/entities/chat_message.dart';
import '../../domain/entities/saved_expression.dart';
import '../../domain/repositories/saved_expression_repository.dart';
import '../locale/l10n_context.dart';
import '../notebook/word_book_refresh_notifier.dart';

/// Bottom sheet: message, per-word [+] saves **that word only** (headword + gloss) to the word book.
Future<void> showChatExpressionSheet(
  BuildContext context, {
  required ChatMessage message,
  required Character character,
  String? chatRoomId,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    // Keeps the sheet below the status bar / notch from the ROOT view's safe
    // area. (Manually reading MediaQuery here doesn't work: inside a Scaffold
    // body with an AppBar, removePadding has already zeroed viewPadding.top,
    // which once put this sheet behind the notch with an unreachable X.)
    useSafeArea: true,
    // Drag-to-dismiss from the header. The body is a ListView, so a drag that
    // starts there scrolls the content and only the header (and other
    // non-scrolling chrome) pulls the sheet — no resizing/snapping, which is
    // what made the old draggable sheet feel unstable.
    enableDrag: true,
    isDismissible: true,
    barrierColor: Colors.black.withValues(alpha: 0.42),
    builder: (sheetContext) {
      final p = sheetContext.paper;

      // As tall as the note, up to nearly full: a one-line note in a
      // full-height sheet was mostly empty white.
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(sheetContext).size.height * 0.92,
        ),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: p.cardEdge),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header: title on the left, a prominent on-brand sticker close
              // (X) on the right, over a hairline divider that matches the tone.
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: p.cardEdge)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        sheetContext.tr('expressionSheetTitle'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: p.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // A quiet close, like the other sheets; the accent is
                    // kept for actions.
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: p.inkSoft),
                      tooltip: sheetContext.tr('close'),
                      onPressed: () => Navigator.of(sheetContext).pop(),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: _ExpressionSheetBody(
                  message: message,
                  character: character,
                  chatRoomId: chatRoomId,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _ExpressionSheetBody extends StatefulWidget {
  final ChatMessage message;
  final Character character;
  final String? chatRoomId;

  const _ExpressionSheetBody({
    required this.message,
    required this.character,
    required this.chatRoomId,
  });

  @override
  State<_ExpressionSheetBody> createState() => _ExpressionSheetBodyState();
}

class _ExpressionSheetBodyState extends State<_ExpressionSheetBody> {
  final Set<int> _savedWordIndices = {};
  final Set<int> _savingIndices = {};

  /// Words whose save failed. Shown on the word itself: a snackbar would sit
  /// behind this sheet, where nobody sees it.
  final Set<int> _failedIndices = {};

  static const _furiganaKey = 'note_furigana_on';
  bool _furigana = true;

  bool get _isJapanese =>
      normalizeLang(widget.character.friendLanguage) == 'ja';

  @override
  void initState() {
    super.initState();
    _markAlreadySaved();
    if (_isJapanese) {
      SharedPreferences.getInstance().then((prefs) {
        final on = prefs.getBool(_furiganaKey);
        if (on != null && mounted) setState(() => _furigana = on);
      });
    }
  }

  /// Words already in the word book show as saved, so opening the same note
  /// again doesn't offer "+" for them (and make a second card).
  Future<void> _markAlreadySaved() async {
    final vocab = widget.message.vocabulary;
    if (vocab == null || vocab.isEmpty) return;
    try {
      final saved = await context
          .read<SavedExpressionRepository>()
          .listForCurrentUser(
            notebookLang: widget.character.defaultNotebookLangForVocabSave,
          );
      final words = {for (final e in saved) e.content?.trim()};
      if (!mounted) return;
      setState(() {
        for (final (i, v) in vocab.indexed) {
          if (words.contains(v.word.trim())) _savedWordIndices.add(i);
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    Speaker.instance.stop();
    super.dispose();
  }

  Future<void> _setFurigana(bool on) async {
    setState(() => _furigana = on);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_furiganaKey, on);
  }

  void _speak(String text, {bool slow = false}) => Speaker.instance.speak(
    text,
    widget.character.friendLanguage,
    slow: slow,
    friendId: widget.character.id,
  );

  /// The message, with readings over the explained kanji words when on.
  Widget _messageText(String content, TextStyle style) {
    final vocab = _effectiveVocabulary ?? const <Vocabulary>[];
    if (!_isJapanese || !_furigana || vocab.isEmpty) {
      return Text(content, style: style);
    }
    final runs = rubyRuns(content, vocab);
    // No kanji word to annotate: keep normal line spacing.
    if (runs.every((r) => r.ruby == null)) return Text(content, style: style);
    final p = context.paper;
    final rubyStyle = TextStyle(
      fontSize: 10,
      height: 1.1,
      color: p.coralDeep,
      fontWeight: FontWeight.w600,
    );
    return Text.rich(
      TextSpan(
        style: style.copyWith(height: 2.1),
        children: [
          for (final run in runs)
            if (run.ruby == null)
              TextSpan(text: run.text)
            else
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: RubyWord(
                  text: run.text,
                  ruby: run.ruby!,
                  style: style.copyWith(height: 1.2),
                  rubyStyle: rubyStyle,
                ),
              ),
        ],
      ),
    );
  }

  Widget _pill({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool selected = false,
  }) {
    final p = context.paper;
    return Material(
      color: selected ? p.stampBlue : p.paperBg,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: p.coralDeep),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // The study sheet (translation + vocabulary) is produced in the SAME
  // generation as the reply and stored on the message — so we just read it
  // here. No on-demand fetch, no loading spinner.
  List<Vocabulary>? get _effectiveVocabulary => widget.message.vocabulary;

  String? get _effectiveLineTranslation => widget.message.lineTranslation;

  Future<void> _saveWordToNotebook(int index, Vocabulary v) async {
    if (_savedWordIndices.contains(index) || _savingIndices.contains(index)) {
      return;
    }
    final sheetContext = context;
    final repo = sheetContext.read<SavedExpressionRepository>();
    final lang = widget.character.defaultNotebookLangForVocabSave;
    setState(() {
      _savingIndices.add(index);
      _failedIndices.remove(index);
    });
    try {
      await repo.add(
        SavedExpressionDraft(
          source: 'chat',
          notebookLang: lang,
          content: v.word,
          reading: v.reading?.trim(),
          translation: v.meaning,
          roomId: widget.chatRoomId,
        ),
      );
      if (!mounted) return;
      await HapticFeedback.mediumImpact();
      setState(() {
        _savedWordIndices.add(index);
        _savingIndices.remove(index);
      });
      // No snackbar on success: it would render behind this full-height sheet
      // and pop up stale after closing. The ✓ icon + haptic is the feedback.
      if (sheetContext.mounted) {
        sheetContext.read<WordBookRefreshNotifier>().requestRefresh();
      }
    } catch (e) {
      // Localized message only. Appending the exception put untranslated text —
      // sometimes a hardcoded Korean message from a lower layer — in front of
      // every language's users, the same leak already fixed for the X import and
      // the chat error bubble.
      debugPrint('Saving a word to the notebook failed: $e');
      if (!mounted) return;
      await HapticFeedback.heavyImpact();
      setState(() {
        _savingIndices.remove(index);
        _failedIndices.add(index);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sheetContext = context;
    final message = widget.message;
    final tr = sheetContext.tr;
    final p = context.paper;

    final messageStyle = TextStyle(
      fontSize: 17,
      height: 1.5,
      color: p.ink,
      fontWeight: FontWeight.w500,
    );
    final meaningStyle = TextStyle(fontSize: 14, height: 1.42, color: p.ink);
    final sectionLabelStyle = TextStyle(
      fontSize: 13,
      height: 1.2,
      fontWeight: FontWeight.w700,
      color: p.inkSoft,
    );
    final sectionBodyStyle = TextStyle(fontSize: 15, height: 1.5, color: p.ink);
    // Body text: the theme already supplies Pretendard, so these styles used to
    // carry `isKorean ? 'Pretendard' : null` branches where BOTH arms resolved
    // to Pretendard — a null family in a fresh TextStyle loses to the inherited
    // DefaultTextStyle. Verified by resolving the rendered style.
    // Cute headword, body-font reading and gloss — the same split the word book
    // uses, so a word keeps its look after being saved. The book's comment
    // already claimed it mirrored this sheet; the sheet was the one out of step.
    final wordStyle = cuteDisplay(
      fontSize: 16,
      fontWeight: FontWeight.w700,
      color: p.ink,
      language: widget.character.friendLanguage,
    );

    final translation = _effectiveLineTranslation?.trim();
    final showTranslation = translation != null && translation.isNotEmpty;

    Widget sectionBlock(String label, String body) {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: sectionLabelStyle),
            const SizedBox(height: 6),
            _DashedRule(color: p.cardEdge),
            const SizedBox(height: 8),
            Text(body, style: sectionBodyStyle),
          ],
        ),
      );
    }

    final bottomPad = MediaQuery.paddingOf(sheetContext).bottom;
    // Fixed-height sheet: scroll only when the content overflows (no bounce
    // when it fits), so a short sheet stays perfectly still.
    return ListView(
      shrinkWrap: true,
      physics: const ClampingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.pageH,
        4,
        AppSpacing.pageH,
        28 + bottomPad,
      ),
      children: [
        PaperCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _messageText(message.content, messageStyle),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _pill(
                    icon: Icons.volume_up_rounded,
                    label: tr('noteListen'),
                    onTap: () => _speak(message.content),
                  ),
                  _pill(
                    icon: Icons.slow_motion_video_rounded,
                    label: tr('noteListenSlow'),
                    onTap: () => _speak(message.content, slow: true),
                  ),
                  if (_isJapanese)
                    Semantics(
                      toggled: _furigana,
                      child: _pill(
                        icon: _furigana
                            ? Icons.check_rounded
                            : Icons.text_fields_rounded,
                        label: tr('noteFurigana'),
                        selected: _furigana,
                        onTap: () => _setFurigana(!_furigana),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            if (showTranslation)
              sectionBlock(tr('expressionFullTranslationLabel'), translation),
            if (_effectiveVocabulary != null &&
                _effectiveVocabulary!.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(tr('expressionVocabularyLabel'), style: sectionLabelStyle),
              const SizedBox(height: 6),
              _DashedRule(color: p.cardEdge),
              const SizedBox(height: 10),
              ..._effectiveVocabulary!.asMap().entries.map((e) {
                final i = e.key;
                final vocab = e.value;
                final done = _savedWordIndices.contains(i);
                final hasReading =
                    vocab.reading != null &&
                    vocab.reading!.trim().isNotEmpty &&
                    vocab.reading!.trim() != vocab.word.trim();

                return Padding(
                  padding: EdgeInsets.only(
                    bottom: i < _effectiveVocabulary!.length - 1 ? 12 : 0,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            StampTicket(
                              child: Text.rich(
                                TextSpan(
                                  style: wordStyle,
                                  children: [
                                    TextSpan(text: vocab.word),
                                    if (hasReading)
                                      TextSpan(
                                        text: ' (${vocab.reading})',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w500,
                                          fontSize: 14,
                                          color: p.inkSoft,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(vocab.meaning, style: meaningStyle),
                            if (_failedIndices.contains(i)) ...[
                              const SizedBox(height: 4),
                              Text(
                                tr('wordSaveNotebookFailed'),
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.35,
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: tr(
                          'noteWordListenA11y',
                          params: {'word': vocab.word},
                        ),
                        onPressed: () => _speak(vocab.word),
                        icon: Icon(
                          Icons.volume_up_rounded,
                          size: 22,
                          color: p.inkSoft,
                        ),
                      ),
                      Tooltip(
                        message: done
                            ? tr('expressionWordSavedTooltip')
                            : _savingIndices.contains(i)
                            ? tr('expressionWordSavingTooltip')
                            : tr('addWordToNotebookTooltip'),
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: _savingIndices.contains(i)
                              ? Center(child: PaperLoading(size: 9))
                              : IconButton(
                                  // The Tooltip around it already says this.
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  onPressed: done
                                      ? null
                                      : () => _saveWordToNotebook(i, vocab),
                                  icon: Icon(
                                    done
                                        ? Icons.check_circle_rounded
                                        : _failedIndices.contains(i)
                                        ? Icons.refresh_rounded
                                        : Icons.add_circle_rounded,
                                    size: 28,
                                    color: done
                                        ? p.inkSoft
                                        : _failedIndices.contains(i)
                                        ? Theme.of(context).colorScheme.error
                                        : p.coralDeep,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ] else
              // One key: tr() already resolves to the UI language, so the old
              // ko/ja split just meant a Japanese string could reach other
              // locales. Only the font still depends on the script.
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  tr('expressionMissingVocabulary'),
                  style: TextStyle(fontSize: 14, height: 1.4, color: p.inkSoft),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Thin dashed rule under a section label — matches [JournalNote]'s divider
/// styling without depending on its private painter.
class _DashedRule extends StatelessWidget {
  const _DashedRule({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(double.infinity, 1),
      painter: _DashedRulePainter(color: color),
    );
  }
}

class _DashedRulePainter extends CustomPainter {
  const _DashedRulePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // A plain hairline (the name is historical).
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    canvas.drawLine(Offset.zero, Offset(size.width, 0), paint);
  }

  @override
  bool shouldRepaint(covariant _DashedRulePainter oldDelegate) =>
      oldDelegate.color != color;
}
