import 'package:flutter/material.dart';
import '../../data/on_device/on_device_model_config.dart';
import 'package:provider/provider.dart';

import '../../core/ui/app_tokens.dart';
import '../../core/ui/paper/paper_loading.dart';
import '../../core/ui/paper/paper_theme.dart';
import '../../core/ui/paper/paper_tokens.dart';
import '../../core/ui/paper/paper_widgets.dart';
import '../../data/on_device/on_device_model_manager.dart';
import '../../domain/on_device/on_device_model_snapshot.dart';
import '../locale/l10n_context.dart';
import 'model_download_labels.dart';
import 'on_device_model_setup_screen.dart';
import 'start_model_download.dart';

/// Compact, tappable model-download progress pill shown app-wide (e.g. above the
/// bottom nav) so download progress is visible from the main screen, not only
/// inside chat/settings. Collapses to nothing once the model is ready.
class ModelDownloadBanner extends StatelessWidget {
  const ModelDownloadBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<OnDeviceModelManager>(
      builder: (context, manager, _) {
        final phase = manager.snapshot.phase;
        // Stay visible on failure: silently disappearing left the user with no
        // idea what happened and no way to start the download again.
        // Also while it isn't installed at all (skipped on mobile data,
        // cancelled): nothing works without it, so keep one quiet way back.
        final visible =
            phase == OnDeviceModelPhase.downloading ||
            phase == OnDeviceModelPhase.finalizing ||
            phase == OnDeviceModelPhase.error ||
            phase == OnDeviceModelPhase.notInstalled;
        if (!visible) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.navDockInset,
            0,
            AppSpacing.navDockInset,
            8,
          ),
          child: ModelDownloadPill(
            manager: manager,
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => const OnDeviceModelSetupScreen(),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The download status card itself, shared by the main screen and onboarding:
/// what is happening, real megabytes, and a thin progress bar, so a 2.6 GB
/// download never looks frozen behind a percentage.
class ModelDownloadPill extends StatelessWidget {
  const ModelDownloadPill({
    super.key,
    required this.manager,
    this.onTap,
    this.waitingForWifi = false,
  });

  final OnDeviceModelManager manager;
  final VoidCallback? onTap;

  /// Onboarding held the download back because the phone is on mobile data;
  /// it starts by itself once Wi-Fi is back, or now if the user says so.
  final bool waitingForWifi;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final snap = manager.snapshot;
    final phase = snap.phase;
    final progress = snap.progress.clamp(0.0, 1.0);
    final pct = (progress * 100).round();
    final failed = phase == OnDeviceModelPhase.error;
    final ready = phase == OnDeviceModelPhase.ready;
    final downloading = phase == OnDeviceModelPhase.downloading;
    final finalizing = phase == OnDeviceModelPhase.finalizing;
    final idle = phase == OnDeviceModelPhase.notInstalled;
    final waiting = idle && waitingForWifi;

    final String title;
    final String? subtitle;
    if (ready) {
      title = context.tr('modelDlReady');
      subtitle = null;
    } else if (failed) {
      title = context.tr('modelDlFailedShort');
      subtitle = context.tr('modelDlFailedHint');
    } else if (downloading) {
      title = context.tr('modelDlProgress');
      subtitle = modelDownloadSizeLabel(progress);
    } else if (finalizing) {
      title = context.tr('onDeviceModelFinalizing');
      subtitle = null;
    } else if (waiting) {
      title = context.tr('modelDlWaitingWifi');
      subtitle = context.tr('modelDlWaitingWifiHint', params: {'size': OnDeviceModelConfig.sizeGb});
    } else if (idle) {
      title = context.tr('modelDlNotInstalledShort');
      subtitle = context.tr('modelDlNotInstalledHint', params: {'size': OnDeviceModelConfig.sizeGb});
    } else {
      title = context.tr('modelDlStarting');
      subtitle = null;
    }

    final Widget lead;
    if (ready) {
      lead = Icon(Icons.check_circle_rounded, size: 20, color: p.coralDeep);
    } else if (failed) {
      lead = Icon(
        Icons.error_outline_rounded,
        size: 20,
        color: Theme.of(context).colorScheme.error,
      );
    } else if (waiting) {
      lead = Icon(Icons.wifi_rounded, size: 20, color: p.coralDeep);
    } else if (idle) {
      lead = Icon(Icons.download_rounded, size: 20, color: p.coralDeep);
    } else {
      // Intrinsic width of PaperLoading(size: s) is 4.2*s, so 5 fits 22px.
      lead = const SizedBox(
        width: 22,
        height: 20,
        child: Center(child: PaperLoading(size: 5)),
      );
    }

    Widget? trailing;
    if (failed || idle) {
      trailing = TextButton(
        // Same path as every other download button: asks on mobile data.
        onPressed: () => startModelDownload(context, manager),
        style: TextButton.styleFrom(
          foregroundColor: p.coralDeep,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          // shrinkWrap drops Material's own padding, so the declared minimum is
          // the whole tap target for recovering a failed install.
          minimumSize: const Size(kMinTapTarget, kMinTapTarget),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: TextStyle(
            fontFamily: bodyFontFamily(),
            fontWeight: FontWeight.w700,
          ),
        ),
        child: Text(
          context.tr(
            failed
                ? 'retry'
                : waiting
                ? 'modelDlStartNow'
                : 'modelDlStartShort',
          ),
        ),
      );
    } else if (downloading) {
      trailing = Text(
        '$pct%',
        style: TextStyle(
          color: p.coralDeep,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: BorderRadius.circular(16),
            boxShadow: paperCardShadow(context),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  lead,
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.inkSoft,
                              fontWeight: FontWeight.w500,
                              fontSize: 11.5,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (trailing != null) ...[const SizedBox(width: 8), trailing],
                ],
              ),
              if (downloading || finalizing) ...[
                const SizedBox(height: 8),
                PaperProgressBar(
                  value: finalizing ? null : progress,
                  height: 4,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
