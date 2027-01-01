import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

class AppTheme {
  const AppTheme._();

  /// Bundled Ethiopic fonts so Ge'ez/Amharic never falls back to tofu boxes.
  static const fontFamily = 'NotoSansEthiopic';
  static const fontFallback = ['AbyssinicaSIL'];

  static ThemeData light() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: AppColors.primaryBrown,
      onPrimary: AppColors.white,
      secondary: AppColors.gold,
      onSecondary: AppColors.navy,
      tertiary: AppColors.deepBrown,
      onTertiary: AppColors.white,
      error: AppColors.danger,
      onError: AppColors.white,
      surface: AppColors.white,
      onSurface: AppColors.navy,
      surfaceContainerLowest: AppColors.white,
      surfaceContainerLow: AppColors.cream,
      surfaceContainer: AppColors.beige,
      surfaceContainerHigh: AppColors.beige,
      surfaceContainerHighest: AppColors.beige,
      onSurfaceVariant: AppColors.secondaryText,
      outline: AppColors.border,
      outlineVariant: AppColors.border,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
      scaffoldBackgroundColor: AppColors.cream,
    );

    final text = base.textTheme
        .apply(
          bodyColor: AppColors.navy,
          displayColor: AppColors.navy,
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
        )
        .copyWith(
          titleLarge: base.textTheme.titleLarge?.copyWith(
            color: AppColors.deepBrown,
            fontWeight: FontWeight.w700,
            fontFamily: fontFamily,
            fontFamilyFallback: fontFallback,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            color: AppColors.deepBrown,
            fontWeight: FontWeight.w700,
            fontFamily: fontFamily,
            fontFamilyFallback: fontFallback,
          ),
          bodySmall: base.textTheme.bodySmall?.copyWith(
            color: AppColors.secondaryText,
            fontFamily: fontFamily,
            fontFamilyFallback: fontFallback,
          ),
        );

    final roundedBorder = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: AppColors.border),
    );

    return base.copyWith(
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.cream,
        foregroundColor: AppColors.deepBrown,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
        iconTheme: const IconThemeData(color: AppColors.primaryBrown),
      ),
      cardTheme: CardThemeData(
        color: AppColors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: roundedBorder,
      ),
      dividerTheme: const DividerThemeData(color: AppColors.border, thickness: 1),
      iconTheme: const IconThemeData(color: AppColors.gold),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? AppColors.border
                : states.contains(WidgetState.pressed) || states.contains(WidgetState.hovered)
                    ? AppColors.deepBrown
                    : AppColors.primaryBrown,
          ),
          foregroundColor: const WidgetStatePropertyAll(AppColors.white),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20, vertical: 14)),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primaryBrown,
          side: const BorderSide(color: AppColors.gold),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: AppColors.primaryBrown),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.white,
        hintStyle: const TextStyle(color: AppColors.secondaryText),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.gold, width: 1.5),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.white,
        selectedColor: AppColors.beige,
        side: const BorderSide(color: AppColors.border),
        labelStyle: const TextStyle(color: AppColors.navy, fontFamily: fontFamily),
        checkmarkColor: AppColors.primaryBrown,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.white,
        indicatorColor: AppColors.beige,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? AppColors.primaryBrown : AppColors.secondaryText,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: fontFamily,
            fontSize: 12,
            color: states.contains(WidgetState.selected) ? AppColors.primaryBrown : AppColors.secondaryText,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      ),
      drawerTheme: const DrawerThemeData(backgroundColor: AppColors.cream),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      listTileTheme: const ListTileThemeData(iconColor: AppColors.gold, textColor: AppColors.navy),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: AppColors.navy,
        contentTextStyle: TextStyle(color: AppColors.white, fontFamily: fontFamily),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.primaryBrown),
      tabBarTheme: const TabBarThemeData(
        labelColor: AppColors.primaryBrown,
        unselectedLabelColor: AppColors.secondaryText,
        indicatorColor: AppColors.gold,
      ),
    );
  }
}
