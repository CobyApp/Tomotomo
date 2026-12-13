import 'package:flutter/material.dart';

/// Round friend avatar: the photo when there is one, otherwise the first
/// character of the name on a soft tint picked from the name, so friends stay
/// distinguishable without a photo.
class FriendAvatar extends StatelessWidget {
  const FriendAvatar({
    super.key,
    required this.name,
    this.image,
    this.size = 48,
  });

  final String name;
  final ImageProvider? image;
  final double size;

  // (light tint, light ink, dark tint, dark ink); every ink reads 4.5:1 or
  // better on its tint.
  static const _palettes = [
    (Color(0xFFF1E9FD), Color(0xFF6A32CC), Color(0xFF2E2540), Color(0xFFCDB4FA)),
    (Color(0xFFE6F0FD), Color(0xFF2457B5), Color(0xFF1E2A40), Color(0xFFA9C8F5)),
    (Color(0xFFFDEAF4), Color(0xFFB0175F), Color(0xFF3A2433), Color(0xFFF3A9CB)),
    (Color(0xFFE6F6EF), Color(0xFF1D6B48), Color(0xFF1C3129), Color(0xFF9FD9BD)),
  ];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final trimmed = name.trim();
    final initial = trimmed.isEmpty ? '?' : String.fromCharCodes(trimmed.runes.take(1));
    final palette = _palettes[trimmed.runes.fold<int>(0, (a, b) => a + b) % _palettes.length];
    final tint = dark ? palette.$3 : palette.$1;
    final ink = dark ? palette.$4 : palette.$2;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: image != null
          ? Image(image: image!, width: size, height: size, fit: BoxFit.cover)
          : ExcludeSemantics(
              child: Text(
                initial.toUpperCase(),
                style: TextStyle(
                  fontSize: size * 0.4,
                  fontWeight: FontWeight.w700,
                  color: ink,
                  height: 1,
                ),
              ),
            ),
    );
  }
}
