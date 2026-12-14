import 'package:shared_preferences/shared_preferences.dart';

import 'apple_intelligence.dart';

/// Which chat template a model speaks. The runtime maps it to flutter_gemma's
/// ModelType; on iOS the prompt is formatted by hand from it.
enum OnDeviceModelFamily {
  gemma4,
  qwen,
  qwen3,

  /// Apple Intelligence: built into iOS, run by the system, not LiteRT-LM.
  apple,
}

/// One downloadable chat model, all run by the same LiteRT-LM engine.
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
    this.family = OnDeviceModelFamily.gemma4,
  });

  final String id;
  final OnDeviceModelFamily family;

  /// Product name, the same in every language.
  final String name;

  /// AppStrings key of the one-line description shown in the list.
  final String descriptionKey;
  final String version;
  final String fileName;
  final int byteCount;
  final String sha256;
  final String downloadUri;

  /// False for Apple Intelligence, which iOS provides.
  bool get needsDownload => byteCount > 0;

  /// "2.6" — decimal GB, one place, for "about {size}GB" strings.
  String get sizeGb => (byteCount / 1000000000).toStringAsFixed(1);
}

/// Built into iOS 26 on iPhones that support Apple Intelligence. Listed only
/// there, first, and the default there: chats work without a download.
const kAppleIntelligenceModel = OnDeviceModelOption(
  id: 'apple-intelligence',
  name: 'Apple Intelligence',
  descriptionKey: 'modelOptAppleDesc',
  version: 'apple-foundation-model',
  fileName: '',
  byteCount: 0,
  sha256: '',
  downloadUri: '',
  family: OnDeviceModelFamily.apple,
);

/// Shown lightest first. The default is not the first: see [kDefaultModelId].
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

/// Taken off the list: on a phone they answered in the wrong language and
/// could not write the study note, so every reply failed. Kept to find and
/// delete their files on phones that downloaded them.
const kRetiredModels = <OnDeviceModelOption>[
  // The smallest that still holds a conversation in ko/ja/zh, for phones with
  // little space or memory. Too small to be reliable at the study note's
  // JSON; the description says so.
  OnDeviceModelOption(
    id: 'qwen3-0.6b',
    name: 'Qwen3 0.6B',
    descriptionKey: 'modelOptQwen3Desc',
    version: 'qwen3-0.6b@8d42ab5',
    fileName: 'Qwen3-0.6B.litertlm',
    byteCount: 613722264,
    sha256: 'c5f39b4191926786c3e6668b62af4d6eb15248dfc7a5348252a9b406f33f2108',
    downloadUri:
        'https://huggingface.co/litert-community/Qwen3-0.6B/resolve/'
        '8d42ab5f1db14cad987fac57aeb17d070f9e180d/Qwen3-0.6B.litertlm',
    family: OnDeviceModelFamily.qwen3,
  ),
  // Ungated (Gemma 3 1B needs a Hugging Face login to download), multilingual,
  // and under two thirds the size of E2B. Weaker at the study note's JSON, so
  // offered for low-storage phones rather than as the default.
  OnDeviceModelOption(
    id: 'qwen2.5-1.5b',
    name: 'Qwen2.5 1.5B',
    descriptionKey: 'modelOptQwenDesc',
    version: 'qwen2.5-1.5b-instruct-q8@60257f9',
    fileName: 'Qwen2.5-1.5B-Instruct_multi-prefill-seq_q8_ekv4096.litertlm',
    byteCount: 1597922856,
    sha256: 'c4a9b7289365ab80fe599b844b77ad253eb3c53fb0e5d963d699146a6f01255e',
    downloadUri:
        'https://huggingface.co/litert-community/'
        'Qwen2.5-1.5B-Instruct/resolve/'
        '60257f9f1d00ca1f24cc5ce3b829b4139be1ca2b/'
        'Qwen2.5-1.5B-Instruct_multi-prefill-seq_q8_ekv4096.litertlm',
    family: OnDeviceModelFamily.qwen,
  ),
];

/// Gemma 4 E2B: what every install had before the choice existed, and the
/// best balance of size and answer quality.
const kDefaultModelId = 'gemma-4-e2b';

/// The model the app downloads and runs: the user's choice, else
/// [kDefaultModelId]. Read everywhere through these getters, so switching it
/// switches the file the runtime looks for.
abstract final class OnDeviceModelConfig {
  static const _prefKey = 'on_device_model_id';

  static OnDeviceModelOption _current = byId(kDefaultModelId);
  static OnDeviceModelOption get defaultModel => byId(kDefaultModelId);
  static OnDeviceModelOption get current => _current;

  static String get version => _current.version;
  static String get fileName => _current.fileName;
  static int get byteCount => _current.byteCount;
  static String get sha256 => _current.sha256;
  static Uri get downloadUri => Uri.parse(_current.downloadUri);
  static String get sizeGb => _current.sizeGb;

  /// What the list offers on this device: Apple Intelligence first where the
  /// iPhone supports it, then the downloadable models.
  static List<OnDeviceModelOption> get options => [
    if (AppleIntelligence.isSupported) kAppleIntelligenceModel,
    ...kOnDeviceModels,
  ];

  static OnDeviceModelOption byId(String? id) {
    if (id == kAppleIntelligenceModel.id && AppleIntelligence.isSupported) {
      return kAppleIntelligenceModel;
    }
    return kOnDeviceModels.firstWhere(
      (m) => m.id == id,
      orElse: () => kOnDeviceModels.firstWhere((m) => m.id == kDefaultModelId),
    );
  }

  /// False until the user picks a model (or one is picked for them and
  /// saved). Installs from before the choice existed have none.
  static bool hasSavedChoice = false;

  /// Physical RAM, read once at [load]; null where unknown (tests, desktop).
  static int? memoryBytes;

  /// The model that suits this phone: Apple Intelligence where it runs,
  /// which needs no download; else the largest that fits in its memory.
  /// Shown with a "recommended" badge and picked when nothing is chosen.
  static OnDeviceModelOption get recommended {
    if (AppleIntelligence.isAvailable) return kAppleIntelligenceModel;
    final gb = (memoryBytes ?? 0) / (1 << 30);
    // E4B wants room beside the app and iOS; phones under ~10 GB slow down.
    if (gb >= 10.5) return byId('gemma-4-e4b');
    return byId(kDefaultModelId);
  }

  /// All offered models, the recommended first, then from the default
  /// outward: the order to fall back in.
  static List<OnDeviceModelOption> get byPreference {
    final rec = recommended;
    return [
      rec,
      ...[
        byId(kDefaultModelId),
        ...options.reversed,
      ].where((o) => o.id != rec.id),
    ].fold<List<OnDeviceModelOption>>(
      [],
      (list, o) => list.any((x) => x.id == o.id) ? list : (list..add(o)),
    );
  }

  /// Restores the saved choice. With nothing saved, [recommended], so a
  /// phone with Apple Intelligence chats at once without a download.
  static Future<void> load() async {
    await AppleIntelligence.refreshStatus();
    memoryBytes ??= await AppleIntelligence.physicalMemory();
    try {
      final prefs = await SharedPreferences.getInstance();
      var saved = prefs.getString(_prefKey);
      // A model taken off the list counts as no choice: the phone gets the
      // recommended one (Apple Intelligence where it runs) instead.
      if (kRetiredModels.any((m) => m.id == saved)) saved = null;
      hasSavedChoice = saved != null;
      _current = saved == null ? recommended : byId(saved);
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
