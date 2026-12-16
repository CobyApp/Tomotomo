import 'package:image_cropper/image_cropper.dart';

/// Opens the native crop UI on [sourcePath], locked to a square (every image
/// the app crops is a round avatar). Returns the cropped file path, or null if
/// the user cancelled.
Future<String?> cropImagePath(String sourcePath) async {
  final cropped = await ImageCropper().cropImage(
    sourcePath: sourcePath,
    aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
    uiSettings: [
      IOSUiSettings(
        aspectRatioLockEnabled: true,
        resetAspectRatioEnabled: false,
        rotateButtonsHidden: false,
      ),
      AndroidUiSettings(lockAspectRatio: true, hideBottomControls: false),
    ],
  );
  return cropped?.path;
}
