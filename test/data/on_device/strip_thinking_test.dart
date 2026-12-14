import 'package:aichat/data/on_device/flutter_gemma_ai_runtime.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an empty think block before the JSON is dropped', () {
    expect(
      FlutterGemmaAiRuntime.stripThinking('<think>\n\n</think>\n\n{"a":1}'),
      '{"a":1}',
    );
  });

  test('a think block that never closed leaves nothing', () {
    expect(FlutterGemmaAiRuntime.stripThinking('<think>hmm, let me'), '');
  });

  test('plain replies pass through', () {
    expect(FlutterGemmaAiRuntime.stripThinking(' {"a":1} '), '{"a":1}');
  });
}
