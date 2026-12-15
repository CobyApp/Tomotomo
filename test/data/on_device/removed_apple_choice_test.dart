import 'package:aichat/data/on_device/on_device_model_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a saved Apple Intelligence choice counts as no choice', () async {
    SharedPreferences.setMockInitialValues({
      'on_device_model_id': kRemovedAppleModelId,
    });
    OnDeviceModelConfig.memoryBytes = 8 << 30;
    await OnDeviceModelConfig.load();
    expect(OnDeviceModelConfig.hasSavedChoice, isFalse);
    expect(OnDeviceModelConfig.current.id, OnDeviceModelConfig.recommended.id);
    expect(
      OnDeviceModelConfig.options.map((o) => o.id),
      isNot(contains(kRemovedAppleModelId)),
    );
  });
}
