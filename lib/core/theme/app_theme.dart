import 'package:flutter/material.dart';
import 'package:msu_wellbeing/core/theme/app_colors.dart';
import 'package:msu_wellbeing/core/theme/app_spacing.dart';
import 'package:msu_wellbeing/core/theme/app_typography.dart';

/// Builds the light and dark [ThemeData] from the color tokens.
///
/// Soft shapes: borderless cards lifted by a faint shadow (a hairline border
/// in dark mode), generous radii, pill buttons, and tonal secondary
/// actions. The MSU green stays the one brand color.
abstract final class AppTheme {
  static ThemeData light() => _build(AppPalette.light, Brightness.light);

  static ThemeData dark() => _build(AppPalette.dark, Brightness.dark);

  static ThemeData _build(AppPalette p, Brightness brightness) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: p.primary,
      onPrimary: p.onPrimary,
      primaryContainer: p.primaryContainer,
      onPrimaryContainer: p.onPrimaryContainer,
      secondary: p.primary,
      onSecondary: p.onPrimary,
      secondaryContainer: p.primaryContainer,
      onSecondaryContainer: p.onPrimaryContainer,
      tertiary: p.primary,
      onTertiary: p.onPrimary,
      tertiaryContainer: p.primaryContainer,
      onTertiaryContainer: p.onPrimaryContainer,
      // Red is reserved for crisis UI, so validation feedback stays calm.
      error: p.onSurfaceMuted,
      onError: p.surfaceCard,
      errorContainer: p.primaryContainer,
      onErrorContainer: p.onPrimaryContainer,
      surface: p.surface,
      onSurface: p.onSurface,
      onSurfaceVariant: p.onSurfaceMuted,
      surfaceDim: p.surface,
      surfaceBright: p.surfaceCard,
      surfaceContainerLowest: p.surfaceCard,
      surfaceContainerLow: p.surfaceCard,
      surfaceContainer: p.surfaceCard,
      surfaceContainerHigh: p.surfaceCard,
      surfaceContainerHighest: p.surface,
      outline: p.outline,
      outlineVariant: p.outline,
      shadow: p.scrim,
      scrim: p.scrim,
      inverseSurface: p.onSurface,
      onInverseSurface: p.surface,
      inversePrimary: p.primaryContainer,
      surfaceTint: Colors.transparent,
    );
    final text = AppTypography.textTheme(
      text: p.onSurface,
      muted: p.onSurfaceMuted,
    );
    final dark = brightness == Brightness.dark;
    const buttonShape = StadiumBorder();
    final roundedShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.button),
    );
    const buttonSize = Size(AppSizes.minTapTarget, AppSizes.minTapTarget);
    const buttonPadding = EdgeInsets.symmetric(
      horizontal: AppSpacing.xl,
      vertical: AppSpacing.md,
    );
    final outlineSide = BorderSide(color: p.outline);
    // Light cards float on a shadow; dark cards keep a hairline edge.
    final cardSide = dark ? outlineSide : BorderSide.none;
    // Fields keep a hairline edge so they read on white sheets too.
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.button),
      borderSide: outlineSide,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: AppTypography.fontFamily,
      textTheme: text,
      scaffoldBackgroundColor: p.surface,
      canvasColor: p.surface,
      extensions: [
        AppColorsExtension.fromPalette(p),
        AppGradients.fromPalette(p),
      ],
      appBarTheme: AppBarTheme(
        backgroundColor: p.surface,
        foregroundColor: p.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: text.headlineSmall,
        actionsPadding: const EdgeInsets.only(right: AppSpacing.md),
      ),
      cardTheme: CardThemeData(
        color: p.surfaceCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: cardSide,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: text.labelLarge,
          elevation: 0,
        ),
      ),
      // Secondary actions are tonal pills rather than outlined boxes.
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: text.labelLarge,
          foregroundColor: p.onPrimaryContainer,
          backgroundColor: p.primaryContainer,
          side: BorderSide.none,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: buttonSize,
          shape: buttonShape,
          textStyle: text.labelLarge,
          foregroundColor: p.primary,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: buttonSize),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: p.surfaceCard,
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: p.primary, width: 1.5),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: p.onSurfaceMuted),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg + AppSpacing.xs,
          vertical: AppSpacing.lg,
        ),
        hintStyle: text.bodyMedium?.copyWith(color: p.onSurfaceMuted),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surfaceCard,
        selectedColor: p.primaryContainer,
        labelStyle: text.labelMedium,
        side: cardSide,
        shape: const StadiumBorder(),
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surfaceCard,
        indicatorColor: p.primaryContainer,
        indicatorShape: const StadiumBorder(),
        elevation: 0,
        height: AppSizes.navBar,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.labelSmall?.copyWith(
            fontSize: 12,
            color: states.contains(WidgetState.selected)
                ? p.onSurface
                : p.onSurfaceMuted,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? p.onPrimaryContainer
                : p.onSurfaceMuted,
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          minimumSize: buttonSize,
          backgroundColor: p.surfaceCard,
          selectedBackgroundColor: p.primary,
          selectedForegroundColor: p.onPrimary,
          side: outlineSide,
          shape: buttonShape,
          textStyle: text.labelLarge,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: p.outline,
        thickness: AppSizes.border,
        space: AppSizes.border,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.onSurface,
        contentTextStyle: text.bodyMedium?.copyWith(color: p.surface),
        shape: roundedShape,
        elevation: 0,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surfaceCard,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.hero),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surfaceCard,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.hero),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: p.onSurfaceMuted,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screen,
        ),
        titleTextStyle: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
        subtitleTextStyle: text.bodySmall,
        minVerticalPadding: AppSpacing.md,
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.transparent
              : p.outline,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.primary,
        linearTrackColor: p.primaryContainer,
      ),
    );
  }
}
