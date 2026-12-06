import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  static const Color primaryOrange = Color(0xFFF25C05);
  static const Color primaryOrangeLight = Color(0xFFFFF3EB);
  static const Color primaryAmber = Color(0xFFFF7A1A);
  static const Color inputFillLight = Color(0xFFEBECEE);
  static const Color cardBgLight = Color(0xFFFFFFFF);
  static const Color canvasBgLight = Color(0xFFF8F8FA);
  static const Color darkCharcoal = Color(0xFF1F242D);
  static const Color darkBg = Color(0xFF121418);
  static const Color surfaceDark = Color(0xFF1E222A);
  static const Color stoneBg = canvasBgLight;

  // Status colors (shared with KDS)
  static const Color statusPaid = primaryOrange;
  static const Color statusPreparing = Color(0xFFD97706);
  static const Color statusReady = Color(0xFF16A34A);
  static const Color statusCompleted = Color(0xFF6B7280);

  static ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: GoogleFonts.plusJakartaSans().fontFamily,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primaryOrange,
      primary: primaryOrange,
      secondary: primaryAmber,
      surface: cardBgLight,
      brightness: Brightness.light,
    ),
    scaffoldBackgroundColor: canvasBgLight,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: darkCharcoal,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: darkCharcoal,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
      color: Colors.white,
    ),
  );

  static ThemeData darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: GoogleFonts.plusJakartaSans().fontFamily,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primaryOrange,
      primary: primaryOrange,
      secondary: primaryAmber,
      surface: surfaceDark,
      brightness: Brightness.dark,
    ),
    scaffoldBackgroundColor: darkBg,
    appBarTheme: const AppBarTheme(
      backgroundColor: surfaceDark,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: Colors.white,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
      color: surfaceDark,
    ),
  );
}

/// Centers customer mobile screens cleanly on wide desktop/web viewports,
/// matching mobile app proportions while rendering edge-to-edge on phones.
class MobileViewportFrame extends StatelessWidget {
  final Widget child;

  const MobileViewportFrame({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width <= 500) {
      return child;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(
      color: isDark ? const Color(0xFF0B0D11) : const Color(0xFFECEEF2),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 430),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 28,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}
