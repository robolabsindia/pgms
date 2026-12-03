import 'package:material_ui/material_ui.dart';

/// Material 3 color tokens extracted from the PGMS Figma Design System
/// Foundation (`62:1904`) and Core Interaction States (`64:1167`).
class AppColors {
  const AppColors._();

  // Brand & seed
  static const brandTeal = Color(0xFF006B5E);
  static const brandTealDark = Color(0xFF004F46);
  static const brandMint = Color(0xFF74F8DC);

  // Light theme Material 3 roles
  static const lightPrimary = Color(0xFF006B5E);
  static const lightOnPrimary = Color(0xFFFFFFFF);
  static const lightPrimaryContainer = Color(0xFF74F8DC);
  static const lightOnPrimaryContainer = Color(0xFF00201B);

  static const lightSecondary = Color(0xFF4A635D);
  static const lightOnSecondary = Color(0xFFFFFFFF);
  static const lightSecondaryContainer = Color(0xFFCCE8E0);
  static const lightOnSecondaryContainer = Color(0xFF062019);

  static const lightTertiary = Color(0xFF426278);
  static const lightOnTertiary = Color(0xFFFFFFFF);
  static const lightTertiaryContainer = Color(0xFFC7E7FF);
  static const lightOnTertiaryContainer = Color(0xFF001E30);

  static const lightError = Color(0xFFBA1A1A);
  static const lightOnError = Color(0xFFFFFFFF);
  static const lightErrorContainer = Color(0xFFFFDAD6);
  static const lightOnErrorContainer = Color(0xFF410002);

  static const lightBackground = Color(0xFFFAFDFB);
  static const lightOnBackground = Color(0xFF191C1B);
  static const lightSurface = Color(0xFFFAFDFB);
  static const lightOnSurface = Color(0xFF191C1B);
  static const lightSurfaceVariant = Color(0xFFDBE5E0);
  static const lightOnSurfaceVariant = Color(0xFF3F4945);
  static const lightOutline = Color(0xFF6F7975);
  static const lightOutlineVariant = Color(0xFFBFC9C4);
  static const lightScrim = Color(0xFF000000);

  // Light surface containers & page neutrals
  static const lightScaffoldBackground = Color(0xFFF4F8F6);
  static const lightCardSurface = Color(0xFFFFFFFF);
  static const lightCardBorder = Color(0xFFD9E2DE);
  static const lightSubtleText = Color(0xFF596460);
  static const lightTonalSurface = Color(0xFFD8F5EC);

  // Dark theme Material 3 roles
  static const darkPrimary = Color(0xFF53DBC0);
  static const darkOnPrimary = Color(0xFF003730);
  static const darkPrimaryContainer = Color(0xFF005047);
  static const darkOnPrimaryContainer = Color(0xFF74F8DC);

  static const darkSecondary = Color(0xFFB1CCC4);
  static const darkOnSecondary = Color(0xFF1C352F);
  static const darkSecondaryContainer = Color(0xFF334B45);
  static const darkOnSecondaryContainer = Color(0xFFCCE8E0);

  static const darkTertiary = Color(0xFFABCBE3);
  static const darkOnTertiary = Color(0xFF113447);
  static const darkTertiaryContainer = Color(0xFF2A4A5F);
  static const darkOnTertiaryContainer = Color(0xFFC7E7FF);

  static const darkError = Color(0xFFFFB4AB);
  static const darkOnError = Color(0xFF690005);
  static const darkErrorContainer = Color(0xFF93000A);
  static const darkOnErrorContainer = Color(0xFFFFDAD6);

  static const darkBackground = Color(0xFF191C1B);
  static const darkOnBackground = Color(0xFFE1E3E0);
  static const darkSurface = Color(0xFF191C1B);
  static const darkOnSurface = Color(0xFFE1E3E0);
  static const darkSurfaceVariant = Color(0xFF3F4945);
  static const darkOnSurfaceVariant = Color(0xFFBFC9C4);
  static const darkOutline = Color(0xFF89938F);
  static const darkOutlineVariant = Color(0xFF3F4945);
  static const darkScrim = Color(0xFF000000);

  // Dark surface containers & card neutrals
  static const darkCardSurface = Color(0xFF222625);
  static const darkCardBorder = Color(0xFF48514E);
  static const darkSubtleText = Color(0xFFA6B2AD);
  static const darkTonalSurface = Color(0xFF1E3731);

  // Semantic state colors (from Core Interaction States)
  static const lightSuccess = Color(0xFF256A3D);
  static const lightOnSuccess = Color(0xFFFFFFFF);
  static const lightSuccessContainer = Color(0xFFD8F2DD);
  static const lightOnSuccessContainer = Color(0xFF256A3D);

  static const lightWarning = Color(0xFF8A5100);
  static const lightOnWarning = Color(0xFFFFFFFF);
  static const lightWarningContainer = Color(0xFFFFE1B5);
  static const lightOnWarningContainer = Color(0xFF8A5100);

  static const darkSuccess = Color(0xFF7CE39E);
  static const darkOnSuccess = Color(0xFF00391B);
  static const darkSuccessContainer = Color(0xFF134E29);
  static const darkOnSuccessContainer = Color(0xFFD8F2DD);

  static const darkWarning = Color(0xFFFFC875);
  static const darkOnWarning = Color(0xFF472800);
  static const darkWarningContainer = Color(0xFF633A00);
  static const darkOnWarningContainer = Color(0xFFFFE1B5);

  static const shadowColor = Color(0xFF001F1A);

  /// Complete Material 3 light [ColorScheme].
  static const lightColorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: lightPrimary,
    onPrimary: lightOnPrimary,
    primaryContainer: lightPrimaryContainer,
    onPrimaryContainer: lightOnPrimaryContainer,
    secondary: lightSecondary,
    onSecondary: lightOnSecondary,
    secondaryContainer: lightSecondaryContainer,
    onSecondaryContainer: lightOnSecondaryContainer,
    tertiary: lightTertiary,
    onTertiary: lightOnTertiary,
    tertiaryContainer: lightTertiaryContainer,
    onTertiaryContainer: lightOnTertiaryContainer,
    error: lightError,
    onError: lightOnError,
    errorContainer: lightErrorContainer,
    onErrorContainer: lightOnErrorContainer,
    surface: lightSurface,
    onSurface: lightOnSurface,
    surfaceDim: Color(0xFFDADDD9),
    surfaceBright: lightSurface,
    surfaceContainerLowest: lightCardSurface,
    surfaceContainerLow: lightScaffoldBackground,
    surfaceContainer: Color(0xFFEEF3F0),
    surfaceContainerHigh: Color(0xFFE5ECE8),
    surfaceContainerHighest: lightSurfaceVariant,
    onSurfaceVariant: lightOnSurfaceVariant,
    outline: lightOutline,
    outlineVariant: lightOutlineVariant,
    shadow: shadowColor,
    scrim: lightScrim,
    inverseSurface: Color(0xFF2E3130),
    onInverseSurface: Color(0xFFEFF1EF),
    inversePrimary: darkPrimary,
    surfaceTint: lightPrimary,
  );

  /// Complete Material 3 dark [ColorScheme].
  static const darkColorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: darkPrimary,
    onPrimary: darkOnPrimary,
    primaryContainer: darkPrimaryContainer,
    onPrimaryContainer: darkOnPrimaryContainer,
    secondary: darkSecondary,
    onSecondary: darkOnSecondary,
    secondaryContainer: darkSecondaryContainer,
    onSecondaryContainer: darkOnSecondaryContainer,
    tertiary: darkTertiary,
    onTertiary: darkOnTertiary,
    tertiaryContainer: darkTertiaryContainer,
    onTertiaryContainer: darkOnTertiaryContainer,
    error: darkError,
    onError: darkOnError,
    errorContainer: darkErrorContainer,
    onErrorContainer: darkOnErrorContainer,
    surface: darkSurface,
    onSurface: darkOnSurface,
    surfaceDim: Color(0xFF111413),
    surfaceBright: Color(0xFF363A39),
    surfaceContainerLowest: Color(0xFF141716),
    surfaceContainerLow: Color(0xFF1D201F),
    surfaceContainer: darkCardSurface,
    surfaceContainerHigh: Color(0xFF2B302E),
    surfaceContainerHighest: darkSurfaceVariant,
    onSurfaceVariant: darkOnSurfaceVariant,
    outline: darkOutline,
    outlineVariant: darkOutlineVariant,
    shadow: shadowColor,
    scrim: darkScrim,
    inverseSurface: darkOnSurface,
    onInverseSurface: darkSurface,
    inversePrimary: lightPrimary,
    surfaceTint: darkPrimary,
  );
}

/// Semantic colors beyond Material 3's core [ColorScheme] roles (success,
/// warning, info, danger, surface borders, and subtle text).
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.success,
    required this.onSuccess,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.warning,
    required this.onWarning,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.info,
    required this.onInfo,
    required this.infoContainer,
    required this.onInfoContainer,
    required this.danger,
    required this.onDanger,
    required this.dangerContainer,
    required this.onDangerContainer,
    required this.subtleText,
    required this.cardBorder,
    required this.tonalSurface,
    required this.pageBackground,
  });

  final Color success;
  final Color onSuccess;
  final Color successContainer;
  final Color onSuccessContainer;

  final Color warning;
  final Color onWarning;
  final Color warningContainer;
  final Color onWarningContainer;

  final Color info;
  final Color onInfo;
  final Color infoContainer;
  final Color onInfoContainer;

  final Color danger;
  final Color onDanger;
  final Color dangerContainer;
  final Color onDangerContainer;

  final Color subtleText;
  final Color cardBorder;
  final Color tonalSurface;
  final Color pageBackground;

  static const light = AppSemanticColors(
    success: AppColors.lightSuccess,
    onSuccess: AppColors.lightOnSuccess,
    successContainer: AppColors.lightSuccessContainer,
    onSuccessContainer: AppColors.lightOnSuccessContainer,
    warning: AppColors.lightWarning,
    onWarning: AppColors.lightOnWarning,
    warningContainer: AppColors.lightWarningContainer,
    onWarningContainer: AppColors.lightOnWarningContainer,
    info: AppColors.lightTertiary,
    onInfo: AppColors.lightOnTertiary,
    infoContainer: AppColors.lightTertiaryContainer,
    onInfoContainer: AppColors.lightOnTertiaryContainer,
    danger: AppColors.lightError,
    onDanger: AppColors.lightOnError,
    dangerContainer: AppColors.lightErrorContainer,
    onDangerContainer: AppColors.lightOnErrorContainer,
    subtleText: AppColors.lightSubtleText,
    cardBorder: AppColors.lightCardBorder,
    tonalSurface: AppColors.lightTonalSurface,
    pageBackground: AppColors.lightScaffoldBackground,
  );

  static const dark = AppSemanticColors(
    success: AppColors.darkSuccess,
    onSuccess: AppColors.darkOnSuccess,
    successContainer: AppColors.darkSuccessContainer,
    onSuccessContainer: AppColors.darkOnSuccessContainer,
    warning: AppColors.darkWarning,
    onWarning: AppColors.darkOnWarning,
    warningContainer: AppColors.darkWarningContainer,
    onWarningContainer: AppColors.darkOnWarningContainer,
    info: AppColors.darkTertiary,
    onInfo: AppColors.darkOnTertiary,
    infoContainer: AppColors.darkTertiaryContainer,
    onInfoContainer: AppColors.darkOnTertiaryContainer,
    danger: AppColors.darkError,
    onDanger: AppColors.darkOnError,
    dangerContainer: AppColors.darkErrorContainer,
    onDangerContainer: AppColors.darkOnErrorContainer,
    subtleText: AppColors.darkSubtleText,
    cardBorder: AppColors.darkCardBorder,
    tonalSurface: AppColors.darkTonalSurface,
    pageBackground: AppColors.darkBackground,
  );

  /// Returns the registered [AppSemanticColors] from [Theme], falling back to
  /// [light] or [dark] by brightness when used inside an un-themed test app.
  static AppSemanticColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppSemanticColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  AppSemanticColors copyWith({
    Color? success,
    Color? onSuccess,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? warning,
    Color? onWarning,
    Color? warningContainer,
    Color? onWarningContainer,
    Color? info,
    Color? onInfo,
    Color? infoContainer,
    Color? onInfoContainer,
    Color? danger,
    Color? onDanger,
    Color? dangerContainer,
    Color? onDangerContainer,
    Color? subtleText,
    Color? cardBorder,
    Color? tonalSurface,
    Color? pageBackground,
  }) {
    return AppSemanticColors(
      success: success ?? this.success,
      onSuccess: onSuccess ?? this.onSuccess,
      successContainer: successContainer ?? this.successContainer,
      onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
      warning: warning ?? this.warning,
      onWarning: onWarning ?? this.onWarning,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      info: info ?? this.info,
      onInfo: onInfo ?? this.onInfo,
      infoContainer: infoContainer ?? this.infoContainer,
      onInfoContainer: onInfoContainer ?? this.onInfoContainer,
      danger: danger ?? this.danger,
      onDanger: onDanger ?? this.onDanger,
      dangerContainer: dangerContainer ?? this.dangerContainer,
      onDangerContainer: onDangerContainer ?? this.onDangerContainer,
      subtleText: subtleText ?? this.subtleText,
      cardBorder: cardBorder ?? this.cardBorder,
      tonalSurface: tonalSurface ?? this.tonalSurface,
      pageBackground: pageBackground ?? this.pageBackground,
    );
  }

  @override
  AppSemanticColors lerp(covariant AppSemanticColors? other, double t) {
    if (other is! AppSemanticColors) return this;
    return AppSemanticColors(
      success: Color.lerp(success, other.success, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      successContainer: Color.lerp(successContainer, other.successContainer, t)!,
      onSuccessContainer: Color.lerp(onSuccessContainer, other.onSuccessContainer, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      warningContainer: Color.lerp(warningContainer, other.warningContainer, t)!,
      onWarningContainer: Color.lerp(onWarningContainer, other.onWarningContainer, t)!,
      info: Color.lerp(info, other.info, t)!,
      onInfo: Color.lerp(onInfo, other.onInfo, t)!,
      infoContainer: Color.lerp(infoContainer, other.infoContainer, t)!,
      onInfoContainer: Color.lerp(onInfoContainer, other.onInfoContainer, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      onDanger: Color.lerp(onDanger, other.onDanger, t)!,
      dangerContainer: Color.lerp(dangerContainer, other.dangerContainer, t)!,
      onDangerContainer: Color.lerp(onDangerContainer, other.onDangerContainer, t)!,
      subtleText: Color.lerp(subtleText, other.subtleText, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      tonalSurface: Color.lerp(tonalSurface, other.tonalSurface, t)!,
      pageBackground: Color.lerp(pageBackground, other.pageBackground, t)!,
    );
  }
}

/// Complete Material 3 Outfit typography scale from Figma (`62:1916`).
class AppTypography {
  const AppTypography._();

  static const fontFamily = 'Outfit';
  static const fontPackage = 'pgms_core';
  static const resolvedFontFamily = 'packages/$fontPackage/$fontFamily';

  static const displayLarge = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontWeight: FontWeight.w400,
    fontSize: 57,
    height: 64 / 57,
    letterSpacing: -0.25,
  );

  static const displayMedium = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontWeight: FontWeight.w400,
    fontSize: 45,
    height: 52 / 45,
  );

  static const displaySmall = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontWeight: FontWeight.w400,
    fontSize: 36,
    height: 44 / 36,
  );

  static const headlineLarge = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontWeight: FontWeight.w400,
    fontSize: 32,
    height: 40 / 32,
  );

  static const headlineMedium = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontWeight: FontWeight.w400,
    fontSize: 28,
    height: 36 / 28,
  );

  static const headlineSmall = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontWeight: FontWeight.w400,
    fontSize: 24,
    height: 32 / 24,
  );

  static const titleLarge = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontWeight: FontWeight.w500,
    fontSize: 22,
    height: 28 / 22,
  );

  static const titleMedium = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontWeight: FontWeight.w500,
    fontSize: 16,
    height: 24 / 16,
    letterSpacing: 0.15,
  );

  static const titleSmall = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontWeight: FontWeight.w500,
    fontSize: 14,
    height: 20 / 14,
    letterSpacing: 0.1,
  );

  static const bodyLarge = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontWeight: FontWeight.w400,
    fontSize: 16,
    height: 24 / 16,
    letterSpacing: 0.5,
  );

  static const bodyMedium = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontWeight: FontWeight.w400,
    fontSize: 14,
    height: 20 / 14,
    letterSpacing: 0.25,
  );

  static const bodySmall = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontWeight: FontWeight.w400,
    fontSize: 12,
    height: 16 / 12,
    letterSpacing: 0.4,
  );

  static const labelLarge = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontWeight: FontWeight.w500,
    fontSize: 14,
    height: 20 / 14,
    letterSpacing: 0.1,
  );

  static const labelMedium = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontWeight: FontWeight.w500,
    fontSize: 12,
    height: 16 / 12,
    letterSpacing: 0.5,
  );

  static const labelSmall = TextStyle(
    fontFamily: fontFamily,
    package: fontPackage,
    fontWeight: FontWeight.w500,
    fontSize: 11,
    height: 16 / 11,
    letterSpacing: 0.5,
  );

  /// Builds the full Material 3 [TextTheme] bound to [scheme] colors.
  static TextTheme textTheme(ColorScheme scheme) {
    final textColor = scheme.onSurface;
    return TextTheme(
      displayLarge: displayLarge,
      displayMedium: displayMedium,
      displaySmall: displaySmall,
      headlineLarge: headlineLarge,
      headlineMedium: headlineMedium,
      headlineSmall: headlineSmall,
      titleLarge: titleLarge,
      titleMedium: titleMedium,
      titleSmall: titleSmall,
      bodyLarge: bodyLarge,
      bodyMedium: bodyMedium,
      bodySmall: bodySmall,
      labelLarge: labelLarge,
      labelMedium: labelMedium,
      labelSmall: labelSmall,
    ).apply(bodyColor: textColor, displayColor: textColor);
  }
}

/// 4px-based spacing scale from Figma (`62:2241`).
class AppSpacing {
  const AppSpacing._();

  static const double s4 = 4;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s32 = 32;
  static const double s40 = 40;
  static const double s48 = 48;
  static const double s64 = 64;

  static const double xs = s4;
  static const double sm = s8;
  static const double md = s12;
  static const double lg = s16;
  static const double xl = s20;
  static const double xxl = s24;
  static const double xxxl = s32;
}

/// Progressive corner radius scale from Figma (`62:2183`).
class AppShapes {
  const AppShapes._();

  static const double none = 0;
  static const double extraSmall = 4;
  static const double small = 8;
  static const double medium = 12;
  static const double large = 16;
  static const double extraLarge = 28;
  static const double full = 999;

  static final BorderRadius borderNone = BorderRadius.circular(none);
  static final BorderRadius borderExtraSmall = BorderRadius.circular(extraSmall);
  static final BorderRadius borderSmall = BorderRadius.circular(small);
  static final BorderRadius borderMedium = BorderRadius.circular(medium);
  static final BorderRadius borderLarge = BorderRadius.circular(large);
  static final BorderRadius borderExtraLarge = BorderRadius.circular(extraLarge);
  static final BorderRadius borderFull = BorderRadius.circular(full);

  static const OutlinedBorder shapeNone = RoundedRectangleBorder();
  static final OutlinedBorder shapeExtraSmall =
      RoundedRectangleBorder(borderRadius: borderExtraSmall);
  static final OutlinedBorder shapeSmall =
      RoundedRectangleBorder(borderRadius: borderSmall);
  static final OutlinedBorder shapeMedium =
      RoundedRectangleBorder(borderRadius: borderMedium);
  static final OutlinedBorder shapeLarge =
      RoundedRectangleBorder(borderRadius: borderLarge);
  static final OutlinedBorder shapeExtraLarge =
      RoundedRectangleBorder(borderRadius: borderExtraLarge);
  static const OutlinedBorder shapeFull = StadiumBorder();
}

/// Material 3 elevation levels and teal-tinted shadows from Figma (`62:2217`).
class AppElevation {
  const AppElevation._();

  static const double level0 = 0;
  static const double level1 = 1;
  static const double level2 = 3;
  static const double level3 = 6;
  static const double level4 = 8;
  static const double level5 = 12;

  static const List<BoxShadow> shadowLevel0 = [];

  static const List<BoxShadow> shadowLevel1 = [
    BoxShadow(
      offset: Offset(0, 1),
      blurRadius: 2,
      color: Color(0x14001F1A),
    ),
  ];

  static const List<BoxShadow> shadowLevel2 = [
    BoxShadow(
      offset: Offset(0, 2),
      blurRadius: 6,
      color: Color(0x1A001F1A),
    ),
  ];

  static const List<BoxShadow> shadowLevel3 = [
    BoxShadow(
      offset: Offset(0, 4),
      blurRadius: 12,
      color: Color(0x1F001F1A),
    ),
  ];

  static const List<BoxShadow> shadowLevel4 = [
    BoxShadow(
      offset: Offset(0, 6),
      blurRadius: 16,
      color: Color(0x24001F1A),
    ),
  ];

  static const List<BoxShadow> shadowLevel5 = [
    BoxShadow(
      offset: Offset(0, 8),
      blurRadius: 24,
      color: Color(0x29001F1A),
    ),
  ];
}

/// Core interaction state opacities and accessibility sizing defaults from
/// Figma (`64:1167` & `62:2284`).
class AppInteractionStates {
  const AppInteractionStates._();

  static const double hoverOpacity = 0.08;
  static const double focusOpacity = 0.12;
  static const double pressedOpacity = 0.12;
  static const double draggedOpacity = 0.16;
  static const double disabledOpacity = 0.38;
  static const double focusRingWidth = 2.0;
  static const Size minTouchTarget = Size(48, 48);

  /// Standard Material 3 state layer overlay resolver for [contentColor].
  static WidgetStateProperty<Color?> stateOverlay(Color contentColor) {
    return WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.pressed)) {
        return contentColor.withValues(alpha: pressedOpacity);
      }
      if (states.contains(WidgetState.focused)) {
        return contentColor.withValues(alpha: focusOpacity);
      }
      if (states.contains(WidgetState.hovered)) {
        return contentColor.withValues(alpha: hoverOpacity);
      }
      return null;
    });
  }
}

/// Convenience accessors on [BuildContext] for the PGMS design tokens.
extension AppThemeContext on BuildContext {
  AppSemanticColors get semanticColors => AppSemanticColors.of(this);
  ColorScheme get colorScheme => Theme.of(this).colorScheme;
  TextTheme get textTheme => Theme.of(this).textTheme;
}
