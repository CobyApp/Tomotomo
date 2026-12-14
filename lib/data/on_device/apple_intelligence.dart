import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Apple Intelligence's on-device model, reached through the
/// `tomotomo/apple_intelligence` channel in ios/Runner/AppDelegate.swift.
/// Comes with iOS 26 on supported iPhones: nothing to download.
abstract final class AppleIntelligence {
  static const _channel = MethodChannel('tomotomo/apple_intelligence');

  /// Last [refreshStatus] result. One of: available, deviceNotEligible,
  /// notEnabled (turned off in Settings), notReady (iOS is still preparing
  /// the model), unavailable, unsupportedOS, unsupportedPlatform; or
  /// failed: iOS called it available but replies failed, so the app moved
  /// to another engine (until the user rechecks or the app restarts).
  static String status = 'unsupportedPlatform';

  static bool get isAvailable => status == 'available';

  /// Whether this iPhone can run it at all, even if it is off or not ready
  /// yet: then the option is shown with what to do.
  static bool get isSupported =>
      status == 'available' ||
      status == 'notEnabled' ||
      status == 'notReady' ||
      status == 'failed' ||
      // iOS 26+ but off for a reason iOS did not name (region, language,
      // a newer reason): listed with a pointer to Settings, not hidden.
      status == 'unavailable';

  static Future<String> refreshStatus() async {
    if (!Platform.isIOS) return status = 'unsupportedPlatform';
    try {
      status = await _channel.invokeMethod<String>('status') ?? 'unavailable';
    } on MissingPluginException {
      status = 'unsupportedPlatform';
    } catch (e) {
      debugPrint('Apple Intelligence status failed: $e');
      status = 'unavailable';
    }
    debugPrint('Apple Intelligence status: $status');
    return status;
  }

  /// Physical RAM in bytes (iOS and Android), or null if unknown.
  static Future<int?> physicalMemory() async {
    if (!Platform.isIOS && !Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<int>('memory');
    } catch (_) {
      return null;
    }
  }

  /// Longest prompt tail kept when the full one does not fit the model's
  /// context: the end holds the new message and the latest turns.
  static const _shortPromptChars = 1500;

  static Future<String> generate({
    required String systemInstruction,
    required String prompt,
    double? temperature,
  }) async {
    Future<String> call(String p) async {
      final text = await _channel.invokeMethod<String>('generate', {
        'system': systemInstruction,
        'prompt': p,
        'temperature': ?temperature,
      });
      if (text == null || text.trim().isEmpty) {
        throw const FormatException('Apple Intelligence returned nothing');
      }
      return text;
    }

    try {
      return await call(prompt);
    } on PlatformException catch (e) {
      switch (e.code) {
        case 'context_too_long' when prompt.length > _shortPromptChars:
          return call(prompt.substring(prompt.length - _shortPromptChars));
        case 'busy':
          await Future<void>.delayed(const Duration(seconds: 1));
          return call(prompt);
        case 'unavailable':
          // Reported available, yet the model would not run (not ready,
          // assets missing). Stop offering it this session.
          status = 'unavailable';
          throw AppleIntelligenceUnavailable(e.message);
      }
      rethrow;
    }
  }
}

/// Apple Intelligence said it was available but could not run.
class AppleIntelligenceUnavailable implements Exception {
  const AppleIntelligenceUnavailable([this.detail]);
  final String? detail;

  @override
  String toString() => 'Apple Intelligence unavailable: $detail';
}
