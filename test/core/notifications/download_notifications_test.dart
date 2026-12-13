import 'package:aichat/core/l10n/app_strings.dart';
import 'package:aichat/core/notifications/download_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

/// The model-download notification is configured before the widget tree exists,
/// so it used to be built once from whatever language was known at startup — the
/// default. On a first launch on an English device the app read English while the
/// notification read Korean, because onboarding set the language from the device
/// locale and started the download in the same breath. Switching language in
/// Settings had the same gap until the next cold start.
void main() {
  test('the wording follows the language it is given', () {
    for (final lang in ['ko', 'ja', 'en', 'zh']) {
      final texts = DownloadNotificationTexts.forLanguage(lang);
      expect(texts.runningTitle, AppStrings.of(lang, 'modelNotifRunningTitle'));
      expect(texts.runningBody, AppStrings.of(lang, 'modelNotifRunningBody'));
      expect(texts.errorTitle, AppStrings.of(lang, 'modelNotifErrorTitle'));
    }
  });

  test('each language actually reads differently', () {
    final titles = ['ko', 'ja', 'en', 'zh']
        .map((l) => DownloadNotificationTexts.forLanguage(l).runningTitle)
        .toSet();
    // Four distinct strings: a missing key would silently fall back and two
    // languages would share wording, which is how a mislocalized notification
    // hides.
    expect(titles, hasLength(4));
  });

  test('"complete" says finalizing, not ready', () {
    // The download finishing is not the model being usable — a tens-of-seconds
    // integrity verify follows, and the real "ready" alert comes from
    // OnDeviceModelManager. The setup screen used to promise "complete" here
    // while startup promised "finalizing".
    final texts = DownloadNotificationTexts.forLanguage('ko');
    expect(texts.completeTitle, AppStrings.of('ko', 'modelNotifFinalizingTitle'));
    expect(
      texts.completeTitle,
      isNot(AppStrings.of('ko', 'modelNotifCompleteTitle')),
    );
  });

  test('an unsupported language falls back rather than throwing', () {
    expect(
      DownloadNotificationTexts.forLanguage('de').runningTitle,
      DownloadNotificationTexts.forLanguage('en').runningTitle,
    );
  });
}
