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
    files.add((option ?? OnDeviceModelConfig.current).fileName);
  }

  /// The model in use while the last download ran.
  String? installedWhileInUse;

  @override
  void cancelInstall() {}

  @override
  Future<void> resetDownloadState() async {}
  @override
  String? get activeBackend => null;
  @override
  dynamic noSuchMethod(Invocation i) => throw UnsupportedError('${i.memberName}');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => OnDeviceModelConfig.select(OnDeviceModelConfig.defaultModel));

  test('installs from before the choice keep the model they have', () async {
    await OnDeviceModelConfig.load();
    expect(OnDeviceModelConfig.current.id, 'gemma-4-e2b');
    expect(OnDeviceModelConfig.fileName, 'gemma-4-E2B-it.litertlm');
  });

  test('switching keeps the old model, and switching back needs no download',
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
  });

  test('cancelling a switch goes back to the engine in use', () async {
    final runtime = _Runtime();
    final manager = OnDeviceModelManager(runtime);
    await manager.initialize();
    await manager.selectModel(OnDeviceModelConfig.byId('qwen3-0.6b'));
    expect(manager.switchingTo?.id, 'qwen3-0.6b');
    // cancelInstall only acts on a running download.
    await manager.selectModel(OnDeviceModelConfig.defaultModel);
    expect(manager.switchingTo, isNull);
    expect(manager.model.id, 'gemma-4-e2b');
    expect(manager.snapshot.phase, OnDeviceModelPhase.ready);
  });

  test('with no engine yet, picking one just selects it', () async {
    final runtime = _Runtime()..files.clear();
    final manager = OnDeviceModelManager(runtime);
    await manager.initialize();
    expect(manager.isReady, isFalse);
    await manager.selectModel(OnDeviceModelConfig.byId('qwen3-0.6b'));
    expect(manager.switchingTo, isNull);
    expect(manager.inUse.id, 'qwen3-0.6b');
  });

  test('a downloaded model not in use can be deleted; the one in use cannot',
      () async {
    final runtime = _Runtime()..files.add('Qwen3-0.6B.litertlm');
    final manager = OnDeviceModelManager(runtime);
    await manager.initialize();
    expect(manager.isInstalled('qwen3-0.6b'), isTrue);

    await manager.deleteOption(OnDeviceModelConfig.byId('qwen3-0.6b'));
    expect(manager.isInstalled('qwen3-0.6b'), isFalse);

    await manager.deleteOption(OnDeviceModelConfig.defaultModel);
    expect(manager.isInstalled('gemma-4-e2b'), isTrue);
    expect(manager.snapshot.phase, OnDeviceModelPhase.ready);
  });

  test('picking the model already in use changes nothing', () async {
    final runtime = _Runtime();
    final manager = OnDeviceModelManager(runtime);
    await manager.initialize();
    await manager.selectModel(OnDeviceModelConfig.defaultModel);
    expect(runtime.deletes, 0);
    expect(manager.snapshot.phase, OnDeviceModelPhase.ready);
  });

  test('the lightest model is listed first but is not the default', () {
    expect(kOnDeviceModels.map((m) => m.id), [
      'qwen3-0.6b',
      'qwen2.5-1.5b',
      'gemma-4-e2b',
      'gemma-4-e4b',
    ]);
    final sizes = kOnDeviceModels.map((m) => m.byteCount).toList();
    expect(sizes, [...sizes]..sort(), reason: 'listed lightest first');
    expect(OnDeviceModelConfig.byId('unknown').id, 'gemma-4-e2b');
    expect(
      kOnDeviceModels.first.byteCount,
      lessThan(OnDeviceModelConfig.defaultModel.byteCount),
    );
  });

  test('every option points at a pinned LiteRT-LM file', () {
    for (final m in kOnDeviceModels) {
      expect(m.downloadUri, contains('/resolve/'));
      expect(m.downloadUri, endsWith(m.fileName));
      expect(m.sha256, hasLength(64));
    }
  });
}
