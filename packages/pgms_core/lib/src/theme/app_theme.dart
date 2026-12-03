import 'package:material_ui/material_ui.dart';

import 'design_tokens.dart';

/// Material 3 theme shared by both PGMS apps (`admin_app` and `tenant_app`),
/// built from the Figma Design System Foundation (teal palette, Outfit type
/// scale, shape/elevation/spacing scales, and core interaction states).
class AppTheme {
  const AppTheme._();

  static const seed = AppColors.brandTeal;
  static const accent = AppColors.lightWarning;

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isLight = brightness == Brightness.light;
    final scheme = isLight ? AppColors.lightColorScheme : AppColors.darkColorScheme;
    final semantic = isLight ? AppSemanticColors.light : AppSemanticColors.dark;
    final textTheme = AppTypography.textTheme(scheme);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: AppTypography.resolvedFontFamily,
      textTheme: textTheme,
      scaffoldBackgroundColor: semantic.pageBackground,
      extensions: [semantic],
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: AppElevation.level0,
        scrolledUnderElevation: AppElevation.level1,
        surfaceTintColor: Colors.transparent,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: AppElevation.level0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shadowColor: AppColors.shadowColor,
        color: isLight ? AppColors.lightCardSurface : AppColors.darkCardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: AppShapes.borderLarge,
          side: BorderSide(color: semantic.cardBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isLight
            ? AppColors.lightSurface
            : scheme.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s16,
          vertical: AppSpacing.s16,
        ),
        labelStyle: textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
        floatingLabelStyle: textTheme.bodySmall?.copyWith(color: scheme.primary),
        hintStyle: textTheme.bodyLarge?.copyWith(color: semantic.subtleText),
        helperStyle: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        errorStyle: textTheme.bodySmall?.copyWith(color: scheme.error),
        border: OutlineInputBorder(
          borderRadius: AppShapes.borderExtraSmall,
          borderSide: BorderSide(color: scheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppShapes.borderExtraSmall,
          borderSide: BorderSide(color: scheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppShapes.borderExtraSmall,
          borderSide: BorderSide(
            color: scheme.primary,
            width: AppInteractionStates.focusRingWidth,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppShapes.borderExtraSmall,
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppShapes.borderExtraSmall,
          borderSide: BorderSide(
            color: scheme.error,
            width: AppInteractionStates.focusRingWidth,
          ),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: AppShapes.borderExtraSmall,
          borderSide: BorderSide(
            color: scheme.onSurface.withValues(alpha: 0.12),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 40),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s24,
            vertical: 10,
          ),
          shape: AppShapes.shapeFull,
          tapTargetSize: MaterialTapTargetSize.padded,
          textStyle: AppTypography.labelLarge,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: AppElevation.level1,
          shadowColor: AppColors.shadowColor,
          minimumSize: const Size(64, 40),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s24,
            vertical: 10,
          ),
          shape: AppShapes.shapeFull,
          tapTargetSize: MaterialTapTargetSize.padded,
          textStyle: AppTypography.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 40),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s24,
            vertical: 10,
          ),
          shape: AppShapes.shapeFull,
          side: BorderSide(color: scheme.outline),
          tapTargetSize: MaterialTapTargetSize.padded,
          textStyle: AppTypography.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 40),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s16,
            vertical: 10,
          ),
          shape: AppShapes.shapeFull,
          tapTargetSize: MaterialTapTargetSize.padded,
          textStyle: AppTypography.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: AppInteractionStates.minTouchTarget,
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer,
        elevation: AppElevation.level3,
        shape: AppShapes.shapeLarge,
      ),
      chipTheme: ChipThemeData(
        shape: AppShapes.shapeSmall,
        side: BorderSide(color: scheme.outlineVariant),
        backgroundColor: isLight ? AppColors.lightCardSurface : scheme.surfaceContainer,
        selectedColor: scheme.secondaryContainer,
        labelStyle: AppTypography.labelMedium.copyWith(color: scheme.onSurface),
        secondaryLabelStyle:
            AppTypography.labelMedium.copyWith(color: scheme.onSecondaryContainer),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s8,
          vertical: AppSpacing.s4,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: AppElevation.level2,
        surfaceTintColor: Colors.transparent,
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primaryContainer,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return AppTypography.labelMedium.copyWith(
            color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
          );
        }),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primaryContainer,
        selectedIconTheme: IconThemeData(color: scheme.onPrimaryContainer),
        unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
        selectedLabelTextStyle:
            AppTypography.labelMedium.copyWith(color: scheme.onSurface),
        unselectedLabelTextStyle:
            AppTypography.labelMedium.copyWith(color: scheme.onSurfaceVariant),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.7),
        space: 1,
        thickness: 1,
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(
          horizontal: AppSpacing.s16,
          vertical: AppSpacing.s4,
        ),
        minVerticalPadding: AppSpacing.s8,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: AppElevation.level3,
        shape: AppShapes.shapeExtraLarge,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: AppElevation.level3,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppShapes.extraLarge),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
        ),
        shape: AppShapes.shapeMedium,
      ),
    );
  }
}
