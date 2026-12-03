import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pgms_core/pgms_core.dart';

void main() {
  group('Figma Design System tokens', () {
    test('light theme matches Figma color roles', () {
      final theme = AppTheme.light();
      final scheme = theme.colorScheme;

      expect(theme.useMaterial3, isTrue);
      expect(scheme.brightness, Brightness.light);
      expect(scheme.primary, const Color(0xFF006B5E));
      expect(scheme.onPrimary, const Color(0xFFFFFFFF));
      expect(scheme.primaryContainer, const Color(0xFF74F8DC));
      expect(scheme.onPrimaryContainer, const Color(0xFF00201B));
      expect(scheme.secondary, const Color(0xFF4A635D));
      expect(scheme.onSecondary, const Color(0xFFFFFFFF));
      expect(scheme.secondaryContainer, const Color(0xFFCCE8E0));
      expect(scheme.onSecondaryContainer, const Color(0xFF062019));
      expect(scheme.tertiary, const Color(0xFF426278));
      expect(scheme.onTertiary, const Color(0xFFFFFFFF));
      expect(scheme.tertiaryContainer, const Color(0xFFC7E7FF));
      expect(scheme.onTertiaryContainer, const Color(0xFF001E30));
      expect(scheme.error, const Color(0xFFBA1A1A));
      expect(scheme.onError, const Color(0xFFFFFFFF));
      expect(scheme.errorContainer, const Color(0xFFFFDAD6));
      expect(scheme.onErrorContainer, const Color(0xFF410002));
      expect(scheme.surface, const Color(0xFFFAFDFB));
      expect(scheme.onSurface, const Color(0xFF191C1B));
      expect(scheme.surfaceContainerHighest, const Color(0xFFDBE5E0));
      expect(scheme.onSurfaceVariant, const Color(0xFF3F4945));
      expect(scheme.outline, const Color(0xFF6F7975));
      expect(scheme.outlineVariant, const Color(0xFFBFC9C4));
      expect(scheme.scrim, const Color(0xFF000000));
      expect(theme.scaffoldBackgroundColor, const Color(0xFFF4F8F6));
    });

    test('dark theme matches Figma color roles', () {
      final theme = AppTheme.dark();
      final scheme = theme.colorScheme;

      expect(theme.useMaterial3, isTrue);
      expect(scheme.brightness, Brightness.dark);
      expect(scheme.primary, const Color(0xFF53DBC0));
      expect(scheme.onPrimary, const Color(0xFF003730));
      expect(scheme.primaryContainer, const Color(0xFF005047));
      expect(scheme.onPrimaryContainer, const Color(0xFF74F8DC));
      expect(scheme.secondary, const Color(0xFFB1CCC4));
      expect(scheme.onSecondary, const Color(0xFF1C352F));
      expect(scheme.secondaryContainer, const Color(0xFF334B45));
      expect(scheme.onSecondaryContainer, const Color(0xFFCCE8E0));
      expect(scheme.tertiary, const Color(0xFFABCBE3));
      expect(scheme.onTertiary, const Color(0xFF113447));
      expect(scheme.tertiaryContainer, const Color(0xFF2A4A5F));
      expect(scheme.onTertiaryContainer, const Color(0xFFC7E7FF));
      expect(scheme.error, const Color(0xFFFFB4AB));
      expect(scheme.onError, const Color(0xFF690005));
      expect(scheme.errorContainer, const Color(0xFF93000A));
      expect(scheme.onErrorContainer, const Color(0xFFFFDAD6));
      expect(scheme.surface, const Color(0xFF191C1B));
      expect(scheme.onSurface, const Color(0xFFE1E3E0));
      expect(scheme.surfaceContainerHighest, const Color(0xFF3F4945));
      expect(scheme.onSurfaceVariant, const Color(0xFFBFC9C4));
      expect(scheme.outline, const Color(0xFF89938F));
      expect(scheme.outlineVariant, const Color(0xFF3F4945));
      expect(scheme.scrim, const Color(0xFF000000));
      expect(theme.scaffoldBackgroundColor, const Color(0xFF191C1B));
    });

    test('typography uses Outfit and full Material 3 scale', () {
      final textTheme = AppTheme.light().textTheme;

      expect(textTheme.displayLarge?.fontFamily, AppTypography.resolvedFontFamily);
      expect(textTheme.displayLarge?.fontSize, 57);
      expect(textTheme.displayMedium?.fontSize, 45);
      expect(textTheme.displaySmall?.fontSize, 36);
      expect(textTheme.headlineLarge?.fontSize, 32);
      expect(textTheme.headlineMedium?.fontSize, 28);
      expect(textTheme.headlineSmall?.fontSize, 24);
      expect(textTheme.titleLarge?.fontSize, 22);
      expect(textTheme.titleLarge?.fontWeight, FontWeight.w500);
      expect(textTheme.titleMedium?.fontSize, 16);
      expect(textTheme.titleMedium?.letterSpacing, 0.15);
      expect(textTheme.titleSmall?.fontSize, 14);
      expect(textTheme.titleSmall?.letterSpacing, 0.1);
      expect(textTheme.bodyLarge?.fontSize, 16);
      expect(textTheme.bodyLarge?.letterSpacing, 0.5);
      expect(textTheme.bodyMedium?.fontSize, 14);
      expect(textTheme.bodyMedium?.letterSpacing, 0.25);
      expect(textTheme.bodySmall?.fontSize, 12);
      expect(textTheme.bodySmall?.letterSpacing, 0.4);
      expect(textTheme.labelLarge?.fontSize, 14);
      expect(textTheme.labelLarge?.fontWeight, FontWeight.w500);
      expect(textTheme.labelMedium?.fontSize, 12);
      expect(textTheme.labelMedium?.letterSpacing, 0.5);
      expect(textTheme.labelSmall?.fontSize, 11);
      expect(textTheme.labelSmall?.letterSpacing, 0.5);
    });

    test('shape, elevation, spacing, and interaction state scales match Figma', () {
      expect(AppShapes.none, 0);
      expect(AppShapes.extraSmall, 4);
      expect(AppShapes.small, 8);
      expect(AppShapes.medium, 12);
      expect(AppShapes.large, 16);
      expect(AppShapes.extraLarge, 28);
      expect(AppShapes.full, 999);

      expect(AppElevation.level0, 0);
      expect(AppElevation.level1, 1);
      expect(AppElevation.level2, 3);
      expect(AppElevation.level3, 6);
      expect(AppElevation.level4, 8);
      expect(AppElevation.level5, 12);
      expect(AppElevation.shadowLevel1.first.blurRadius, 2);
      expect(AppElevation.shadowLevel5.first.blurRadius, 24);

      expect(AppSpacing.s4, 4);
      expect(AppSpacing.s8, 8);
      expect(AppSpacing.s12, 12);
      expect(AppSpacing.s16, 16);
      expect(AppSpacing.s20, 20);
      expect(AppSpacing.s24, 24);
      expect(AppSpacing.s32, 32);
      expect(AppSpacing.s40, 40);
      expect(AppSpacing.s48, 48);
      expect(AppSpacing.s64, 64);

      expect(AppInteractionStates.hoverOpacity, 0.08);
      expect(AppInteractionStates.focusOpacity, 0.12);
      expect(AppInteractionStates.pressedOpacity, 0.12);
      expect(AppInteractionStates.disabledOpacity, 0.38);
      expect(AppInteractionStates.minTouchTarget, const Size(48, 48));
    });

    testWidgets('registers AppSemanticColors in light and dark themes', (tester) async {
      late AppSemanticColors lightSemantic;
      late AppSemanticColors darkSemantic;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) {
              lightSemantic = AppSemanticColors.of(context);
              return const StatusChip(label: 'Paid');
            },
          ),
        ),
      );
      expect(lightSemantic.success, AppColors.lightSuccess);
      expect(lightSemantic.warning, AppColors.lightWarning);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ThemeMode.dark,
          home: Builder(
            builder: (context) {
              darkSemantic = AppSemanticColors.of(context);
              return const StatusChip(label: 'Paid');
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(darkSemantic.success, AppColors.darkSuccess);
      expect(darkSemantic.warning, AppColors.darkWarning);
    });

    testWidgets('shared widgets render cleanly with Figma theme', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: Column(
              children: [
                SectionCard(
                  title: 'Room 101',
                  subtitle: 'Floor 1',
                  trailing: StatusChip(label: 'Active'),
                  child: MoneyText(14000),
                ),
                KpiTile(label: 'Occupancy', value: '92%'),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Room 101'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('92%'), findsOneWidget);
    });
  });
}
