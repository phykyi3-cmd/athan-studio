import 'package:material_ui/material_ui.dart';

class AppTheme {
  // Pure Matte Carbon Surfaces (lets Neon Green & Neon Orange pop cleanly)
  static const Color bgDark = Color(0xFF09090B);
  static const Color surfaceCard = Color(0xFF121216);
  static const Color surfaceElevated = Color(0xFF1A1A20);
  static const Color borderSubtle = Color(0xFF27272F);

  // Standard / Free Feature Palette — Exact Swatch #CFFF04 (Neon Lime-Green)
  static const Color neonGreen = Color(0xFFCFFF04);
  static const Color neonGreenSoft = Color(0xFF212904);
  static const Color onNeonGreen = Color(0xFF09090B);

  // Premium / Pro Feature Palette — Exact Swatch #FF5C00 (Neon Orange)
  static const Color neonOrange = Color(0xFFFF5C00);
  static const Color neonOrangeSoft = Color(0xFF2B1104);
  static const Color onNeonOrange = Color(0xFF09090B);

  // Neutrals & Status
  static const Color textPrimary = Color(0xFFF4F4F5);
  static const Color textSecondary = Color(0xFFA1A1AA);
  static const Color dangerRed = Color(0xFFEF4444);

  static const double maxContentWidth = 560;

  static ThemeData darkStudioTheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: neonGreen,
      brightness: Brightness.dark,
      surface: bgDark,
      primary: neonGreen,
      onPrimary: onNeonGreen,
      secondary: neonOrange,
      onSecondary: onNeonOrange,
      error: dangerRed,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: bgDark,
      dividerColor: borderSubtle,
      appBarTheme: const AppBarTheme(
        backgroundColor: bgDark,
        foregroundColor: textPrimary,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: surfaceCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: borderSubtle, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceElevated,
        hintStyle: const TextStyle(color: textSecondary, fontSize: 13.5),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: neonGreen, width: 1.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          side: const BorderSide(color: borderSubtle),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceElevated,
        contentTextStyle: const TextStyle(color: textPrimary, fontSize: 13.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: borderSubtle),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

/// Centers content cleanly on tablets/desktop while staying edge-to-edge on phones.
class StudioScaffoldBody extends StatelessWidget {
  const StudioScaffoldBody({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppTheme.maxContentWidth),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            child: child,
          ),
        ),
      ),
    );
  }
}
