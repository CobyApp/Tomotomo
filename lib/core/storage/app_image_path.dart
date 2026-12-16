import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Directories under the app documents dir that hold user-picked images copied
/// out of the photo library. `chat_backgrounds` stays a release or two so the
/// startup sweep can clear out photos from the removed chat-background option.
const List<String> kManagedImageDirs = ['avatars', 'chat_backgrounds'];

/// Where a stored photo path points on this install.
///
/// Photos are saved under the app's Documents directory and their full path is
/// stored with the friend, profile or background. On iOS that directory sits
/// inside a container whose name changes when the app is reinstalled (and on
/// some updates): `/var/mobile/Containers/Data/Application/<UUID>/Documents`.
/// The files move with it, but the stored paths kept the old UUID, so every
/// photo the user picked stopped loading after an install.
abstract final class AppImagePath {
  static String? _documents;

  /// Reads the Documents directory once, before anything shows a photo.
  static Future<void> init() async {
    try {
      _documents = (await getApplicationDocumentsDirectory()).path;
    } catch (e) {
      debugPrint('Documents directory unavailable: $e');
    }
  }

  @visibleForTesting
  static set documentsPath(String? value) => _documents = value;

  /// `avatars/x.jpg` for a path into one of [kManagedImageDirs], whichever
  /// container it was written under; null for anything else.
  static String? managedKey(String path) {
    for (final dir in kManagedImageDirs) {
      if (path.startsWith('$dir/')) return path;
      final at = path.lastIndexOf('/$dir/');
      if (at >= 0) return path.substring(at + 1);
    }
    return null;
  }

  /// The path to open on this install. Web URLs, bundled assets and anything
  /// outside the managed directories come back unchanged.
  static String resolve(String path) {
    if (path.isEmpty || path.startsWith('http') || path.startsWith('assets/')) {
      return path;
    }
    final key = managedKey(path);
    final docs = _documents;
    if (key == null || docs == null) return path;
    return '$docs/$key';
  }
}
