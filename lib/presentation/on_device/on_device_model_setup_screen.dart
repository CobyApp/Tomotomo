import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ui/app_tokens.dart';
import '../../core/ui/paper/paper_dialog.dart';
import '../../core/ui/paper/paper_loading.dart';
import '../../core/ui/paper/paper_scaffold.dart';
import '../../core/ui/paper/paper_tokens.dart';
import '../../core/ui/paper/paper_widgets.dart';
import '../../data/on_device/apple_intelligence.dart';
import '../../data/on_device/on_device_model_config.dart';
import '../../data/on_device/on_device_model_manager.dart';
import '../../domain/on_device/on_device_model_snapshot.dart';
import '../locale/l10n_context.dart';
import 'model_download_labels.dart';
import 'start_model_download.dart';

/// Pick, download and switch chat models. Everything about a model lives on
/// its own card: in use, downloaded, progress, cancel, retry. Models already
/// downloaded stay on the device; swipe one left to delete it.
class OnDeviceModelSetupScreen extends StatelessWidget {
  const OnDeviceModelSetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final manager = context.watch<OnDeviceModelManager>();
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
            context.tr('modelChooseLead'),
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: p.inkSoft, height: 1.5),
          ),
          const SizedBox(height: 22),
          for (final option in OnDeviceModelConfig.options)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ModelCard(manager: manager, option: option),
            ),
        ],
      ),
    );
  }
}

class _ModelCard extends StatelessWidget {
  const _ModelCard({required this.manager, required this.option});

  final OnDeviceModelManager manager;
  final OnDeviceModelOption option;

  bool get _selected => manager.model.id == option.id;
  OnDeviceModelPhase get _phase => manager.snapshot.phase;
  bool get _installed => manager.isInstalled(option.id);

  /// The engine chats use now. While another downloads to replace it, this
  /// card is not the selected one but still in use.
  bool get _inUse => manager.inUse.id == option.id;

  bool get _isApple => option.family == OnDeviceModelFamily.apple;

  Future<void> _onTap(BuildContext context) async {
    if (_isApple && !_installed) {
      // Off in Settings or still being prepared by iOS: check again, since
      // the user may have just turned it on.
      await manager.refreshAvailability();
      if (!context.mounted || !manager.isInstalled(option.id)) return;
    }
    if (_selected) {
      // The selected model is missing or failed: tapping it gets it.
      if (_phase == OnDeviceModelPhase.notInstalled ||
          _phase == OnDeviceModelPhase.error) {
        await startModelDownload(context, manager);
      }
      return;
    }
    if (_phase == OnDeviceModelPhase.checking ||
        _phase == OnDeviceModelPhase.finalizing) {
      return;
    }
    if (_inUse && manager.switchingTo != null) {
      // Back to the engine in use: stops the download of the other one.
      final ok = await showPaperConfirm(
        context,
        title: context.tr(
          'modelStopSwitchTitle',
          params: {'target': manager.switchingTo!.name},
        ),
        message: context.tr(
          'modelStopSwitchBody',
          params: {'name': option.name},
        ),
        confirmLabel: context.tr('modelStopSwitchConfirm'),
      );
      if (ok) await manager.selectModel(option);
      return;
    }
    if (_installed) {
      // Already here: switch now, no download.
      await manager.selectModel(option);
      return;
    }
    final params = {'name': option.name, 'size': option.sizeGb};
    final ok = await showPaperConfirm(
      context,
      title: context.tr('modelGetTitle', params: params),
      message: context.tr(
        _phase == OnDeviceModelPhase.downloading
            ? 'modelGetBodyStopsCurrent'
            : manager.isReady
            ? 'modelGetBody'
            : 'modelGetBodyFirst',
        params: params,
      ),
      confirmLabel: context.tr('modelGetConfirm'),
    );
    if (!ok || !context.mounted) return;
    await manager.selectModel(option);
    if (!context.mounted) return;
    await startModelDownload(context, manager);
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    final ok = await showPaperConfirm(
      context,
      title: context.tr('modelDeleteTitle', params: {'name': option.name}),
      message: context.tr(
        'modelDeleteBody',
        params: {'name': option.name, 'size': option.sizeGb},
      ),
      confirmLabel: context.tr('modelDeleteConfirm'),
      destructive: true,
    );
    if (ok) await manager.deleteOption(option);
    return false; // The card stays; it just loses its "downloaded" tag.
  }

  @override
  Widget build(BuildContext context) {
    final card = _card(context);
    // Only a downloaded model that is not in use can be deleted.
    if (_selected || _inUse || !_installed || !option.needsDownload) {
      return card;
    }
    final error = Theme.of(context).colorScheme.error;
    return Dismissible(
      key: ValueKey('model_${option.id}'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => _confirmDelete(context),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 22),
        decoration: BoxDecoration(
          color: error.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(PaperRadii.card),
        ),
        child: Icon(Icons.delete_outline_rounded, color: error, size: 26),
      ),
      child: card,
    );
  }

  Widget _card(BuildContext context) {
    final p = context.paper;
    final radius = BorderRadius.circular(PaperRadii.card);
    final selected = _selected;
    final snap = manager.snapshot;
    final dim =
        !selected &&
        (_phase == OnDeviceModelPhase.checking ||
            _phase == OnDeviceModelPhase.finalizing);

    String? tag;
    if (_inUse && manager.isReady) {
      tag = context.tr('modelOptInUse');
    } else if (!selected && _installed && option.needsDownload) {
      tag = context.tr('modelOptDownloaded');
    }

    Widget? status;
    if (_isApple && !_installed) {
      status = _ActionLine(
        icon: Icons.info_outline_rounded,
        color: p.inkSoft,
        text: context.tr(
          AppleIntelligence.status == 'notReady'
              ? 'modelAppleNotReady'
              : 'modelAppleNotEnabled',
        ),
        action: context.tr('modelAppleRecheck'),
      );
    } else if (selected) {
      switch (_phase) {
        case OnDeviceModelPhase.downloading:
          final v = snap.progress.clamp(0.0, 1.0);
          status = _Progress(
            label: modelDownloadSizeLabel(v, option),
            trailing: '${(v * 100).round()}%',
            value: v,
            onCancel: manager.cancelInstall,
            note: manager.switchingTo == null
                ? null
                : context.tr(
                    'modelSwitchKeepUsing',
                    params: {'name': manager.inUse.name},
                  ),
          );
        case OnDeviceModelPhase.finalizing:
          status = _Progress(
            label: context.tr('onDeviceModelFinalizing'),
            value: null,
          );
        case OnDeviceModelPhase.checking:
          status = Row(children: [PaperLoading(size: 6)]);
        case OnDeviceModelPhase.error:
          status = _ActionLine(
            icon: Icons.error_outline_rounded,
            color: Theme.of(context).colorScheme.error,
            text: context.tr('onDeviceModelError'),
            action: context.tr('retry'),
          );
        case OnDeviceModelPhase.notInstalled:
          status = _ActionLine(
            icon: Icons.download_rounded,
            color: p.coralDeep,
            text: context.tr('modelNotDownloadedYet'),
            action: context.tr('modelDlStartShort'),
          );
        case OnDeviceModelPhase.ready:
          status = null;
      }
    }

    return Semantics(
      selected: selected,
      button: true,
      child: Opacity(
        opacity: dim ? 0.5 : 1,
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
              onTap: () => _onTap(context),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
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
                                    option.needsDownload
                                        ? context.tr(
                                            'modelOptSize',
                                            params: {'size': option.sizeGb},
                                          )
                                        : context.tr('modelOptNoDownload'),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: p.inkSoft,
                                    ),
                                  ),
                                  if (option.id ==
                                      OnDeviceModelConfig.recommended.id)
                                    _Tag(
                                      context.tr('modelOptRecommended'),
                                      outlined: true,
                                    ),
                                  if (tag != null) _Tag(tag),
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
                    if (status != null) ...[const SizedBox(height: 12), status],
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

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.outlined = false});

  final String text;

  /// "Recommended" is advice, not a state: outlined, so it does not read
  /// like "in use".
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: outlined ? null : p.stampBlue,
        border: outlined ? Border.all(color: p.coralDeep) : null,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: p.coralDeep,
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({
    required this.label,
    required this.value,
    this.trailing,
    this.onCancel,
    this.note,
  });

  /// A line under the bar, e.g. which engine keeps answering meanwhile.
  final String? note;
  final String label;
  final double? value;
  final String? trailing;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(fontSize: 13, color: p.inkSoft),
                    ),
                  ),
                  if (trailing != null)
                    Text(
                      trailing!,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: p.coralDeep,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              PaperProgressBar(value: value, height: 5),
              if (note != null) ...[
                const SizedBox(height: 8),
                Text(
                  note!,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: p.inkSoft,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (onCancel != null)
          IconButton(
            tooltip: context.tr('cancel'),
            onPressed: onCancel,
            icon: Icon(Icons.close_rounded, color: p.inkSoft),
          ),
      ],
    );
  }
}

/// One line of state with the action the card's tap performs, so it is clear
/// that tapping the card does it.
class _ActionLine extends StatelessWidget {
  const _ActionLine({
    required this.icon,
    required this.color,
    required this.text,
    required this.action,
  });

  final IconData icon;
  final Color color;
  final String text;
  final String action;

  @override
  Widget build(BuildContext context) {
    final p = context.paper;
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 13, height: 1.35, color: p.inkSoft),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: p.coralDeep,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            action,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: paperOnAccent(context),
            ),
          ),
        ),
      ],
    );
  }
}
