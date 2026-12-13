import 'package:flutter/material.dart';

/// App colour tokens (soft minimal). Two schemes (light/dark); components read [PaperColors]
/// from the active [Theme] extension so they adapt to mode automatically.
@immutable
class PaperColors extends ThemeExtension<PaperColors> {
  const PaperColors({
    required this.paperBg,
    required this.card,
    required this.cardEdge,
    required this.hardShadow,
    required this.softShadow,
    required this.ink,
    required this.inkSoft,
    required this.coral,
    required this.coralDeep,
    required this.tape,
    required this.stampBlue,
    required this.grain,
  });

  final Color paperBg, card, cardEdge, hardShadow, softShadow;
  final Color ink, inkSoft, coral, coralDeep, tape, stampBlue, grain;

  // SOFT MINIMAL — off-white lavender ground, white cards lifted by a soft
  // shadow, no outlines. One purple accent (coral == coralDeep, so every old
  // coral→coralDeep gradient renders flat); pink only as a highlight tint.
  // Token names kept for compatibility: cardEdge is now a hairline divider
  // colour and hardShadow is transparent, so the old offset shadows vanish.
  static const light = PaperColors(
    paperBg: Color(0xFFFAF8FC),
    card: Color(0xFFFFFFFF),
    cardEdge: Color(0xFFEEE9F4), // hairline divider / field border
    hardShadow: Color(0x00000000), // retired: offset shadows are invisible
    softShadow: Color(0x0F28143C), // card lift
    ink: Color(0xFF1F1A2E), // 16.6:1 on white
    inkSoft: Color(0xFF6B6478), // 5.6:1 on white
    coral: Color(0xFF7A3FE0), // accent purple, 5.8:1 with white text
    coralDeep: Color(0xFF7A3FE0),
    tape: Color(0xFFFDEAF4), // pink highlight tint
    stampBlue: Color(0xFFF1E9FD), // lavender tint (chips, avatars)
    grain: Color(0x00000000),
  );

  static const dark = PaperColors(
    paperBg: Color(0xFF16121D),
    card: Color(0xFF221C2B),
    cardEdge: Color(0xFF332B3F),
    hardShadow: Color(0x00000000),
    softShadow: Color(0x33000000),
    ink: Color(0xFFF3EFF8),
    inkSoft: Color(0xFFB3ABBF), // 7.9:1 on card
    coral: Color(0xFFB794F6), // light purple, dark labels on fills
    coralDeep: Color(0xFFB794F6),
    tape: Color(0xFF3A2433),
    stampBlue: Color(0xFF2E2540),
    grain: Color(0x00000000),
  );

  @override
  PaperColors copyWith({Color? paperBg, Color? card, Color? cardEdge, Color? hardShadow, Color? softShadow, Color? ink, Color? inkSoft, Color? coral, Color? coralDeep, Color? tape, Color? stampBlue, Color? grain}) {
    return PaperColors(
      paperBg: paperBg ?? this.paperBg,
      card: card ?? this.card,
      cardEdge: cardEdge ?? this.cardEdge,
      hardShadow: hardShadow ?? this.hardShadow,
      softShadow: softShadow ?? this.softShadow,
      ink: ink ?? this.ink,
      inkSoft: inkSoft ?? this.inkSoft,
      coral: coral ?? this.coral,
      coralDeep: coralDeep ?? this.coralDeep,
      tape: tape ?? this.tape,
      stampBlue: stampBlue ?? this.stampBlue,
      grain: grain ?? this.grain,
    );
  }

  @override
  PaperColors lerp(ThemeExtension<PaperColors>? other, double t) {
    if (other is! PaperColors) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return PaperColors(
      paperBg: c(paperBg, other.paperBg), card: c(card, other.card),
      cardEdge: c(cardEdge, other.cardEdge), hardShadow: c(hardShadow, other.hardShadow),
      softShadow: c(softShadow, other.softShadow), ink: c(ink, other.ink),
      inkSoft: c(inkSoft, other.inkSoft), coral: c(coral, other.coral),
      coralDeep: c(coralDeep, other.coralDeep), tape: c(tape, other.tape),
      stampBlue: c(stampBlue, other.stampBlue), grain: c(grain, other.grain),
    );
  }
}

/// Convenience accessor: `context.paper`.
extension PaperColorsX on BuildContext {
  PaperColors get paper => Theme.of(this).extension<PaperColors>() ?? PaperColors.light;
}

abstract final class PaperRadii {
  static const card = 20.0;
  static const button = 14.0;
  static const pill = 999.0;
  static const polaroid = 3.0;
}
