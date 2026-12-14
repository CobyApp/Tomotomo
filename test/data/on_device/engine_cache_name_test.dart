import 'package:aichat/data/on_device/flutter_gemma_ai_runtime.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const model = 'gemma-4-E2B-it.litertlm';

  test('the engine cache files left after deleting E2B are matched', () {
    // Names as found in a simulator's Application Support after a delete.
    for (final name in [
      'gemma-4-E2B-it.litertlm_1797177167_2588147712_mldrift_weight_cache.bin',
      'gemma-4-E2B-it.litertlm_1797177167_2588147712_mldrift_program_cache.bin',
      'gemma-4-E2B-it.litertlm.xnnpack_cache_1797177167_2588147712',
      'gemma-4-E2B-it.litertlm.mtp_drafter.xnnpack_cache_1797177167_2588147712',
    ]) {
      expect(
        FlutterGemmaAiRuntime.isEngineCacheFor(name, model),
        isTrue,
        reason: name,
      );
    }
  });

  test('the model itself and other models are left alone', () {
    expect(FlutterGemmaAiRuntime.isEngineCacheFor(model, model), isFalse);
    expect(
      FlutterGemmaAiRuntime.isEngineCacheFor(
        'gemma-4-E4B-it.litertlm.xnnpack_cache_1_2',
        model,
      ),
      isFalse,
    );
    expect(
      FlutterGemmaAiRuntime.isEngineCacheFor('shared_prefs.plist', model),
      isFalse,
    );
  });
}
