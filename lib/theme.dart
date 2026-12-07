// lib/theme.dart
//
// ScamShield's design system.
//
// ── Who this is for ──────────────────────────────────────────────────────────
// Someone in India who has just received a text about their bank account, a
// parcel, a KYC update or a prize, and whose pulse is up. Many of them are
// older, many read Hindi or Marathi as well as English, and most have never
// opened a "security app". The app has to feel like the counter at their bank
// branch: calm, official, plain. Not like a hacking console (the first theme)
// and not like a phone's settings screen (the second, an all-black Apple
// imitation with white buttons, which carried no identity and was hard to
// read for older eyes in daylight).
//
// ── Token plan ───────────────────────────────────────────────────────────────
// Colour (six names, everything else is a tint of these):
//   Ink     #0F1E36  text, and the brand. A deep navy that reads as black in a
//                    paragraph but warmer than pure black on a light ground.
//   Paper   #F3F5F8  the background. A cool, faint blue-grey: daylight-
//                    readable, and quieter than white for long lists.
//   Shield  #1F45B5  the one interactive colour. Every button, link and
//                    switch that you can press is this blue, and nothing that
//                    you can't press is. Blue is what Indian banks and payment
//                    apps use for "official", which is the feeling we want.
//   Safe    #0E7A4F  ┐
//   Careful #9C5300  ├ verdicts only. Never decoration, never a section
//   Scam    #C4241C  ┘ colour, never an icon tint for flavour.
//
// Type: IBM Plex Sans, with IBM Plex Sans Devanagari as its fallback so Hindi
// and Marathi are set in the same family instead of a mismatched system font.
// Plex was drawn for an institution (IBM) and reads as dependable and exact;
// its slightly squared curves keep it from looking like every other app.
// Four sizes and two weights do all the work: 30 for the one big thing on a
// screen, 20 for titles, 16 for everything you read or press, 13 for meta.
// Regular (400) and SemiBold (600).
//
// Layout: one column, a plain title at the top, content in grouped white
// panels on Paper with a hairline edge (no drop shadows, no glows), and one
// full-width primary button per screen, placed where a thumb reaches it.
//
// Principles:
//  1. Blue means "press this". Green, amber and red mean a verdict.
//  2. One primary action per screen.
//  3. Nothing anyone needs to read is smaller than 16. Numbers are explained
//     in words ("Risk 92 out of 100"), never left as a bare score.
//  4. The verdict is the loudest thing in the app. It is the only place a
//     large area is filled with saturated colour, so nothing competes with it.
//  5. Stillness. Motion happens when something changes, never on a loop.
//
// ── A note on the AppColors API ──────────────────────────────────────────────
// The token names below are kept from the earlier themes on purpose: around a
// thousand references across the screens point at them, so changing the
// values here restyles the whole app without touching every call site.

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppColors {
  // ── Neutrals ──────────────────────────────────────────────────────────────
  /// Paper: the app background.
  static const Color background = Color(0xFFF3F5F8);

  /// Raised surfaces: panels, sheets, inputs.
  static const Color surface = Color(0xFFFFFFFF);

  /// Rule: hairlines, panel edges, dividers, disabled fills, quiet tiles.
  static const Color surfaceLight = Color(0xFFE2E7EE);

  /// Ink. 15:1 on Paper.
  static const Color textPrimary = Color(0xFF0F1E36);

  /// Slate: secondary text. 5.6:1 on Paper, 6.1:1 on white.
  static const Color textSecondary = Color(0xFF56627A);

  // ── Interactive ───────────────────────────────────────────────────────────
  /// Shield blue. 8:1 against white, so white labels on it and blue text on
  /// white both pass comfortably.
  static const Color primary = Color(0xFF1F45B5);

  /// Text and icons placed on a [primary] fill.
  static const Color onPrimary = Color(0xFFFFFFFF);

  /// Kept for older call sites that asked for "a second interactive tone":
  /// there is only one now.
  static const Color accent = primary;

  /// A faint wash of the interactive colour, for selected states and the
  /// tiles behind icons that belong to something tappable.
  static const Color primaryWash = Color(0xFFE8EDFA);

  // ── Verdict colours: reserved ─────────────────────────────────────────────
  // Each passes 4.5:1 with white text on top and as text on its own wash.
  // Everywhere they appear they are paired with a word and a distinct icon,
  // so the meaning survives colour blindness and greyscale.
  static const Color success = Color(0xFF0E7A4F); // safe
  static const Color warning = Color(0xFF9C5300); // be careful
  static const Color danger = Color(0xFFC4241C); // scam

  static const Color successWash = Color(0xFFE6F4ED);
  static const Color warningWash = Color(0xFFFCF1E2);
  static const Color dangerWash = Color(0xFFFCEAE8);

  /// Text placed on a solid verdict fill.
  static const Color onVerdict = Color(0xFFFFFFFF);
}

/// Spacing: a 4/8 grid. Related things sit 8–12 apart, groups 24–32 apart.
class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double huge = 40;

  /// Standard screen gutter.
  static const double screen = 20;
}

/// Corner radii. Modest on purpose: big pillowy corners read as a toy, and
/// this is the app you show a bank message to.
class AppRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double pill = 999;
}

/// Motion. Short, eased, and only ever triggered by something changing.
class AppMotion {
  static const Duration fast = Duration(milliseconds: 140);
  static const Duration normal = Duration(milliseconds: 220);
  static const Curve curve = Curves.easeOutCubic;
}

// ── Type system ──────────────────────────────────────────────────────────────

const String kFontFamily = 'IBM Plex Sans';
const List<String> kFontFallback = ['IBM Plex Sans Devanagari'];

/// The four sizes.
class AppType {
  static const double display = 30;
  static const double title = 20;
  static const double body = 16;
  static const double small = 13;
}

TextStyle _style(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = AppColors.textPrimary,
  double? height,
}) {
  return TextStyle(
    fontFamily: kFontFamily,
    fontFamilyFallback: kFontFallback,
    fontSize: size,
    fontWeight: weight,
    color: color,
    // Plex is drawn with generous spacing; only the display size wants it
    // pulled in, so a big headline reads as one shape.
    letterSpacing: size >= AppType.display ? -0.6 : (size >= 20 ? -0.2 : 0),
    height: height,
  );
}

/// Named roles, so a screen asks for "a title" rather than picking a size.
class AppText {
  /// The one big thing on a screen: a verdict, a hero question.
  static TextStyle get display =>
      _style(AppType.display, weight: FontWeight.w600, height: 1.15);

  /// Screen titles.
  static TextStyle get title =>
      _style(AppType.title, weight: FontWeight.w600, height: 1.25);

  /// Panel and section titles.
  static TextStyle get heading =>
      _style(AppType.title, weight: FontWeight.w600, height: 1.25);

  /// Row titles, button labels.
  static TextStyle get subheading =>
      _style(AppType.body, weight: FontWeight.w600, height: 1.35);

  /// Default reading size.
  static TextStyle get body => _style(AppType.body, height: 1.5);

  static TextStyle get bodyMuted =>
      _style(AppType.body, color: AppColors.textSecondary, height: 1.5);

  /// Supporting copy under a row title.
  static TextStyle get secondary =>
      _style(14, color: AppColors.textSecondary, height: 1.45);

  /// Section labels: sentence case, SemiBold, muted.
  static TextStyle get label => _style(
    AppType.small,
    weight: FontWeight.w600,
    color: AppColors.textSecondary,
  );

  /// Timestamps, counts, meta.
  static TextStyle get caption =>
      _style(AppType.small, color: AppColors.textSecondary, height: 1.4);
}

TextTheme _textTheme() {
  return TextTheme(
    displayLarge: _style(AppType.display, weight: FontWeight.w600),
    displayMedium: _style(AppType.display, weight: FontWeight.w600),
    displaySmall: _style(AppType.display, weight: FontWeight.w600),
    headlineLarge: _style(AppType.display, weight: FontWeight.w600),
    headlineMedium: _style(AppType.title, weight: FontWeight.w600),
    headlineSmall: _style(AppType.title, weight: FontWeight.w600),
    titleLarge: _style(AppType.title, weight: FontWeight.w600),
    titleMedium: _style(AppType.body, weight: FontWeight.w600),
    titleSmall: _style(AppType.body, weight: FontWeight.w600),
    bodyLarge: _style(AppType.body, height: 1.5),
    bodyMedium: _style(AppType.body, height: 1.5),
    bodySmall: _style(
      AppType.small,
      color: AppColors.textSecondary,
      height: 1.4,
    ),
    labelLarge: _style(AppType.body, weight: FontWeight.w600),
    labelMedium: _style(
      AppType.small,
      weight: FontWeight.w600,
      color: AppColors.textSecondary,
    ),
    labelSmall: _style(AppType.small, color: AppColors.textSecondary),
  );
}

/// Dark status-bar icons on the light ground.
const SystemUiOverlayStyle kSystemOverlay = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: AppColors.surface,
  systemNavigationBarIconBrightness: Brightness.dark,
);

final ThemeData _base = ThemeData(
  brightness: Brightness.light,
  // fontFamily on ThemeData catches the many hardcoded TextStyles across the
  // screens: they merge onto the inherited default style.
  fontFamily: kFontFamily,
  fontFamilyFallback: kFontFallback,
  scaffoldBackgroundColor: AppColors.background,
  colorScheme: const ColorScheme.light(
    primary: AppColors.primary,
    onPrimary: AppColors.onPrimary,
    secondary: AppColors.primary,
    onSecondary: AppColors.onPrimary,
    surface: AppColors.surface,
    onSurface: AppColors.textPrimary,
    onSurfaceVariant: AppColors.textSecondary,
    outline: AppColors.surfaceLight,
    outlineVariant: AppColors.surfaceLight,
    error: AppColors.danger,
    onError: AppColors.onVerdict,
  ),
);

RoundedRectangleBorder _rounded(double r) =>
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));

ThemeData appTheme = _base.copyWith(
  textTheme: _textTheme(),
  splashFactory: InkRipple.splashFactory,
  pageTransitionsTheme: const PageTransitionsTheme(
    builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    },
  ),
  appBarTheme: AppBarTheme(
    backgroundColor: AppColors.background,
    foregroundColor: AppColors.textPrimary,
    surfaceTintColor: Colors.transparent,
    scrolledUnderElevation: 0,
    elevation: 0,
    centerTitle: false,
    systemOverlayStyle: kSystemOverlay,
    iconTheme: const IconThemeData(color: AppColors.textPrimary, size: 24),
    titleTextStyle: _style(AppType.title, weight: FontWeight.w600),
  ),
  bottomNavigationBarTheme: BottomNavigationBarThemeData(
    backgroundColor: AppColors.surface,
    selectedItemColor: AppColors.primary,
    unselectedItemColor: AppColors.textSecondary,
    type: BottomNavigationBarType.fixed,
    elevation: 0,
    selectedLabelStyle: _style(12, weight: FontWeight.w600),
    unselectedLabelStyle: _style(12),
  ),
  cardTheme: CardThemeData(
    color: AppColors.surface,
    elevation: 0,
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      side: const BorderSide(color: AppColors.surfaceLight),
    ),
  ),
  dividerTheme: const DividerThemeData(
    color: AppColors.surfaceLight,
    thickness: 1,
    space: 1,
  ),
  iconTheme: const IconThemeData(color: AppColors.textPrimary),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: AppColors.surface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    // A visible edge: on a light ground a borderless white field on a white
    // panel disappears, and an older user has to be able to find where to type.
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: const BorderSide(color: Color(0xFFC9D1DD)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: const BorderSide(color: Color(0xFFC9D1DD)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: const BorderSide(color: AppColors.primary, width: 2),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: const BorderSide(color: AppColors.danger),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: const BorderSide(color: AppColors.danger, width: 2),
    ),
    prefixIconColor: AppColors.textSecondary,
    suffixIconColor: AppColors.textSecondary,
    labelStyle: _style(AppType.body, color: AppColors.textSecondary),
    floatingLabelStyle: _style(AppType.small, color: AppColors.primary),
    hintStyle: _style(AppType.body, color: AppColors.textSecondary),
  ),
  textSelectionTheme: const TextSelectionThemeData(
    cursorColor: AppColors.primary,
    selectionColor: Color(0x331F45B5),
    selectionHandleColor: AppColors.primary,
  ),
  elevatedButtonTheme: ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      backgroundColor: AppColors.primary,
      foregroundColor: AppColors.onPrimary,
      iconColor: AppColors.onPrimary,
      disabledBackgroundColor: AppColors.surfaceLight,
      disabledForegroundColor: AppColors.textSecondary,
      elevation: 0,
      shadowColor: Colors.transparent,
      // 56: past the 48dp floor, because a mis-tap here costs more than it
      // does in most apps.
      minimumSize: const Size.fromHeight(56),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      shape: _rounded(AppRadius.md),
      textStyle: _style(AppType.body, weight: FontWeight.w600),
    ),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.primary,
      foregroundColor: AppColors.onPrimary,
      minimumSize: const Size.fromHeight(56),
      shape: _rounded(AppRadius.md),
      textStyle: _style(AppType.body, weight: FontWeight.w600),
    ),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      foregroundColor: AppColors.primary,
      iconColor: AppColors.primary,
      backgroundColor: AppColors.surface,
      minimumSize: const Size.fromHeight(56),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      side: const BorderSide(color: Color(0xFFC9D1DD)),
      shape: _rounded(AppRadius.md),
      textStyle: _style(AppType.body, weight: FontWeight.w600),
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      foregroundColor: AppColors.primary,
      minimumSize: const Size(48, 48),
      textStyle: _style(AppType.body, weight: FontWeight.w600),
    ),
  ),
  iconButtonTheme: IconButtonThemeData(
    style: IconButton.styleFrom(
      foregroundColor: AppColors.textPrimary,
      minimumSize: const Size(48, 48),
    ),
  ),
  floatingActionButtonTheme: const FloatingActionButtonThemeData(
    backgroundColor: AppColors.primary,
    foregroundColor: AppColors.onPrimary,
    elevation: 2,
  ),
  snackBarTheme: SnackBarThemeData(
    backgroundColor: AppColors.textPrimary,
    contentTextStyle: _style(15, color: Colors.white, height: 1.4),
    actionTextColor: const Color(0xFFB9C8F5),
    elevation: 2,
    behavior: SnackBarBehavior.floating,
    shape: _rounded(AppRadius.md),
  ),
  dialogTheme: DialogThemeData(
    backgroundColor: AppColors.surface,
    surfaceTintColor: Colors.transparent,
    shape: _rounded(AppRadius.lg),
    titleTextStyle: _style(AppType.title, weight: FontWeight.w600),
    contentTextStyle: _style(
      AppType.body,
      color: AppColors.textSecondary,
      height: 1.5,
    ),
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: AppColors.surface,
    surfaceTintColor: Colors.transparent,
    showDragHandle: false,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
    ),
  ),
  listTileTheme: ListTileThemeData(
    iconColor: AppColors.textPrimary,
    textColor: AppColors.textPrimary,
    titleTextStyle: _style(AppType.body, weight: FontWeight.w600),
    subtitleTextStyle: _style(14, color: AppColors.textSecondary),
  ),
  switchTheme: SwitchThemeData(
    thumbColor: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.selected)
          ? Colors.white
          : const Color(0xFF8A94A6),
    ),
    trackColor: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.selected)
          ? AppColors.primary
          : AppColors.surfaceLight,
    ),
    trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
  ),
  checkboxTheme: CheckboxThemeData(
    fillColor: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.selected)
          ? AppColors.primary
          : Colors.transparent,
    ),
    checkColor: WidgetStateProperty.all(Colors.white),
    side: const BorderSide(color: Color(0xFF8A94A6), width: 1.5),
  ),
  radioTheme: RadioThemeData(
    fillColor: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.selected)
          ? AppColors.primary
          : const Color(0xFF8A94A6),
    ),
  ),
  progressIndicatorTheme: const ProgressIndicatorThemeData(
    color: AppColors.primary,
    linearTrackColor: AppColors.surfaceLight,
  ),
  tabBarTheme: TabBarThemeData(
    labelColor: AppColors.primary,
    unselectedLabelColor: AppColors.textSecondary,
    indicatorColor: AppColors.primary,
    dividerColor: AppColors.surfaceLight,
    labelStyle: _style(15, weight: FontWeight.w600),
    unselectedLabelStyle: _style(15),
  ),
  chipTheme: ChipThemeData(
    backgroundColor: AppColors.surface,
    selectedColor: AppColors.primaryWash,
    side: const BorderSide(color: AppColors.surfaceLight),
    labelStyle: _style(14, weight: FontWeight.w600),
    shape: _rounded(AppRadius.sm),
  ),
);
