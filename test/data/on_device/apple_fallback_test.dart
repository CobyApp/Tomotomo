import 'package:aichat/data/on_device/apple_intelligence.dart';
import 'package:aichat/data/on_device/on_device_ai_runtime.dart';
import 'package:aichat/data/on_device/on_device_model_config.dart';
import 'package:aichat/data/on_device/on_device_model_manager.dart';
import 'package:aichat/data/on_device/on_device_runtime_router.dart';
import 'package:aichat/data/repositories/ai_response_parser.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A downloaded engine with E2B on the device.
final class _Downloaded implements OnDeviceAiRuntime {
  final files = {'gemma-4-E2B-it.litertlm'};
  int replies = 0;

  @override
  Future<void> initialize() async {}
  @override
  Future<bool> isModelInstalled() async =>
      files.contains(OnDeviceModelConfig.fileName);
  @override
  Future<bool> isOptionInstalled(OnDeviceModelOption o) async =>
      files.contains(o.fileName);
  @override
  Future<bool> activateInstalled() async => isModelInstalled();
  @override
  Future<String> generateText({
    required String systemInstruction,
    required String prompt,
    double temperature = 0.2,
    int maxTokens = 4096,
  }) async {
    replies++;
    return '{"content": "やあ"}';
  }

  @override
  String? get activeBackend => 'gpu';
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation i) => throw UnsupportedError('$i');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() async {
    AppleIntelligence.status = 'unsupportedPlatform';
    await OnDeviceModelConfig.select(OnDeviceModelConfig.defaultModel);
  });

  test(
    'when Apple Intelligence cannot run, a downloaded engine answers',
    () async {
      final downloaded = _Downloaded();
      final router = OnDeviceRuntimeRouter(downloaded);
      final manager = OnDeviceModelManager(router);
      await manager.initialize();
      // As if iOS had said it was available and the user picked it.
      AppleIntelligence.status = 'available';
      await OnDeviceModelConfig.select(kAppleIntelligenceModel);

      // The channel is missing in tests, which surfaces as an error from the
      // Apple call; simulate the "unavailable" path through the hook directly.
      final switched = await router.onAppleUnavailable!.call();
      expect(switched, isTrue);
      expect(manager.inUse.id, 'gemma-4-e2b');
      expect(manager.isReady, isTrue);
      final reply = await router.generateText(
        systemInstruction: 's',
        prompt: 'p',
      );
      expect(reply, contains('やあ'));
      expect(downloaded.replies, 1);
    },
  );

  test('with no downloaded engine, falling back asks for a download', () async {
    final downloaded = _Downloaded()..files.clear();
    final router = OnDeviceRuntimeRouter(downloaded);
    final manager = OnDeviceModelManager(router);
    await manager.initialize();
    AppleIntelligence.status = 'available';
    await OnDeviceModelConfig.select(kAppleIntelligenceModel);
    expect(await router.onAppleUnavailable!.call(), isFalse);
    expect(manager.isReady, isFalse);
    expect(manager.inUse.needsDownload, isTrue);
    // Still listed, so the user sees why it was left.
    expect(OnDeviceModelConfig.options.first.id, kAppleIntelligenceModel.id);
    expect(OnDeviceModelConfig.recommended.needsDownload, isTrue);
  });

  test('Apple Intelligence asked for while preparing is used once ready',
      () async {
    const channel = MethodChannel('tomotomo/apple_intelligence');
    var iosSays = 'notReady';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'status') return iosSays;
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    final manager = OnDeviceModelManager(
      OnDeviceRuntimeRouter(_Downloaded()),
    );
    addTearDown(manager.dispose);
    await manager.initialize();
    AppleIntelligence.status = 'notReady';
    manager.wantApple();
    expect(manager.inUse.id, 'gemma-4-e2b');

    iosSays = 'available';
    AppleIntelligence.status = 'available';
    await manager.refreshAvailability();
    expect(manager.inUse.id, kAppleIntelligenceModel.id);
    expect(manager.isReady, isTrue);
    expect(manager.appleWanted, isFalse);
  });

  test('Apple chosen but not ready at launch: a downloaded engine answers, '
      'and Apple takes over once ready', () async {
    const channel = MethodChannel('tomotomo/apple_intelligence');
    var iosSays = 'notReady';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'status') return iosSays;
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({
      'on_device_model_id': kAppleIntelligenceModel.id,
    });

    final manager = OnDeviceModelManager(
      OnDeviceRuntimeRouter(_Downloaded()),
    );
    addTearDown(manager.dispose);
    await manager.initialize();
    expect(manager.inUse.id, 'gemma-4-e2b');
    expect(manager.isReady, isTrue);
    expect(manager.appleWanted, isTrue);

    iosSays = 'available';
    await manager.refreshAvailability();
    expect(manager.inUse.id, kAppleIntelligenceModel.id);
    expect(manager.isReady, isTrue);
  });

  test('picking another engine stops waiting for Apple', () async {
    const channel = MethodChannel('tomotomo/apple_intelligence');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => 'notReady');
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final downloaded = _Downloaded()..files.add('gemma-4-E4B-it.litertlm');
    final manager = OnDeviceModelManager(OnDeviceRuntimeRouter(downloaded));
    addTearDown(manager.dispose);
    await manager.initialize();
    manager.wantApple();
    await manager.selectModel(OnDeviceModelConfig.byId('gemma-4-e4b'));
    expect(manager.appleWanted, isFalse);
  });

  test('a plain-text reply before a broken object is kept as the reply', () {
    expect(extractJsonObject('こんにちは！ {"notes": [broken')['content'], 'こんにちは！');
  });
}
