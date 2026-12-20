import 'package:material_ui/material_ui.dart';

/// Material 3 light and dark themes aligned with UlakRSS Web UI (`web/src/index.css`)
/// and logo branding (deep slate ink + RSS orange accent).
abstract final class AppTheme {
  static const Color brandOrangeLight = Color(0xFFF95700);
  static const Color brandOrangeDark = Color(0xFFFF6B1A);

  // Light palette (clean zinc/white surfaces from web/src/index.css)
  static const Color _lightBackground = Color(0xFFFFFFFF);
  static const Color _lightSurfaceVariant = Color(0xFFF4F4F5);
  static const Color _lightInk = Color(0xFF111827);
  static const Color _lightMutedInk = Color(0xFF71717A);
  static const Color _lightBorder = Color(0xFFE4E4E7);
  static const Color _lightDestructive = Color(0xFFDC2626);

  // Dark palette (deep slate/zinc surfaces from web/src/index.css)
  static const Color _darkBackground = Color(0xFF0F1117);
  static const Color _darkCard = Color(0xFF181B22);
  static const Color _darkSurfaceVariant = Color(0xFF232732);
  static const Color _darkInk = Color(0xFFFAFAFA);
  static const Color _darkMutedInk = Color(0xFFA1A1AA);
  static const Color _darkBorder = Color(0x1FFFFFFF);
  static const Color _darkDestructive = Color(0xFFF87171);

  static ThemeData light() {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: _lightInk,
      onPrimary: Color(0xFFFFFFFF),
      primaryContainer: Color(0xFFFFEDE3),
      onPrimaryContainer: Color(0xFF7C2D00),
      secondary: brandOrangeLight,
      onSecondary: Color(0xFFFFFFFF),
      secondaryContainer: _lightSurfaceVariant,
      onSecondaryContainer: _lightInk,
      tertiary: brandOrangeLight,
      onTertiary: Color(0xFFFFFFFF),
      error: _lightDestructive,
      onError: Color(0xFFFFFFFF),
      surface: _lightBackground,
      onSurface: _lightInk,
      surfaceContainerLowest: _lightBackground,
      surfaceContainerLow: Color(0xFFFAFAFA),
      surfaceContainer: _lightSurfaceVariant,
      surfaceContainerHigh: Color(0xFFECECEF),
      surfaceContainerHighest: Color(0xFFE4E4E7),
      onSurfaceVariant: _lightMutedInk,
      outline: _lightBorder,
      outlineVariant: Color(0xFFF4F4F5),
    );

    return _buildTheme(
      colorScheme: colorScheme,
      cardColor: _lightBackground,
      borderColor: _lightBorder,
      inputFillColor: _lightBackground,
      accentColor: brandOrangeLight,
      mutedInk: _lightMutedInk,
    );
  }

  static ThemeData dark() {
    const colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: _darkInk,
      onPrimary: Color(0xFF18181B),
      primaryContainer: Color(0xFF3A1E0E),
      onPrimaryContainer: Color(0xFFFFC8A8),
      secondary: brandOrangeDark,
      onSecondary: Color(0xFF18181B),
      secondaryContainer: _darkSurfaceVariant,
      onSecondaryContainer: _darkInk,
      tertiary: brandOrangeDark,
      onTertiary: Color(0xFF18181B),
      error: _darkDestructive,
      onError: Color(0xFF1A0606),
      surface: _darkBackground,
      onSurface: _darkInk,
      surfaceContainerLowest: Color(0xFF0A0C10),
      surfaceContainerLow: Color(0xFF13161D),
      surfaceContainer: _darkCard,
      surfaceContainerHigh: _darkSurfaceVariant,
      surfaceContainerHighest: Color(0xFF2D3240),
      onSurfaceVariant: _darkMutedInk,
      outline: _darkBorder,
      outlineVariant: Color(0x14FFFFFF),
    );

    return _buildTheme(
      colorScheme: colorScheme,
      cardColor: _darkCard,
      borderColor: _darkBorder,
      inputFillColor: _darkCard,
      accentColor: brandOrangeDark,
      mutedInk: _darkMutedInk,
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme colorScheme,
    required Color cardColor,
    required Color borderColor,
    required Color inputFillColor,
    required Color accentColor,
    required Color mutedInk,
  }) {
    final radius = BorderRadius.circular(12);
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colorScheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
          color: colorScheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: borderColor),
        ),
      ),
      dividerTheme: DividerThemeData(color: borderColor, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: inputFillColor,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: accentColor, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colorScheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colorScheme.error, width: 1.5),
        ),
        hintStyle: TextStyle(color: mutedInk),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(double.infinity, 48),
          shape: buttonShape,
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(double.infinity, 48),
          shape: buttonShape,
          side: BorderSide(color: borderColor),
          foregroundColor: colorScheme.onSurface,
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardColor,
        elevation: 0,
        indicatorColor: accentColor.withValues(alpha: 0.14),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? accentColor : mutedInk,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: selected ? accentColor : mutedInk,
          );
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colorScheme.surfaceContainer,
        side: BorderSide(color: borderColor),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }
}
