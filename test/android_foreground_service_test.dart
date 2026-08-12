import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The 2.6GB model download runs through `background_downloader`, which hands the
/// work to WorkManager and calls `startForeground` with the `dataSync` type.
/// WorkManager's own manifest declares `SystemForegroundService` with **no**
/// `foregroundServiceType` on purpose — only the app knows which types it uses —
/// so the app has to add it. Without it the platform throws
///
///   IllegalArgumentException: foregroundServiceType 0x00000001 is not a subset
///   of foregroundServiceType attribute 0x00000000 in service element
///
/// and the app dies the moment the download notification appears, on Android 12
/// and up. That is the first-run path: a user who taps "Allow" on notifications
/// never gets past the download. Reproduced on an API 36 emulator.
void main() {
  late String manifest;

  setUpAll(() {
    manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
  });

  test('the app declares dataSync on WorkManager\'s foreground service', () {
    final service = RegExp(
      r'<service[^>]*androidx\.work\.impl\.foreground\.SystemForegroundService[^>]*>',
      dotAll: true,
    ).firstMatch(manifest);
    expect(
      service,
      isNotNull,
      reason: 'the SystemForegroundService override was removed — the model '
          'download will crash the app on Android 12+',
    );
    expect(service![0], contains('android:foregroundServiceType="dataSync"'));
  });

  test('the permissions that type needs are still requested', () {
    expect(manifest, contains('android.permission.FOREGROUND_SERVICE'));
    expect(manifest, contains('android.permission.FOREGROUND_SERVICE_DATA_SYNC'));
    // Without POST_NOTIFICATIONS the download runs with no visible progress,
    // which is also what Play's foreground-service declaration promises users.
    expect(manifest, contains('android.permission.POST_NOTIFICATIONS'));
  });
}
