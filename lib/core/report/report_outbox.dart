import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Where in-app reports go: a Google Form with one paragraph question.
///
/// The app has no server, and a report used to open the mail app — Play's
/// AI-generated content policy asks that users can flag a reply without
/// leaving the app. A form takes a plain POST, stores every report in a sheet
/// the developer can read, and needs nothing to run.
///
/// Set at build time (release.yml passes the repository secrets):
///   --dart-define=REPORT_FORM_URL=https://docs.google.com/forms/d/e/FORM_ID/formResponse
///   --dart-define=REPORT_FORM_FIELD=entry.NUMBER
/// Unset, reports wait in the outbox until a build that has them.
abstract final class ReportConfig {
  static const String formUrl = String.fromEnvironment('REPORT_FORM_URL');
  static const String formField = String.fromEnvironment('REPORT_FORM_FIELD');

  static bool get isConfigured => formUrl.isNotEmpty && formField.isNotEmpty;
}

enum ReportResult {
  /// Delivered to the form.
  sent,

  /// Kept on the device; sent on a later launch.
  queued,
}

/// Sends reports, keeping the ones that could not go (offline, or a build
/// without a form) to retry on the next launch.
class ReportOutbox {
  ReportOutbox({http.Client? client, String? formUrl, String? formField})
    : _client = client,
      _formUrl = formUrl ?? ReportConfig.formUrl,
      _formField = formField ?? ReportConfig.formField;

  final http.Client? _client;
  final String _formUrl;
  final String _formField;

  static const String _prefsKey = 'report_outbox';

  /// Oldest reports are dropped past this, so a build that can never send does
  /// not grow the queue without end.
  static const int maxQueued = 20;

  bool get _configured => _formUrl.isNotEmpty && _formField.isNotEmpty;

  /// Sends [report] now, or queues it. Also tries anything queued before.
  Future<ReportResult> submit(Map<String, Object?> report) async {
    final encoded = jsonEncode(report);
    final sent = await _post(encoded);
    if (!sent) await _enqueue(encoded);
    await flush();
    return sent ? ReportResult.sent : ReportResult.queued;
  }

  /// Sends queued reports, keeping the ones that still fail. Returns how many
  /// went out.
  Future<int> flush() async {
    if (!_configured) return 0;
    final prefs = await SharedPreferences.getInstance();
    final queued = prefs.getStringList(_prefsKey) ?? const <String>[];
    if (queued.isEmpty) return 0;
    final left = <String>[];
    var sent = 0;
    for (final item in queued) {
      if (await _post(item)) {
        sent++;
      } else {
        left.add(item);
      }
    }
    // Re-read: a report queued while this loop was sending must not be lost.
    final now = prefs.getStringList(_prefsKey) ?? const <String>[];
    final added = now.where((e) => !queued.contains(e));
    await prefs.setStringList(_prefsKey, [...left, ...added]);
    return sent;
  }

  /// How many reports are waiting.
  static Future<int> pendingCount() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_prefsKey) ?? const <String>[]).length;
  }

  Future<void> _enqueue(String encoded) async {
    final prefs = await SharedPreferences.getInstance();
    final list = [...?prefs.getStringList(_prefsKey), encoded];
    final trimmed = list.length > maxQueued
        ? list.sublist(list.length - maxQueued)
        : list;
    await prefs.setStringList(_prefsKey, trimmed);
  }

  Future<bool> _post(String encoded) async {
    if (!_configured) return false;
    final client = _client ?? http.Client();
    try {
      final response = await client
          .post(Uri.parse(_formUrl), body: {_formField: encoded})
          .timeout(const Duration(seconds: 15));
      // Forms answers 200, or a redirect to its "response recorded" page.
      return response.statusCode >= 200 && response.statusCode < 400;
    } catch (e) {
      debugPrint('Report send failed: $e');
      return false;
    } finally {
      if (_client == null) client.close();
    }
  }
}
