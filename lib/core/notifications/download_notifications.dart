import 'package:background_downloader/background_downloader.dart'
    show FileDownloader, TaskNotification;
import 'package:flutter/foundation.dart';

import '../di/injection.dart';
import '../l10n/app_strings.dart';
import '../locale/languages.dart';

/// The download group flutter_gemma's SmartDownloader posts under.
const String kDownloadNotificationGroup = 'smart_downloads';

/// What the model-download notification says, in [language].
///
/// Split out from the call to `configureNotificationForGroup` so the wording can
/// be tested without a platform channel.
@immutable
class DownloadNotificationTexts {
  const DownloadNotificationTexts({
    required this.runningTitle,
    required this.runningBody,
    required this.completeTitle,
    required this.completeBody,
    required this.errorTitle,
    required this.errorBody,
  });

  factory DownloadNotificationTexts.forLanguage(String language) {
    final lang = normalizeLang(language);
    String t(String k) => AppStrings.of(lang, k);
    return DownloadNotificationTexts(
      runningTitle: t('modelNotifRunningTitle'),
      runningBody: t('modelNotifRunningBody'),
      // The task "complete" event fires when the DOWNLOAD finishes, but the
      // engine still needs a tens-of-seconds integrity verify, so this says
      // "finalizing". The real "ready" alert is sent from OnDeviceModelManager
      // once the verify passes.
      completeTitle: t('modelNotifFinalizingTitle'),
      completeBody: t('modelNotifFinalizingBody'),
      errorTitle: t('modelNotifErrorTitle'),
      errorBody: t('modelNotifErrorBody'),
    );
  }

  final String runningTitle;
  final String runningBody;
  final String completeTitle;
  final String completeBody;
  final String errorTitle;
  final String errorBody;
}

/// Configures the OS notification (with a progress bar) for the model download.
///
/// Called at startup and again whenever the app language changes. Both matter:
/// the notification is configured before the widget tree exists, so at first
/// launch it was built from the default language while onboarding then set the
/// UI to the device locale and started the download immediately — the app read
/// English and the notification read Korean. Switching language in Settings had
/// the same gap until the next cold start.
Future<void> configureDownloadNotifications([String? language]) async {
  try {
    final texts = DownloadNotificationTexts.forLanguage(
      language ?? appLanguageCode,
    );
    FileDownloader().configureNotificationForGroup(
      kDownloadNotificationGroup,
      running: TaskNotification(texts.runningTitle, texts.runningBody),
      complete: TaskNotification(texts.completeTitle, texts.completeBody),
      error: TaskNotification(texts.errorTitle, texts.errorBody),
      progressBar: true,
    );
  } catch (_) {
    // Notifications are best-effort; the download still proceeds without them.
  }
}
