import 'dart:async';

import 'package:aichat/data/on_device/on_device_ai_runtime.dart';
import 'package:aichat/data/on_device/on_device_model_config.dart';
import 'package:aichat/data/on_device/on_device_model_manager.dart';
import 'package:aichat/domain/on_device/on_device_model_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final class _Runtime implements OnDeviceAiRuntime {
  /// File names on the device.
  final Set<String> files = {'gemma-4-E2B-it.litertlm'};
  int deletes = 0;
  int activations = 0;

  @override
  Future<void> initialize() async {}
  @override
  Future<bool> isModelInstalled() async =>
      files.contains(OnDeviceModelConfig.fileName);
  @override
  Future<bool> isOptionInstalled(OnDeviceModelOption o) async =>
      files.contains(o.fileName);
  @override
  Future<bool> activateInstalled() async {
    activations++;
    return files.contains(OnDeviceModelConfig.fileName);
  }

  @override
  Future<void> deleteOption(OnDeviceModelOption o) async {
    deletes++;
    files.remove(o.fileName);
  }

  @override
  Future<void> deleteModel() async {
    deletes++;
    files.remove(OnDeviceModelConfig.fileName);
  }

  @override
  Future<void> installModel({
    OnDeviceModelOption? option,
    required void Function(double progress) onProgress,
    void Function()? onVerifying,
  }) async {
    installedWhileInUse = OnDeviceModelConfig.current.id;
    onProgress(0.5);
    if (hold != null) await hold!.future;
    files.add((option ?? OnDeviceModelConfig.current).fileName);
  }

  /// The model in use while the last download ran.
  String? installedWhileInUse;

  /// When set, a download waits here, so a test can cancel it midway.
  Completer<void>? hold;

  @override
  void cancelInstall() {
    hold?.completeError(StateError('cancelled'));
  }

  @override
  Future<void> resetDownloadState() async {}
  @override
  String? get activeBackend => null;
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => OnDeviceModelConfig.select(OnDeviceModelConfig.defaultModel));

  test('installs from before the choice keep the model they have', () async {
    await OnDeviceModelConfig.load();
    expect(OnDeviceModelConfig.current.id, 'gemma-4-e2b');
    expect(OnDeviceModelConfig.fileName, 'gemma-4-E2B-it.litertlm');
  });

  test(
    'switching keeps the old model, and switching back needs no download',
    () async {
      final runtime = _Runtime();
      final manager = OnDeviceModelManager(runtime);
      await manager.initialize();
      expect(manager.snapshot.phase, OnDeviceModelPhase.ready);
      expect(manager.isInstalled('gemma-4-e2b'), isTrue);

      final e4b = OnDeviceModelConfig.byId('gemma-4-e4b');
      await manager.selectModel(e4b);

      // E4B is downloading; E2B is still the one in use, and chats work.
      expect(runtime.deletes, 0, reason: 'the old engine must stay');
      expect(manager.model.id, 'gemma-4-e4b');
      expect(manager.inUse.id, 'gemma-4-e2b');
      expect(manager.switchingTo?.id, 'gemma-4-e4b');
      expect(manager.isReady, isTrue);
      expect(OnDeviceModelConfig.fileName, 'gemma-4-E2B-it.litertlm');

      await manager.install();
      expect(runtime.installedWhileInUse, 'gemma-4-e2b');
      // Done: the switch happens now, and both stay on the device.
      expect(manager.inUse.id, 'gemma-4-e4b');
      expect(manager.switchingTo, isNull);
      expect(OnDeviceModelConfig.sizeGb, '3.7');
      expect(manager.isInstalled('gemma-4-e2b'), isTrue);
      expect(manager.isInstalled('gemma-4-e4b'), isTrue);

      await manager.selectModel(OnDeviceModelConfig.defaultModel);
      expect(runtime.activations, 1);
      expect(manager.snapshot.phase, OnDeviceModelPhase.ready);
      expect(manager.inUse.id, 'gemma-4-e2b');

      // A relaunch restores the saved choice.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('on_device_model_id', 'gemma-4-e4b');
      await OnDeviceModelConfig.load();
      expect(OnDeviceModelConfig.current.id, 'gemma-4-e4b');
    },
  );

  test('cancelling a switch goes back to the engine in use', () async {
    final runtime = _Runtime();
    final manager = OnDeviceModelManager(runtime);
    await manager.initialize();
    await manager.selectModel(OnDeviceModelConfig.byId('gemma-4-e4b'));
    expect(manager.switchingTo?.id, 'gemma-4-e4b');
    // cancelInstall only acts on a running download.
    await manager.selectModel(OnDeviceModelConfig.defaultModel);
    expect(manager.switchingTo, isNull);
    expect(manager.model.id, 'gemma-4-e2b');
    expect(manager.snapshot.phase, OnDeviceModelPhase.ready);
  });

  test('stopping a switch midway is not shown as a failure', () async {
    final runtime = _Runtime()..hold = Completer<void>();
    final manager = OnDeviceModelManager(runtime);
    await manager.initialize();
    await manager.selectModel(OnDeviceModelConfig.byId('gemma-4-e4b'));
    final download = manager.install();
    await Future<void>.delayed(Duration.zero);
    expect(manager.snapshot.phase, OnDeviceModelPhase.downloading);
    manager.cancelInstall();
    await download;
    expect(manager.snapshot.phase, OnDeviceModelPhase.ready);
    expect(manager.inUse.id, 'gemma-4-e2b');
    expect(manager.switchingTo, isNull);
  });

  test('with no engine yet, picking one just selects it', () async {
    final runtime = _Runtime()..files.clear();
    final manager = OnDeviceModelManager(runtime);
    await manager.initialize();
    expect(manager.isReady, isFalse);
    await manager.selectModel(OnDeviceModelConfig.byId('gemma-4-e4b'));
    expect(manager.switchingTo, isNull);
    expect(manager.inUse.id, 'gemma-4-e4b');
  });

  test(
    'a downloaded model not in use can be deleted; the one in use cannot',
    () async {
      final runtime = _Runtime()..files.add('gemma-4-E4B-it.litertlm');
      final manager = OnDeviceModelManager(runtime);
      await manager.initialize();
      expect(manager.isInstalled('gemma-4-e4b'), isTrue);

      await manager.deleteOption(OnDeviceModelConfig.byId('gemma-4-e4b'));
      expect(manager.isInstalled('gemma-4-e4b'), isFalse);

      await manager.deleteOption(OnDeviceModelConfig.defaultModel);
      expect(manager.isInstalled('gemma-4-e2b'), isTrue);
      expect(manager.snapshot.phase, OnDeviceModelPhase.ready);
    },
  );

  test('picking the model already in use changes nothing', () async {
    final runtime = _Runtime();
    final manager = OnDeviceModelManager(runtime);
    await manager.initialize();
    await manager.selectModel(OnDeviceModelConfig.defaultModel);
    expect(runtime.deletes, 0);
    expect(manager.snapshot.phase, OnDeviceModelPhase.ready);
  });

  test(
    'only models that hold up are offered; retired ones are removed',
    () async {
      expect(kOnDeviceModels.map((m) => m.id), ['gemma-4-e2b', 'gemma-4-e4b']);
      expect(OnDeviceModelConfig.byId('qwen2.5-1.5b').id, 'gemma-4-e2b');
      expect(OnDeviceModelConfig.byId('unknown').id, 'gemma-4-e2b');

      final runtime = _Runtime()
        ..files.addAll([for (final m in kRetiredModels) m.fileName]);
      final manager = OnDeviceModelManager(runtime);
      await manager.initialize();
      for (final m in kRetiredModels) {
        expect(runtime.files, isNot(contains(m.fileName)));
      }
      expect(manager.isReady, isTrue, reason: 'E2B is still there');
    },
  );

  test('recommends E4B only with plenty of memory', () {
    addTearDown(() => OnDeviceModelConfig.memoryBytes = null);
    OnDeviceModelConfig.memoryBytes = 6 << 30;
    expect(OnDeviceModelConfig.recommended.id, 'gemma-4-e2b');
    OnDeviceModelConfig.memoryBytes = 12 << 30;
    expect(OnDeviceModelConfig.recommended.id, 'gemma-4-e4b');
    OnDeviceModelConfig.memoryBytes = null;
    expect(OnDeviceModelConfig.recommended.id, 'gemma-4-e2b');
  });

  test('with nothing chosen, an install that has a model keeps it', () async {
    addTearDown(() => OnDeviceModelConfig.memoryBytes = null);
    // E4B is recommended here, but this phone already has E2B.
    OnDeviceModelConfig.memoryBytes = 12 << 30;
    final manager = OnDeviceModelManager(_Runtime());
    await manager.initialize();
    expect(manager.inUse.id, 'gemma-4-e2b');
    expect(manager.isReady, isTrue);
  });

  test('every option points at a pinned LiteRT-LM file', () {
    for (final m in kOnDeviceModels) {
      expect(m.downloadUri, contains('/resolve/'));
      expect(m.downloadUri, endsWith(m.fileName));
      expect(m.sha256, hasLength(64));
    }
  });
}
