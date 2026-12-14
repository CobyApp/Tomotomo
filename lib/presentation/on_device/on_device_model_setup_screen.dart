import 'package:flutter/material.dart';
import '../../core/ui/paper/paper_loading.dart';
import 'package:provider/provider.dart';

import '../../core/ui/app_tokens.dart';
import '../../core/ui/paper/paper_dialog.dart';
import '../../core/ui/paper/paper_scaffold.dart';
import '../../core/ui/paper/paper_tokens.dart';
import '../../core/ui/paper/paper_widgets.dart';
import '../../data/on_device/on_device_model_config.dart';
import '../../data/on_device/on_device_model_manager.dart';
import '../../domain/on_device/on_device_model_snapshot.dart';
import '../locale/l10n_context.dart';
import 'start_model_download.dart';

class OnDeviceModelSetupScreen extends StatelessWidget {
  const OnDeviceModelSetupScreen({super.key, this.requiredSetup = false});

  final bool requiredSetup;

  @override
  Widget build(BuildContext context) {
    final manager = context.watch<OnDeviceModelManager>();
    final snapshot = manager.snapshot;
    final p = context.paper;
    return PaperScaffold(
      title: context.tr('onDeviceModelTitle'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageH,
          AppSpacing.pageTop,
          AppSpacing.pageH,
          AppSpacing.pageBottom,
        ),
        children: [
          Center(
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: p.stampBlue,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.forum_rounded, size: 30, color: p.coralDeep),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            context.tr('onDeviceModelHeadline'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            context.tr('onDeviceModelDescription', params: {'size': OnDeviceModelConfig.sizeGb}),
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: p.inkSoft, height: 1.5),
          ),
          const SizedBox(height: 22),
          _ModelChoice(manager: manager),
          const SizedBox(height: 16),
          _ModelStatus(snapshot: snapshot),
          const SizedBox(height: 16),
          if (snapshot.phase == OnDeviceModelPhase.notInstalled ||
              snapshot.phase == OnDeviceModelPhase.error)
            PaperButton(
              icon: Icons.download_rounded,
              label: context.tr('onDeviceModelDownload'),
              onPressed: () => startModelDownload(context, manager),
            ),
          if (snapshot.phase == OnDeviceModelPhase.downloading)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: manager.cancelInstall,
                style: OutlinedButton.styleFrom(
                  foregroundColor: p.ink,
                  side: BorderSide(color: p.cardEdge),
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(PaperRadii.button),
                  ),
                ),
                child: Text(context.tr('cancel')),
              ),
            ),
          if (snapshot.phase == OnDeviceModelPhase.ready && !requiredSetup)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _confirmDelete(context, manager),
                icon: const Icon(Icons.delete_outline_rounded),
                label: Text(context.tr('onDeviceModelDelete')),
                // Destructive: in the theme's red, like the other deletes.
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                  side: BorderSide(color: p.cardEdge),
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(PaperRadii.button),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 20),
          PaperCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Icon(Icons.storage_rounded, size: 20, color: p.inkSoft),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.tr('onDeviceModelArtifactLabel'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: p.inkSoft,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${(OnDeviceModelConfig.byteCount / 1000000000).toStringAsFixed(1)} GB',
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(color: p.ink),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    OnDeviceModelManager manager,
  ) async {
    final confirmed = await showPaperConfirm(
      context,
      title: context.tr('onDeviceModelDelete'),
      message: context.tr('onDeviceModelDeleteConfirm'),
      confirmLabel: context.tr('confirm'),
      destructive: true,
    );
    if (confirmed) await manager.deleteModel();
  }
}

class _ModelStatus extends StatelessWidget {
  const _ModelStatus({required this.snapshot});

  final OnDeviceModelSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = context.paper;
    if (snapshot.phase == OnDeviceModelPhase.checking) {
      return _StatusCard(
        icon: Icons.search_rounded,
        child: Center(child: PaperLoading(size: 9)),
      );
    }
    if (snapshot.phase == OnDeviceModelPhase.downloading) {
      final percent = (snapshot.progress * 100).round();
      return _StatusCard(
        icon: Icons.downloading_rounded,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('onDeviceModelDownload'),
                    style: TextStyle(color: p.ink),
                  ),
                ),
                Text(
                  '$percent%',
                  style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
                ),
              ],
            ),
            const SizedBox(height: 12),
            PaperProgressBar(value: snapshot.progress.clamp(0.0, 1.0)),
          ],
        ),
      );
    }
    if (snapshot.phase == OnDeviceModelPhase.finalizing) {
      return _StatusCard(
        icon: Icons.hourglass_bottom_rounded,
        child: Row(
          children: [
            PaperLoading(size: 9),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                context.tr('onDeviceModelFinalizing'),
                style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
              ),
            ),
          ],
        ),
      );
    }
    if (snapshot.phase == OnDeviceModelPhase.ready) {
      return _StatusCard(
        icon: Icons.check_rounded,
        iconColor: p.coralDeep,
        iconBackground: p.stampBlue,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('onDeviceModelReady'),
              style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
            ),
            if (snapshot.backend != null) ...[
              const SizedBox(height: 3),
              Text(
                context.tr(
                  'onDeviceModelBackend',
                  params: {'backend': '${snapshot.backend}'},
                ),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.inkSoft),
              ),
            ],
          ],
        ),
      );
    }
    if (snapshot.phase == OnDeviceModelPhase.error) {
      return _StatusCard(
        icon: Icons.error_outline_rounded,
        iconColor: scheme.error,
        iconBackground: scheme.errorContainer,
        // Always the localized line. Raw exception text is hardcoded in one
        // language (and reads like a stack trace), so it must not be shown.
        child: Text(
          context.tr('onDeviceModelError'),
          style: TextStyle(color: scheme.error, height: 1.4),
        ),
      );
    }
    return _StatusCard(
      icon: Icons.download_for_offline_rounded,
      child: Text(
        context.tr('onDeviceModelNotInstalled'),
        style: TextStyle(color: p.ink, height: 1.4),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.icon,
    required this.child,
    this.iconColor,
    this.iconBackground,
  });

  final IconData icon;
  final Widget child;
  final Color? iconColor;
  final Color? iconBackground;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return PaperCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: iconBackground ?? p.stampBlue,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor ?? p.coralDeep, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// The downloadable models, one selectable card each. Locked while a download
/// or install check is running. Picking another model while one is installed
/// asks first, since it deletes the current files and downloads again.
class _ModelChoice extends StatelessWidget {
  const _ModelChoice({required this.manager});

  final OnDeviceModelManager manager;

  bool get _locked => switch (manager.snapshot.phase) {
    OnDeviceModelPhase.checking ||
    OnDeviceModelPhase.downloading ||
    OnDeviceModelPhase.finalizing => true,
    _ => false,
  };

  Future<void> _pick(BuildContext context, OnDeviceModelOption option) async {
    if (_locked || option.id == manager.model.id) return;
    if (manager.snapshot.phase == OnDeviceModelPhase.ready) {
      final params = {'name': option.name, 'size': option.sizeGb};
      final ok = await showPaperConfirm(
        context,
        title: context.tr('modelSwitchTitle', params: params),
        message: context.tr('modelSwitchBody', params: params),
        confirmLabel: context.tr('modelSwitchConfirm'),
      );
      if (!ok || !context.mounted) return;
      await manager.selectModel(option);
      if (!context.mounted) return;
      await startModelDownload(context, manager);
      return;
    }
    await manager.selectModel(option);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final selectedId = manager.model.id;
    final installed = manager.snapshot.phase == OnDeviceModelPhase.ready;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            context.tr('modelChooseTitle'),
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: p.inkSoft,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        for (final option in kOnDeviceModels)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _ModelOptionCard(
              option: option,
              selected: option.id == selectedId,
              inUse: installed && option.id == selectedId,
              enabled: !_locked,
              onTap: () => _pick(context, option),
            ),
          ),
      ],
    );
  }
}

class _ModelOptionCard extends StatelessWidget {
  const _ModelOptionCard({
    required this.option,
    required this.selected,
    required this.inUse,
    required this.enabled,
    required this.onTap,
  });

  final OnDeviceModelOption option;
  final bool selected;
  final bool inUse;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    final radius = BorderRadius.circular(PaperRadii.card);
    return Semantics(
      selected: selected,
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled || selected ? 1 : 0.5,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: p.card,
            borderRadius: radius,
            border: Border.all(
              color: selected ? p.coralDeep : p.cardEdge,
              width: selected ? 2 : 1,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              onTap: enabled ? onTap : null,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                option.name,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: p.ink,
                                ),
                              ),
                              Text(
                                context.tr(
                                  'modelOptSize',
                                  params: {'size': option.sizeGb},
                                ),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: p.inkSoft,
                                ),
                              ),
                              if (inUse)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.stampBlue,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    context.tr('modelOptInUse'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: p.coralDeep,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            context.tr(option.descriptionKey),
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: p.inkSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Icon(
                      selected
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: selected ? p.coralDeep : p.cardEdge,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
