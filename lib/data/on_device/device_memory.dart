import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The phone's physical RAM, to recommend a model it can run. Read through
/// the `tomotomo/device` channel (ios/Runner/AppDelegate.swift and
/// android/.../MainActivity.kt).
abstract final class DeviceMemory {
  static const _channel = MethodChannel('tomotomo/device');

  /// Bytes, or null where unknown (tests, desktop).
  static Future<int?> physicalBytes() async {
    if (defaultTargetPlatform != TargetPlatform.iOS &&
        defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    try {
      return await _channel.invokeMethod<int>('memory');
    } catch (_) {
      return null;
    }
  }
}
