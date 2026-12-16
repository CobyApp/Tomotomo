import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// How well the learner knew a card.
enum ReviewGrade { hard, unsure, easy }

/// One word's review state.
class ReviewState {
  const ReviewState({required this.due, required this.intervalDays});

  /// When the card should come back.
  final DateTime due;

  /// The gap last used after an "easy" or "unsure" answer, in days. Zero for a
  /// card that has never been answered or was just missed.
  final int intervalDays;

  Map<String, dynamic> toJson() => {
    'due': due.millisecondsSinceEpoch,
    'iv': intervalDays,
  };

  static ReviewState? fromJson(Object? json) {
    if (json is! Map) return null;
    final due = json['due'];
    final iv = json['iv'];
    if (due is! int || iv is! int) return null;
    return ReviewState(
      due: DateTime.fromMillisecondsSinceEpoch(due),
      intervalDays: iv,
    );
  }
}

/// A light spaced-repetition schedule for saved words, kept on the device.
///
/// Deliberately simpler than SM-2: three answers, a gap that grows about two
/// and a half times on each "easy", and a word that was missed comes back in
/// ten minutes. A word never reviewed is due now.
class ReviewSchedule {
  ReviewSchedule._(this._states);

  static const _key = 'review_schedule_v1';

  final Map<String, ReviewState> _states;

  static Future<ReviewSchedule> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    final states = <String, ReviewState>{};
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          decoded.forEach((id, value) {
            final s = ReviewState.fromJson(value);
            if (id is String && s != null) states[id] = s;
          });
        }
      } catch (_) {
        // A corrupt entry resets the schedule rather than blocking study.
      }
    }
    return ReviewSchedule._(states);
  }

  /// For tests.
  factory ReviewSchedule.inMemory([Map<String, ReviewState>? states]) =>
      ReviewSchedule._({...?states});

  ReviewState? stateOf(String id) => _states[id];

  bool isDue(String id, DateTime now) {
    final s = _states[id];
    return s == null || !s.due.isAfter(now);
  }

  /// The next state for an answer, without saving it.
  static ReviewState next(
    ReviewState? current,
    ReviewGrade grade,
    DateTime now,
  ) {
    final last = current?.intervalDays ?? 0;
    switch (grade) {
      case ReviewGrade.hard:
        return ReviewState(
          due: now.add(const Duration(minutes: 10)),
          intervalDays: 0,
        );
      case ReviewGrade.unsure:
        final days = last < 1 ? 1 : last;
        return ReviewState(
          due: now.add(Duration(days: days)),
          intervalDays: days,
        );
      case ReviewGrade.easy:
        final days = last < 1 ? 4 : (last * 2.5).round();
        return ReviewState(
          due: now.add(Duration(days: days)),
          intervalDays: days,
        );
    }
  }

  /// Records an answer and saves the schedule.
  Future<void> answer(String id, ReviewGrade grade, {DateTime? now}) async {
    _states[id] = next(_states[id], grade, now ?? DateTime.now());
    await _save();
  }

  /// Forgets a deleted word. Done per word, never by keeping "the words on
  /// screen": the study screen only ever has one language's words, so pruning
  /// to those would wipe every other language's spacing.
  Future<void> forget(String id) async {
    if (_states.remove(id) != null) await _save();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode({for (final e in _states.entries) e.key: e.value.toJson()}),
    );
  }
}
