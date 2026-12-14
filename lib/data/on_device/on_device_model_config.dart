import 'package:shared_preferences/shared_preferences.dart';

/// One downloadable chat model. Every option runs on the same engine
/// (LiteRT-LM, Gemma 4 chat template), so only the file differs.
class OnDeviceModelOption {
  const OnDeviceModelOption({
    required this.id,
    required this.name,
    required this.descriptionKey,
    required this.version,
    required this.fileName,
    required this.byteCount,
    required this.sha256,
    required this.downloadUri,
  });

  final String id;

  /// Product name, the same in every language.
  final String name;

  /// AppStrings key of the one-line description shown in the list.
  final String descriptionKey;
  final String version;
  final String fileName;
  final int byteCount;
  final String sha256;
  final String downloadUri;

  /// "2.6" — decimal GB, one place, for "about {size}GB" strings.
  String get sizeGb => (byteCount / 1000000000).toStringAsFixed(1);
}

const kOnDeviceModels = <OnDeviceModelOption>[
  OnDeviceModelOption(
    id: 'gemma-4-e2b',
    name: 'Gemma 4 E2B',
    descriptionKey: 'modelOptE2bDesc',
    version: 'gemma-4-e2b-it@9262660',
    fileName: 'gemma-4-E2B-it.litertlm',
    byteCount: 2588147712,
    sha256: '181938105e0eefd105961417e8da75903eacda102c4fce9ce90f50b97139a63c',
    downloadUri:
        'https://huggingface.co/litert-community/'
        'gemma-4-E2B-it-litert-lm/resolve/'
        '9262660a1676eed6d0c477ab1a86344430854664/'
        'gemma-4-E2B-it.litertlm',
  ),
  OnDeviceModelOption(
    id: 'gemma-4-e4b',
    name: 'Gemma 4 E4B',
    descriptionKey: 'modelOptE4bDesc',
    version: 'gemma-4-e4b-it@f254b5b',
    fileName: 'gemma-4-E4B-it.litertlm',
    byteCount: 3659530240,
    sha256: '0b2a8980ce155fd97673d8e820b4d29d9c7d99b8fa6806f425d969b145bd52e0',
    downloadUri:
        'https://huggingface.co/litert-community/'
        'gemma-4-E4B-it-litert-lm/resolve/'
        'f254b5ba6e36f7d89cc7892e268e9877bc20f0a0/'
        'gemma-4-E4B-it.litertlm',
  ),
];

/// The model the app downloads and runs: the user's choice, else the first
/// (lightest) option. Read everywhere through these getters, so switching it
/// switches the file the runtime looks for.
abstract final class OnDeviceModelConfig {
  static const _prefKey = 'on_device_model_id';

  static OnDeviceModelOption _current = kOnDeviceModels.first;
  static OnDeviceModelOption get current => _current;

  static String get version => _current.version;
  static String get fileName => _current.fileName;
  static int get byteCount => _current.byteCount;
  static String get sha256 => _current.sha256;
  static Uri get downloadUri => Uri.parse(_current.downloadUri);
  static String get sizeGb => _current.sizeGb;

  static OnDeviceModelOption byId(String? id) => kOnDeviceModels.firstWhere(
    (m) => m.id == id,
    orElse: () => kOnDeviceModels.first,
  );

  /// Restores the saved choice. Installs from before the choice existed have
  /// nothing saved and keep the first option, which is the model they have.
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _current = byId(prefs.getString(_prefKey));
    } catch (_) {}
  }

  static Future<void> select(OnDeviceModelOption option) async {
    _current = option;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, option.id);
    } catch (_) {}
  }
}
