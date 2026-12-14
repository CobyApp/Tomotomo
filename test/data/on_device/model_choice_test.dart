import 'package:aichat/data/on_device/on_device_ai_runtime.dart';
import 'package:aichat/data/on_device/on_device_model_config.dart';
import 'package:aichat/data/on_device/on_device_model_manager.dart';
import 'package:aichat/domain/on_device/on_device_model_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final class _Runtime implements OnDeviceAiRuntime {
  bool installed = true;
  int deletes = 0;

  @override
  Future<void> initialize() async {}
  @override
  Future<bool> isModelInstalled() async => installed;
  @override
  Future<void> deleteModel() async {
    deletes++;
    installed = false;
  }

  @override
  Future<void> resetDownloadState() async {}
  @override
  String? get activeBackend => null;
  @override
  dynamic noSuchMethod(Invocation i) => throw UnsupportedError('${i.memberName}');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => OnDeviceModelConfig.select(kOnDeviceModels.first));

  test('installs from before the choice keep the model they have', () async {
    await OnDeviceModelConfig.load();
    expect(OnDeviceModelConfig.current.id, 'gemma-4-e2b');
    expect(OnDeviceModelConfig.fileName, 'gemma-4-E2B-it.litertlm');
  });

  test('switching removes the installed model and remembers the choice',
      () async {
    final runtime = _Runtime();
    final manager = OnDeviceModelManager(runtime);
    await manager.initialize();
    expect(manager.snapshot.phase, OnDeviceModelPhase.ready);

    final e4b = OnDeviceModelConfig.byId('gemma-4-e4b');
    await manager.selectModel(e4b);

    expect(runtime.deletes, 1);
    expect(manager.snapshot.phase, OnDeviceModelPhase.notInstalled);
    expect(OnDeviceModelConfig.fileName, 'gemma-4-E4B-it.litertlm');
    expect(OnDeviceModelConfig.sizeGb, '3.7');

    // A relaunch restores it.
    await OnDeviceModelConfig.select(kOnDeviceModels.first);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('on_device_model_id', 'gemma-4-e4b');
    await OnDeviceModelConfig.load();
    expect(OnDeviceModelConfig.current.id, 'gemma-4-e4b');
  });

  test('picking the model already in use changes nothing', () async {
    final runtime = _Runtime();
    final manager = OnDeviceModelManager(runtime);
    await manager.initialize();
    await manager.selectModel(kOnDeviceModels.first);
    expect(runtime.deletes, 0);
    expect(manager.snapshot.phase, OnDeviceModelPhase.ready);
  });

  test('every option points at a pinned Gemma 4 LiteRT-LM file', () {
    for (final m in kOnDeviceModels) {
      expect(m.downloadUri, contains('/resolve/'));
      expect(m.downloadUri, endsWith(m.fileName));
      expect(m.sha256, hasLength(64));
    }
  });
}
