import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ui/app_tokens.dart';
import '../../core/ui/paper/paper_theme.dart';
import '../../core/ui/paper/paper_tokens.dart';
import '../../core/ui/paper/paper_widgets.dart';
import '../../data/on_device/apple_intelligence.dart';
import '../../data/on_device/on_device_model_config.dart';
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
        return ModelDownloadPill(
          manager: manager,
          docked: true,
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => const OnDeviceModelSetupScreen(),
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
    this.docked = false,
    this.onCancel,
  });

  /// Shows a Cancel chip while downloading (on the engine screen).
  final VoidCallback? onCancel;

  /// Sits flush on top of the tab bar as one strip with it, instead of a
  /// floating card over the page.
  final bool docked;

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
    final appleWaiting =
        idle && manager.model.family == OnDeviceModelFamily.apple;

    final String title;
    final String? subtitle;
    if (ready) {
      title = context.tr('modelDlReady');
      subtitle = null;
    } else if (failed) {
      title = context.tr('modelDlFailedShort');
      subtitle = context.tr('modelDlFailedHint');
    } else if (downloading && manager.switchingTo != null) {
      // Switching engines: the one in use still answers meanwhile.
      title = context.tr(
        'modelDlSwitching',
        params: {'name': manager.switchingTo!.name},
      );
      subtitle =
          '${modelDownloadSizeLabel(progress, manager.model)} · ${context.tr('modelDlKeepChatting')}';
    } else if (downloading) {
      title = context.tr('modelDlProgress');
      subtitle = modelDownloadSizeLabel(progress, manager.model);
    } else if (finalizing) {
      title = context.tr('onDeviceModelFinalizing');
      subtitle = null;
    } else if (waiting) {
      title = context.tr('modelDlWaitingWifi');
      subtitle = context.tr(
        'modelDlWaitingWifiHint',
        params: {'size': manager.model.sizeGb},
      );
    } else if (appleWaiting) {
      // Nothing to download: iOS is the one getting it ready.
      title = context.tr(
        AppleIntelligence.status == 'notEnabled'
            ? 'modelDlAppleOff'
            : 'modelDlApplePreparing',
      );
      subtitle = context.tr('modelDlAppleOrOther');
    } else if (idle) {
      title = context.tr('modelDlNotInstalledShort');
      subtitle = context.tr(
        'modelDlNotInstalledHint',
        params: {'size': manager.model.sizeGb},
      );
    } else {
      title = context.tr('modelDlStarting');
      subtitle = null;
    }

    final Widget lead;
    if (downloading || finalizing || (!ready && !failed && !idle)) {
      lead = _Ring(value: downloading ? progress : null);
    } else {
      lead = _Badge(
        icon: ready
            ? Icons.check_rounded
            : failed
            ? Icons.priority_high_rounded
            : waiting
            ? Icons.wifi_rounded
            : appleWaiting
            ? Icons.hourglass_top_rounded
            : Icons.arrow_downward_rounded,
        color: failed ? Theme.of(context).colorScheme.error : p.coralDeep,
      );
    }

    Widget? trailing;
    if (appleWaiting) {
      trailing = _ActionChip(
        label: context.tr('modelDlPickEngine'),
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => const OnDeviceModelSetupScreen(),
          ),
        ),
      );
    } else if (failed || idle) {
      trailing = _ActionChip(
        label: context.tr(
          failed
              ? 'retry'
              : waiting
              ? 'modelDlStartNow'
              : 'modelDlStartShort',
        ),
        // Same path as every other download button: asks on mobile data.
        onTap: () => startModelDownload(context, manager),
      );
    } else if (downloading && onCancel != null) {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$pct%',
            style: TextStyle(
              color: p.coralDeep,
              fontWeight: FontWeight.w700,
              fontSize: 14,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 10),
          _ActionChip(
            label: context.tr('cancel'),
            quiet: true,
            onTap: onCancel!,
          ),
        ],
      );
    } else if (downloading) {
      trailing = Text(
        '$pct%',
        style: TextStyle(
          color: p.coralDeep,
          fontWeight: FontWeight.w700,
          fontSize: 14,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
    }

    final row = Row(
      children: [
        lead,
        const SizedBox(width: 12),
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
                  fontSize: 13.5,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.inkSoft,
                    fontSize: 12,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 10), trailing],
      ],
    );

    if (docked) {
      return Material(
        color: p.card,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 10, 16, 10),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: p.cardEdge)),
            ),
            child: row,
          ),
        ),
      );
    }
    return Material(
      color: p.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: p.cardEdge),
          ),
          child: row,
        ),
      ),
    );
  }
}

/// Download progress as a thin ring around an arrow: reads at a glance and
/// takes one line, where a bar under two lines of text took three.
class _Ring extends StatelessWidget {
  const _Ring({required this.value});

  /// Null spins: starting, or verifying the finished file.
  final double? value;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return SizedBox(
      width: 30,
      height: 30,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: value,
              strokeWidth: 2.6,
              strokeCap: StrokeCap.round,
              backgroundColor: p.stampBlue,
              color: p.coralDeep,
            ),
          ),
          Icon(Icons.arrow_downward_rounded, size: 15, color: p.coralDeep),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 17, color: color),
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({
    required this.label,
    required this.onTap,
    this.quiet = false,
  });

  final String label;
  final VoidCallback onTap;

  /// Secondary (Cancel): outlined, so it does not compete with progress.
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Material(
      color: quiet ? Colors.transparent : p.coralDeep,
      shape: StadiumBorder(
        side: quiet ? BorderSide(color: p.cardEdge) : BorderSide.none,
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: ConstrainedBox(
          // The whole chip is the tap target, at least the platform minimum.
          constraints: const BoxConstraints(minHeight: kMinTapTarget - 8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                style: TextStyle(
                  color: quiet ? p.inkSoft : paperOnAccent(context),
                  fontFamily: bodyFontFamily(),
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
