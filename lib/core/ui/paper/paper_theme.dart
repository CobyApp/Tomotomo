import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../di/injection.dart';
import '../../locale/languages.dart';
import 'paper_tokens.dart';

/// Font fallback stack for display text in [language] (null = the app UI
/// language). Exposed so styles built from the theme's text slots can opt into
/// the right stack for text whose language differs from the UI — see
/// [cuteDisplay] for why Chinese needs a different one.
List<String> cuteDisplayFallback(String? language) =>
    normalizeLang(language ?? appLanguageCode) == 'zh'
    ? const ['Pretendard']
    : const ['CuteJp', 'Pretendard'];

/// Body font for [language] (null = the app UI language), or null to let the
/// platform choose.
///
/// Pretendard carries the whole Hangul syllabary and both kana, but **no Han at
/// all** — measured: 0 of 20,992 CJK ideographs. Japanese runs 30–50% kanji, so
/// every Japanese sentence in the app was drawn in two typefaces at once, kana
/// from Pretendard and kanji from whatever the platform substituted. Not an edge
/// case: the primary language, every screen.
///
/// Japanese therefore uses the platform font (Hiragino Sans on iOS, Noto Sans
/// CJK on Android), which covers kana and kanji in one consistent face and costs
/// no bundle size. The brand voice stays in the display font — [cuteDisplay]
/// still uses M PLUS Rounded 1c for Japanese titles and the wordmark.
///
/// Korean and English keep Pretendard, which covers them fully. Chinese already
/// resolves entirely to the platform font, since it is all Han and Pretendard
/// has none — consistent already, so nothing changes there.
String? bodyFontFamily([String? language]) =>
    normalizeLang(language ?? appLanguageCode) == 'ja' ? null : 'Pretendard';

/// Cute display text style: Korean via Do Hyeon (CuteKo), Japanese kana/kanji
/// via M PLUS Rounded 1c (CuteJp), falling back to Pretendard for anything else.
///
/// [language] is the language of the TEXT itself, not of the UI — a Chinese
/// friend's name is Chinese even in a Korean UI. Chinese skips CuteJp because
/// that font is Japanese and covers only part of the Simplified set, so a word
/// came out half in a rounded Japanese face and half in the system face: 这个
/// rendered 这 from the system font and 个 from CuteJp, 学习 the other way
/// round. Neither CuteKo nor Pretendard has any Han at all, so dropping CuteJp
/// sends every Han character to the system font — consistent, and with the
/// correct Simplified shapes. Latin and digits still come from CuteKo.
TextStyle cuteDisplay({
  double? fontSize,
  FontWeight? fontWeight,
  Color? color,
  String? language,
}) {
  // Soft minimal: headings use the same face as body text, set bold with a
  // little negative tracking, instead of the rounded display fonts. The name
  // is kept so the many call sites need no change.
  return TextStyle(
    fontFamily: bodyFontFamily(language),
    fontFamilyFallback: const ['Pretendard'],
    fontSize: fontSize,
    fontWeight: fontWeight == null
        ? null
        : (fontWeight.value > FontWeight.w700.value ? FontWeight.w700 : fontWeight),
    color: color,
    letterSpacing: -0.3,
  );
}

/// PAPER-CARTOON theme: light + dark [ThemeData], both driven by [PaperColors].
abstract final class PaperTheme {
  static ThemeData get light => _build(Brightness.light, PaperColors.light);
  static ThemeData get dark => _build(Brightness.dark, PaperColors.dark);

  static ThemeData _build(Brightness brightness, PaperColors colors) {
    // Label colour for anything filled with coralDeep (primary button,
    // snackbar). Measured, not assumed: white on the light fill is 4.6:1, but
    // white on the DARK fill was only 3.0:1 — below AA and below even the 3:1
    // large-text floor — while a near-black label on it is 6.6:1. The old code
    // used white in both and asserted in a comment that both passed AA.
    final onCoralDeep = brightness == Brightness.dark
        ? const Color(0xFF0E0620)
        : Colors.white;
    final scheme = ColorScheme.fromSeed(
      seedColor: colors.coral,
      brightness: brightness,
      surface: colors.card,
    ).copyWith(
      primary: colors.coral,
      onPrimary: onCoralDeep,
      surface: colors.card,
      onSurface: colors.ink,
      onSurfaceVariant: colors.inkSoft,
      // A clear red for destructive actions, apart from the purple accent.
      error: brightness == Brightness.dark
          ? const Color(0xFFFF8A93)
          : const Color(0xFFD03B4A),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: bodyFontFamily(),
      // InkSparkle uses a shader path that has triggered EXC_BAD_ACCESS on some iOS devices (Skia).
      splashFactory: InkRipple.splashFactory,
      scaffoldBackgroundColor: colors.paperBg,
      extensions: [colors],
      colorScheme: scheme,
      dividerColor: colors.cardEdge,
      // Soft fade + gentle zoom on Android. iOS and macOS keep the platform
      // slide: its builder is what adds the edge-swipe back gesture, and the
      // custom transition had silently removed it.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: _PaperPageTransitions(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        // Transparent bars over a light ground: pick the status bar icons from
        // the theme, not from the (transparent) bar colour.
        systemOverlayStyle: brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        backgroundColor: Colors.transparent,
        foregroundColor: colors.ink,
        titleTextStyle: cuteDisplay(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: colors.ink,
        ),
      ),
      cardTheme: CardThemeData(
        color: colors.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PaperRadii.card),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 64,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        backgroundColor: colors.card,
        indicatorColor: colors.coral.withValues(alpha: 0.16),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: bodyFontFamily(),
            fontSize: 11,
            letterSpacing: 0.2,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? colors.coral : colors.inkSoft,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: selected ? colors.coral : colors.inkSoft,
          );
        }),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.card,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      // Floating paper toast (replaces Flutter's default brown inverse-surface
      // snackbar). No close X by default: short toasts go away by themselves,
      // and an X on "Saved." was clutter. Long ones can opt in.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.ink,
        elevation: 4,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        contentTextStyle: TextStyle(
          fontFamily: bodyFontFamily(),
          color: colors.paperBg,
          fontWeight: FontWeight.w500,
          fontSize: 14,
        ),
        actionTextColor: colors.paperBg,
        showCloseIcon: false,
        closeIconColor: colors.paperBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          backgroundColor: colors.coralDeep,
          foregroundColor: onCoralDeep,
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(PaperRadii.button),
          ),
          textStyle: TextStyle(
            fontFamily: bodyFontFamily(),
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.card,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PaperRadii.button),
          borderSide: BorderSide(color: colors.cardEdge),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PaperRadii.button),
          borderSide: BorderSide(color: colors.cardEdge),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PaperRadii.button),
          borderSide: BorderSide(color: colors.coral, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(PaperRadii.button),
          borderSide: BorderSide(color: scheme.error),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 16,
        ),
        hintStyle: TextStyle(fontFamily: bodyFontFamily(), color: colors.inkSoft),
      ),
      textTheme: TextTheme(
        displayLarge: TextStyle(fontFamily: bodyFontFamily(), color: colors.ink),
        displayMedium: TextStyle(fontFamily: bodyFontFamily(), color: colors.ink),
        displaySmall: TextStyle(fontFamily: bodyFontFamily(), color: colors.ink),
        headlineLarge: cuteDisplay(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          color: colors.ink,
        ),
        headlineMedium: cuteDisplay(
          fontSize: 26,
          fontWeight: FontWeight.w700,
          color: colors.ink,
        ),
        headlineSmall: cuteDisplay(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: colors.ink,
        ),
        titleLarge: cuteDisplay(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: colors.ink,
        ),
        titleMedium: cuteDisplay(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: colors.ink,
        ),
        titleSmall: TextStyle(
          fontFamily: bodyFontFamily(),
          fontWeight: FontWeight.w600,
          color: colors.ink,
        ),
        bodyLarge: TextStyle(
          fontFamily: bodyFontFamily(),
          fontSize: 15,
          height: 1.4,
          color: colors.ink,
        ),
        bodyMedium: TextStyle(
          fontFamily: bodyFontFamily(),
          fontSize: 14,
          height: 1.4,
          color: colors.ink,
        ),
        bodySmall: TextStyle(
          fontFamily: bodyFontFamily(),
          fontSize: 14,
          height: 1.4,
          color: colors.ink,
        ),
        labelLarge: TextStyle(
          fontFamily: bodyFontFamily(),
          fontWeight: FontWeight.w700,
          color: colors.ink,
        ),
        labelMedium: TextStyle(fontFamily: bodyFontFamily(), color: colors.ink),
        // Secondary/caption use — matches Material's onSurfaceVariant pattern.
        labelSmall: TextStyle(fontFamily: bodyFontFamily(), color: colors.inkSoft),
      ),
    );
  }
}

/// Soft app-wide route transition: the incoming page fades in while gently
/// zooming from 97% — calmer than a hard platform slide and on-brand for the
/// cute paper look. Applied via [ThemeData.pageTransitionsTheme].
class _PaperPageTransitions extends PageTransitionsBuilder {
  const _PaperPageTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
        child: child,
      ),
    );
  }
}
