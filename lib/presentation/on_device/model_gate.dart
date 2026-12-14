import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ui/paper/paper_loading.dart';
import '../../core/ui/paper/paper_tokens.dart';
import '../../data/on_device/on_device_model_manager.dart';
import '../../domain/on_device/on_device_model_snapshot.dart';
import 'on_device_model_setup_screen.dart';
/// Holds the user on the model setup screen until the chat engine is
/// installed, then shows [child] for the rest of the session.
///
/// It latches open: deleting the model later from Settings must not yank the
/// user out of the screen they are on. A runtime error at startup, before the
/// model was seen missing this session, is let through too — the setup screen's retry
/// wipes the files, which would force a 2.6 GB re-download on a model that may
/// already be installed. Chat shows its own "not ready" state in that case.
class ModelGate extends StatefulWidget {
  const ModelGate({super.key, required this.child});

  final Widget child;

  @override
  State<ModelGate> createState() => _ModelGateState();
}

class _ModelGateState extends State<ModelGate> {
  bool _passed = false;
  bool _sawMissing = false;

  Widget _loading(BuildContext context) => Scaffold(
    backgroundColor: context.paper.paperBg,
    body: Center(child: PaperLoading(size: 9)),
  );

  @override
  Widget build(BuildContext context) {
    if (_passed) return widget.child;
    final phase = context.watch<OnDeviceModelManager>().snapshot.phase;
    switch (phase) {
      case OnDeviceModelPhase.checking:
        return _loading(context);
      case OnDeviceModelPhase.ready:
        _passed = true;
        return widget.child;
      case OnDeviceModelPhase.error when !_sawMissing:
        _passed = true;
        return widget.child;
      case OnDeviceModelPhase.notInstalled:
      case OnDeviceModelPhase.downloading:
      case OnDeviceModelPhase.finalizing:
        _sawMissing = true;
        return const OnDeviceModelSetupScreen(requiredSetup: true);
      case OnDeviceModelPhase.error:
        return const OnDeviceModelSetupScreen(requiredSetup: true);
    }
  }
}
