import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Safe bottom padding for modal sheets so action buttons never clip behind
/// Android gesture bars, 3-button navbars, or the soft keyboard.
double sheetBottomPadding(BuildContext context, {double min = 20}) {
  final viewInsetsBottom = MediaQuery.viewInsetsOf(context).bottom;
  // Use paddingOf when keyboard is visible so navbar height isn't double-counted.
  final navBottom = viewInsetsBottom > 0
      ? MediaQuery.paddingOf(context).bottom
      : math.max(
          MediaQuery.viewPaddingOf(context).bottom,
          MediaQuery.paddingOf(context).bottom,
        );
  return viewInsetsBottom + math.max(min, navBottom + 16);
}

/// Signature Finora / Ritm palette:
/// - Light: Warm Editorial Cream paper + Deep Carbon ink + Emerald Mint, Honey Gold & Cobalt.
/// - Dark: Deep Carbon Obsidian + Warm Chalk + Electric Mint, Solar Gold & Ice Blue.
/// Zero generic blue-gray box soup; crisp borderless tonal surfaces.
@immutable
class RitmColors extends ThemeExtension<RitmColors> {
  const RitmColors({
    required this.canvas,
    required this.card,
    required this.cardTint,
    required this.border,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.teal,
    required this.tealContainer,
    required this.gold,
    required this.goldBar,
    required this.onGold,
    required this.goldContainer,
    required this.success,
    required this.successContainer,
    required this.warmAccent,
    required this.onWarmAccent,
    required this.warmContainer,
    required this.danger,
    required this.onDanger,
    required this.dangerContainer,
    required this.textPrimary,
    required this.textSecondary,
    required this.dockBg,
    required this.dockBorder,
  });

  final Color canvas;
  final Color card;
  final Color cardTint;
  final Color border;
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color teal;
  final Color tealContainer;
  final Color gold;
  final Color goldBar;
  final Color onGold;
  final Color goldContainer;
  final Color success;
  final Color successContainer;
  final Color warmAccent;
  final Color onWarmAccent;
  final Color warmContainer;
  final Color danger;
  final Color onDanger;
  final Color dangerContainer;
  final Color textPrimary;
  final Color textSecondary;
  final Color dockBg;
  final Color dockBorder;

  static const light = RitmColors(
    canvas: Color(0xFFF4F1EA),
    card: Color(0xFFFFFFFF),
    cardTint: Color(0xFFECE8DF),
    border: Color(0xFFE0DBD0),
    primary: Color(0xFF0A6B4A),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFDDF0E8),
    teal: Color(0xFF1D4ED8),
    tealContainer: Color(0xFFE3ECFD),
    gold: Color(0xFF7D5600),
    goldBar: Color(0xFFC28200), // >= 3.2:1 UI contrast on white/cream
    onGold: Color(0xFF1F1600), // > 5:1 contrast on #C28200
    goldContainer: Color(0xFFFBF0CC),
    success: Color(0xFF0A6B4A),
    successContainer: Color(0xFFDDF0E8),
    warmAccent: Color(0xFFA63F0E), // >= 4.7:1 contrast on warmContainer
    onWarmAccent: Color(0xFFFFFFFF),
    warmContainer: Color(0xFFF7E7DC),
    danger: Color(0xFFB3261E),
    onDanger: Color(0xFFFFFFFF),
    dangerContainer: Color(0xFFF9E4E2),
    textPrimary: Color(0xFF111113),
    textSecondary: Color(0xFF52504A),
    dockBg: Color(0xFF151518),
    dockBorder: Color(0xFF28282E),
  );

  static const dark = RitmColors(
    canvas: Color(0xFF09090B),
    card: Color(0xFF141418),
    cardTint: Color(0xFF1E1E24),
    border: Color(0xFF26262E),
    primary: Color(0xFF39E5A5),
    onPrimary: Color(0xFF042216),
    primaryContainer: Color(0xFF0E2C22),
    teal: Color(0xFF72B8FF),
    tealContainer: Color(0xFF12263B),
    gold: Color(0xFFF5C84C),
    goldBar: Color(0xFFF5C84C),
    onGold: Color(0xFF241900),
    goldContainer: Color(0xFF2C230D),
    success: Color(0xFF39E5A5),
    successContainer: Color(0xFF0E2C22),
    warmAccent: Color(0xFFFFA95C),
    onWarmAccent: Color(0xFF261503),
    warmContainer: Color(0xFF312212),
    danger: Color(0xFFFF827A),
    onDanger: Color(0xFF2A0705), // > 7.5:1 contrast on coral danger
    dangerContainer: Color(0xFF331B1A),
    textPrimary: Color(0xFFF5F3EE),
    textSecondary: Color(0xFF9E9B93),
    dockBg: Color(0xFF1B1B21),
    dockBorder: Color(0xFF2D2D36),
  );

  @override
  RitmColors copyWith({
    Color? canvas,
    Color? card,
    Color? cardTint,
    Color? border,
    Color? primary,
    Color? onPrimary,
    Color? primaryContainer,
    Color? teal,
    Color? tealContainer,
    Color? gold,
    Color? goldBar,
    Color? onGold,
    Color? goldContainer,
    Color? success,
    Color? successContainer,
    Color? warmAccent,
    Color? onWarmAccent,
    Color? warmContainer,
    Color? danger,
    Color? onDanger,
    Color? dangerContainer,
    Color? textPrimary,
    Color? textSecondary,
    Color? dockBg,
    Color? dockBorder,
  }) => RitmColors(
    canvas: canvas ?? this.canvas,
    card: card ?? this.card,
    cardTint: cardTint ?? this.cardTint,
    border: border ?? this.border,
    primary: primary ?? this.primary,
    onPrimary: onPrimary ?? this.onPrimary,
    primaryContainer: primaryContainer ?? this.primaryContainer,
    teal: teal ?? this.teal,
    tealContainer: tealContainer ?? this.tealContainer,
    gold: gold ?? this.gold,
    goldBar: goldBar ?? this.goldBar,
    onGold: onGold ?? this.onGold,
    goldContainer: goldContainer ?? this.goldContainer,
    success: success ?? this.success,
    successContainer: successContainer ?? this.successContainer,
    warmAccent: warmAccent ?? this.warmAccent,
    onWarmAccent: onWarmAccent ?? this.onWarmAccent,
    warmContainer: warmContainer ?? this.warmContainer,
    danger: danger ?? this.danger,
    onDanger: onDanger ?? this.onDanger,
    dangerContainer: dangerContainer ?? this.dangerContainer,
    textPrimary: textPrimary ?? this.textPrimary,
    textSecondary: textSecondary ?? this.textSecondary,
    dockBg: dockBg ?? this.dockBg,
    dockBorder: dockBorder ?? this.dockBorder,
  );

  @override
  RitmColors lerp(ThemeExtension<RitmColors>? other, double t) {
    if (other is! RitmColors) return this;
    return RitmColors(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      card: Color.lerp(card, other.card, t)!,
      cardTint: Color.lerp(cardTint, other.cardTint, t)!,
      border: Color.lerp(border, other.border, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      primaryContainer:
          Color.lerp(primaryContainer, other.primaryContainer, t)!,
      teal: Color.lerp(teal, other.teal, t)!,
      tealContainer: Color.lerp(tealContainer, other.tealContainer, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
      goldBar: Color.lerp(goldBar, other.goldBar, t)!,
      onGold: Color.lerp(onGold, other.onGold, t)!,
      goldContainer: Color.lerp(goldContainer, other.goldContainer, t)!,
      success: Color.lerp(success, other.success, t)!,
      successContainer:
          Color.lerp(successContainer, other.successContainer, t)!,
      warmAccent: Color.lerp(warmAccent, other.warmAccent, t)!,
      onWarmAccent: Color.lerp(onWarmAccent, other.onWarmAccent, t)!,
      warmContainer: Color.lerp(warmContainer, other.warmContainer, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      onDanger: Color.lerp(onDanger, other.onDanger, t)!,
      dangerContainer: Color.lerp(dangerContainer, other.dangerContainer, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      dockBg: Color.lerp(dockBg, other.dockBg, t)!,
      dockBorder: Color.lerp(dockBorder, other.dockBorder, t)!,
    );
  }
}

extension RitmThemeContext on BuildContext {
  RitmColors get ritm =>
      Theme.of(this).extension<RitmColors>() ?? RitmColors.light;
}

class AppTheme {
  const AppTheme._();

  static ThemeData light() => _build(Brightness.light, RitmColors.light);
  static ThemeData dark() => _build(Brightness.dark, RitmColors.dark);

  static ThemeData _build(Brightness brightness, RitmColors c) {
    final isLight = brightness == Brightness.light;
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: c.primary,
      onPrimary: c.onPrimary,
      primaryContainer: c.primaryContainer,
      onPrimaryContainer: c.textPrimary,
      secondary: c.teal,
      onSecondary: isLight ? Colors.white : const Color(0xFF061626),
      secondaryContainer: c.tealContainer,
      onSecondaryContainer: c.textPrimary,
      tertiary: c.warmAccent,
      onTertiary: c.onWarmAccent,
      tertiaryContainer: c.warmContainer,
      onTertiaryContainer: c.textPrimary,
      error: c.danger,
      onError: c.onDanger,
      errorContainer: c.dangerContainer,
      onErrorContainer: c.textPrimary,
      surface: c.card,
      onSurface: c.textPrimary,
      surfaceContainerLowest: c.canvas,
      surfaceContainerLow: c.card,
      surfaceContainer: c.card,
      surfaceContainerHigh: c.cardTint,
      surfaceContainerHighest: c.cardTint,
      onSurfaceVariant: c.textSecondary,
      inverseSurface: c.dockBg,
      onInverseSurface: Colors.white,
      inversePrimary: const Color(0xFF39E5A5),
      outline: c.border,
      outlineVariant: c.border,
    );

    final baseText = (isLight
            ? ThemeData.light().textTheme
            : ThemeData.dark().textTheme)
        .apply(bodyColor: c.textPrimary, displayColor: c.textPrimary);

    // Apply explicit colors AFTER baseText.apply() so secondary tokens are preserved!
    final textTheme = baseText.copyWith(
      displayMedium: TextStyle(
        fontSize: 32,
        fontWeight: FontWeight.w800,
        letterSpacing: -1.0,
        height: 1.08,
        color: c.textPrimary,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      displaySmall: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.7,
        height: 1.12,
        color: c.textPrimary,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      headlineMedium: TextStyle(
        fontSize: 21,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.4,
        color: c.textPrimary,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      headlineSmall: TextStyle(
        fontSize: 18.5,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: c.textPrimary,
      ),
      titleLarge: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.1,
        color: c.textPrimary,
      ),
      titleMedium: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: c.textPrimary,
      ),
      bodyLarge: TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w500,
        height: 1.38,
        color: c.textPrimary,
      ),
      bodyMedium: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: c.textSecondary,
      ),
      bodySmall: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        height: 1.35,
        color: c.textSecondary,
      ),
      labelLarge: TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
        color: c.textPrimary,
      ),
      labelMedium: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.7,
        color: c.textSecondary,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: c.canvas,
      textTheme: textTheme,
      extensions: [c],
      dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: c.canvas,
        foregroundColor: c.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 16,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
          color: c.textPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: c.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.cardTint,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: c.primary, width: 1.8),
        ),
        labelStyle: TextStyle(fontSize: 14.5, color: c.textSecondary),
        hintStyle: TextStyle(fontSize: 14.5, color: c.textSecondary),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          minimumSize: const Size(48, 50),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          elevation: 0,
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: c.cardTint,
          foregroundColor: c.textPrimary,
          minimumSize: const Size(48, 48),
          side: BorderSide.none,
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.cardTint,
        selectedColor: c.primaryContainer,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        labelStyle: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: c.textPrimary,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.dockBg,
        actionTextColor: const Color(0xFF39E5A5),
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
    );
  }
}
