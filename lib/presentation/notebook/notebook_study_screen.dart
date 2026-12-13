import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/learning/review_schedule.dart';
import '../../core/learning/speaker.dart';
import '../../core/ui/app_tokens.dart';
import '../../core/ui/paper/paper_scaffold.dart';
import '../../core/ui/paper/paper_theme.dart';
import '../../core/ui/paper/paper_tokens.dart';
import '../../core/ui/paper/paper_widgets.dart';
import '../../domain/entities/saved_expression.dart';
import '../locale/l10n_context.dart';

class NotebookStudyScreen extends StatefulWidget {
  const NotebookStudyScreen({
    super.key,
    required this.items,
    required this.notebookLanguage,
  });

  final List<SavedExpression> items;
  final String notebookLanguage;

  @override
  State<NotebookStudyScreen> createState() => _NotebookStudyScreenState();
}

class _NotebookStudyScreenState extends State<NotebookStudyScreen> {
  List<SavedExpression> _cards = const [];
  ReviewSchedule? _schedule;
  int _index = 0;
  int _known = 0;
  int _review = 0;
  bool _revealed = false;
  bool _complete = false;

  /// Nothing was due when the session opened.
  bool _nothingDue = false;

  /// Words missed this session, so each comes back once at the end.
  final Set<String> _requeued = {};

  @override
  void initState() {
    super.initState();
    ReviewSchedule.load().then((schedule) {
      if (!mounted) return;
      unawaited(schedule.retain(widget.items.map((e) => e.id)));
      setState(() {
        _schedule = schedule;
        _reset(dueOnly: true);
      });
    });
  }

  @override
  void dispose() {
    Speaker.instance.stop();
    super.dispose();
  }

  /// Due words first, the most overdue first; with [dueOnly] off, every word
  /// in a shuffled order.
  void _reset({required bool dueOnly}) {
    final schedule = _schedule;
    final now = DateTime.now();
    if (dueOnly && schedule != null) {
      final due = widget.items.where((e) => schedule.isDue(e.id, now)).toList()
        ..sort((a, b) {
          final da = schedule.stateOf(a.id)?.due ?? DateTime(0);
          final db = schedule.stateOf(b.id)?.due ?? DateTime(0);
          return da.compareTo(db);
        });
      _cards = due;
      _nothingDue = due.isEmpty && widget.items.isNotEmpty;
    } else {
      _cards = List<SavedExpression>.of(widget.items)..shuffle();
      _nothingDue = false;
    }
    _index = 0;
    _known = 0;
    _review = 0;
    _revealed = false;
    _requeued.clear();
    _complete = _cards.isEmpty;
  }

  void _restart() => setState(() => _reset(dueOnly: false));

  void _reveal() {
    if (!_revealed && !_complete) setState(() => _revealed = true);
  }

  void _answer(ReviewGrade grade) {
    if (!_revealed || _complete) return;
    final item = _cards[_index];
    unawaited(_schedule?.answer(item.id, grade));
    setState(() {
      if (grade == ReviewGrade.hard) {
        _review++;
        // Back once at the end of this session, not in an endless loop.
        if (_requeued.add(item.id)) _cards = [..._cards, item];
      } else {
        _known++;
      }
      if (_index >= _cards.length - 1) {
        _complete = true;
      } else {
        _index++;
        _revealed = false;
      }
    });
  }

  String _intervalLabel(ReviewGrade grade) {
    final next = ReviewSchedule.next(
      _schedule?.stateOf(_cards[_index].id),
      grade,
      DateTime.now(),
    );
    if (grade == ReviewGrade.hard) return context.tr('srsIn10m');
    if (next.intervalDays == 1) return context.tr('srsTomorrow');
    return context.tr('srsInDays', params: {'n': '${next.intervalDays}'});
  }

  Widget _gradeButton(ReviewGrade grade, String label, {bool primary = false}) {
    final p = context.paper;
    final fg = primary ? paperOnAccent(context) : p.ink;
    return Expanded(
      child: Material(
        color: primary ? p.coralDeep : p.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PaperRadii.button),
          side: primary ? BorderSide.none : BorderSide(color: p.cardEdge, width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(PaperRadii.button),
          onTap: () => _answer(grade),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _intervalLabel(grade),
                    style: TextStyle(
                      fontSize: 12,
                      color: primary ? fg.withValues(alpha: 0.85) : p.inkSoft,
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

  @override
  Widget build(BuildContext context) {
    if (_schedule == null) {
      return PaperScaffold(
        title: context.tr('notebookStudyTitle'),
        body: const SizedBox.shrink(),
      );
    }
    return PaperScaffold(
      title: context.tr('notebookStudyTitle'),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageH,
            AppSpacing.pageTop,
            AppSpacing.pageH,
            AppSpacing.pageBottom,
          ),
          child: _complete ? _buildSummary(context) : _buildSession(context),
        ),
      ),
    );
  }

  Widget _buildSession(BuildContext context) {
    final p = context.paper;
    final progress = (_index + 1) / _cards.length;
    final item = _cards[_index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              context.tr('notebookStudyProgress'),
              style: Theme.of(
                context,
              ).textTheme.labelLarge?.copyWith(color: p.inkSoft),
            ),
            const Spacer(),
            Text(
              '${_index + 1} / ${_cards.length}',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: p.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        PaperProgressBar(value: progress.clamp(0.0, 1.0)),
        const SizedBox(height: 20),
        Expanded(
          child: Center(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.96, end: 1).animate(animation),
                  child: child,
                ),
              ),
              child: _StudyCard(
                key: ValueKey('${item.id}_${_revealed}_$_index'),
                item: item,
                revealed: _revealed,
                notebookLanguage: widget.notebookLanguage,
                onTap: _reveal,
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        if (!_revealed)
          PaperButton(
            icon: Icons.touch_app_rounded,
            label: context.tr('notebookStudyReveal'),
            onPressed: _reveal,
          )
        else
          Row(
            children: [
              _gradeButton(ReviewGrade.hard, context.tr('notebookStudyHard')),
              const SizedBox(width: 8),
              _gradeButton(
                ReviewGrade.unsure,
                context.tr('notebookStudyUnsure'),
              ),
              const SizedBox(width: 8),
              _gradeButton(
                ReviewGrade.easy,
                context.tr('notebookStudyEasy'),
                primary: true,
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildSummary(BuildContext context) {
    final p = context.paper;
    if (_nothingDue) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_rounded, size: 56, color: p.coralDeep),
            const SizedBox(height: 16),
            Text(
              context.tr('notebookStudyAllDone'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 24),
            PaperButton(
              icon: Icons.shuffle_rounded,
              label: context.tr('notebookStudyReviewAll'),
              onPressed: _restart,
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                context.tr('notebookStudyClose'),
                style: TextStyle(color: p.inkSoft, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
    }
    final total = math.max(1, _known + _review);
    final percent = ((_known / total) * 100).round();
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: p.coralDeep,
                borderRadius: BorderRadius.circular(32),
              ),
              child: Icon(
                Icons.celebration_rounded,
                color: paperOnAccent(context),
                size: 46,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              context.tr('notebookStudyComplete'),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              context.tr('notebookStudyScore', params: {'percent': '$percent'}),
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(color: p.inkSoft),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: _ResultTile(
                    icon: Icons.refresh_rounded,
                    value: _review,
                    label: context.tr('notebookStudyHard'),
                    color: p.inkSoft,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ResultTile(
                    icon: Icons.check_rounded,
                    value: _known,
                    label: context.tr('notebookStudyEasy'),
                    color: p.coralDeep,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            PaperButton(
              icon: Icons.shuffle_rounded,
              label: context.tr('notebookStudyRestart'),
              onPressed: _restart,
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                context.tr('notebookStudyClose'),
                style: TextStyle(color: p.inkSoft, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StudyCard extends StatelessWidget {
  const _StudyCard({
    super.key,
    required this.item,
    required this.revealed,
    required this.notebookLanguage,
    required this.onTap,
  });

  final SavedExpression item;
  final bool revealed;
  final String notebookLanguage;
  final VoidCallback onTap;

  (String?, String) get _translationParts => item.readingAndMeaning;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final word = item.content?.trim().isNotEmpty == true
        ? item.content!.trim()
        : '—';
    final (reading, meaning) = _translationParts;
    final note = item.explanation?.trim();

    return Semantics(
      button: !revealed,
      label: revealed ? word : context.tr('notebookStudyReveal'),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          // maxHeight, not a bare minHeight: the revealed face (headword +
          // reading + gloss + legacy note) can exceed the card on a small screen
          // at the app's 1.3x text clamp, and a non-scrollable Column painted the
          // overflow outside the card. The summary face was already scrollable;
          // the session face was not.
          constraints: const BoxConstraints(maxWidth: 520, minHeight: 330),
          width: double.infinity,
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: p.cardEdge),
            boxShadow: paperCardShadow(context),
          ),
          child: SingleChildScrollView(
            child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              StampTicket(
                child: Text(
                  revealed
                      ? context.tr('notebookStudyAnswer')
                      : context.tr('notebookStudyQuestion'),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                word,
                textAlign: TextAlign.center,
                // The headword is content in notebookLanguage, so its font stack
                // follows that — not the app UI language, which is what the
                // theme's headlineMedium was keyed to. Saving 这个 from a Chinese
                // friend and studying it under a Korean UI drew 这 and 个 in two
                // different typefaces.
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontFamilyFallback: cuteDisplayFallback(notebookLanguage),
                  fontFamily: notebookLanguage == 'ko' ? 'Pretendard' : null,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 8),
              IconButton(
                tooltip: context.tr('noteWordListenA11y', params: {'word': word}),
                onPressed: () => Speaker.instance.speak(word, notebookLanguage),
                icon: Icon(Icons.volume_up_rounded, color: p.coralDeep),
              ),
              if (revealed) ...[
                // A reading identical to the word (kana-only words) adds nothing.
                if (reading != null && reading.isNotEmpty && reading != word) ...[
                  const SizedBox(height: 10),
                  Text(
                    reading,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: p.coralDeep,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Container(
                  width: 44,
                  height: 3,
                  decoration: BoxDecoration(
                    color: p.coralDeep,
                    borderRadius: BorderRadius.circular(PaperRadii.pill),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  meaning.isEmpty
                      ? context.tr('notebookStudyNoMeaning')
                      : meaning,
                  textAlign: TextAlign.center,
                  // Body font, not the display font: meanings are full
                  // sentences and the chunky display face is hard to read.
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: p.ink,
                    height: 1.5,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (note != null && note.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    note,
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: p.inkSoft),
                  ),
                ],
              ] else ...[
                const SizedBox(height: 28),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.touch_app_rounded, size: 18, color: p.inkSoft),
                    const SizedBox(width: 7),
                    Text(
                      context.tr('notebookStudyTapHint'),
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: p.inkSoft),
                    ),
                  ],
                ),
              ],
            ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final int value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return PaperCard(
      child: Column(
        children: [
          Icon(icon, color: color, size: 26),
          const SizedBox(height: 8),
          Text(
            '$value',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: p.inkSoft),
          ),
        ],
      ),
    );
  }
}
