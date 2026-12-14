import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ui/paper/paper_tokens.dart';
import '../../core/ui/paper/paper_widgets.dart';
import '../../data/on_device/on_device_model_manager.dart';
import '../../domain/on_device/on_device_model_snapshot.dart';
import '../locale/l10n_context.dart';
import 'on_device_model_setup_screen.dart';

/// Says, right where a feature lives, that it waits for the chat engine — and
/// how far along the download is — instead of letting the feature fail when
/// tapped. Taps through to the engine screen. Renders nothing once ready.
class ModelRequiredNotice extends StatelessWidget {
  const ModelRequiredNotice({super.key, required this.messageKey});

  /// AppStrings key naming what waits, e.g. "X import works once …".
  final String messageKey;

  @override
  Widget build(BuildContext context) {
    final manager = context.watch<OnDeviceModelManager>();
    final snap = manager.snapshot;
    if (manager.isReady) return const SizedBox.shrink();
    final p = context.paper;
    final downloading =
        snap.phase == OnDeviceModelPhase.downloading ||
        snap.phase == OnDeviceModelPhase.finalizing;
    final status = switch (snap.phase) {
      OnDeviceModelPhase.downloading => context.tr(
        'modelNeededProgress',
        params: {
          'progress': '${(snap.progress.clamp(0.0, 1.0) * 100).round()}',
        },
      ),
      OnDeviceModelPhase.finalizing => context.tr('onDeviceModelFinalizing'),
      OnDeviceModelPhase.checking => context.tr('chatModelChecking'),
      OnDeviceModelPhase.error => context.tr('modelDlFailedShort'),
      _ => context.tr('modelNeededGet'),
    };
    return Semantics(
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(PaperRadii.card),
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => const OnDeviceModelSetupScreen(),
            ),
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            decoration: BoxDecoration(
              color: p.stampBlue,
              borderRadius: BorderRadius.circular(PaperRadii.card),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.hourglass_top_rounded,
                      size: 18,
                      color: p.coralDeep,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr(messageKey),
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          fontWeight: FontWeight.w600,
                          color: p.ink,
                        ),
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: p.inkSoft),
                  ],
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(left: 26, right: 8),
                  child: Text(
                    status,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: p.coralDeep,
                    ),
                  ),
                ),
                if (downloading) ...[
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(left: 26, right: 8),
                    child: PaperProgressBar(
                      value: snap.phase == OnDeviceModelPhase.finalizing
                          ? null
                          : snap.progress.clamp(0.0, 1.0),
                      height: 4,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
