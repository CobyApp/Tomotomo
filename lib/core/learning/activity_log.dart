import 'package:shared_preferences/shared_preferences.dart';

/// Which days the learner sent at least one message, kept on the device for the
/// Today tab's streak. Only dates are stored, never content.
class ActivityLog {
  ActivityLog._();

  static const _key = 'activity_days_v1';

  /// Days kept: enough for a week strip and a long streak, bounded so the list
  /// never grows without limit.
  static const _keepDays = 120;

  static String _format(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Marks [now] (default: today) as an active day.
  static Future<void> recordToday([DateTime? now]) async {
    final day = _format(now ?? DateTime.now());
    final prefs = await SharedPreferences.getInstance();
    final days = prefs.getStringList(_key) ?? const [];
    if (days.contains(day)) return;
    final next = [...days, day]..sort();
    final trimmed = next.length > _keepDays
        ? next.sublist(next.length - _keepDays)
        : next;
    await prefs.setStringList(_key, trimmed);
  }

  /// Every recorded active day as `yyyy-MM-dd`.
  static Future<Set<String>> activeDays() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_key) ?? const []).toSet();
  }

  /// Consecutive active days ending today, or ending yesterday when today has
  /// no message yet — a streak is not broken until the day is over.
  static int streak(Set<String> days, DateTime today) {
    var cursor = DateTime(today.year, today.month, today.day);
    if (!days.contains(_format(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var count = 0;
    while (days.contains(_format(cursor))) {
      count++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return count;
  }

  /// Whether [day] is recorded as active.
  static bool isActive(Set<String> days, DateTime day) =>
      days.contains(_format(day));
}
