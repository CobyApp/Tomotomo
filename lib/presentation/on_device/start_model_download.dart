import 'dart:async';

import 'package:background_downloader/background_downloader.dart'
    show FileDownloader, PermissionType;
import 'package:flutter/material.dart';
import '../../data/on_device/on_device_model_config.dart';
import 'package:provider/provider.dart';

import '../../core/network/network_kind.dart';
import '../../core/notifications/download_notifications.dart';
import '../../core/ui/paper/paper_dialog.dart';
import '../../data/on_device/on_device_model_manager.dart';
import '../../domain/on_device/on_device_model_snapshot.dart';
import '../locale/l10n_context.dart';
import '../locale/locale_notifier.dart';

/// The one way the user starts (or retries) the chat-engine download, wherever
/// the button is: setup screen, onboarding, the failed-download card.
///
/// On mobile data it asks first, because the engine is ~2.6 GB. Then it asks
/// for notification permission so "download complete" can reach the user when
/// the app is in the background, and starts or retries the install.
///
/// Returns false when the user chose not to download now.
Future<bool> startModelDownload(
  BuildContext context,
  OnDeviceModelManager manager, {
  bool skipMobileDataCheck = false,
}) async {
  // Read everything needed from context before the first await.
  final language = context.read<LocaleNotifier>().languageCode;
  final title = context.tr('modelDlCellularTitle');
  final message = context.tr('modelDlCellularBody', params: {'size': OnDeviceModelConfig.sizeGb});
  final confirm = context.tr('modelDlCellularConfirm');
  final cancel = context.tr('modelDlCellularLater');

  if (!skipMobileDataCheck && await NetworkKind.isOnMobileData()) {
    if (!context.mounted) return false;
    final ok = await showPaperConfirm(
      context,
      title: title,
      message: message,
      confirmLabel: confirm,
      cancelLabel: cancel,
    );
    if (!ok) return false;
  }
  // Not awaited: the download shouldn't sit waiting on the permission prompt.
  unawaited(prepareDownloadNotifications(language));
  // After a failure, wipe the previous attempt so the retry starts clean.
  if (manager.snapshot.phase == OnDeviceModelPhase.error) {
    await manager.retryInstall();
  } else {
    await manager.install();
  }
  return true;
}

/// Asks for notification permission and words the download notification in
/// [language]. Best-effort: the download proceeds without notifications.
Future<void> prepareDownloadNotifications(String language) async {
  try {
    await FileDownloader().permissions.request(PermissionType.notifications);
    await configureDownloadNotifications(language);
  } catch (_) {}
}
