import 'package:material_ui/material_ui.dart';

/// Four-Theme Visual Identity (Exact parity with Desktop 1.8.5 Gold):
/// - `white`: Crisp pure white paper
/// - `red`: Warm soothing eye-comfort red / terracotta-blush (NOT harsh bright red)
/// - `brown`: Antique aged parchment paper (NOT muddy soil brown)
/// - `black`: True sleek obsidian dark mode
class AppThemePalette {
  final String scheme;
  final bool isDark;
  final Color bgCanvas;
  final Color bgSurface;
  final Color bgSurfaceAlt;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentSoft;
  final Color accentFg;
  final Color secondaryAccent;
  final Color success;
  final Color warning;
  final Color danger;

  const AppThemePalette({
    required this.scheme,
    required this.isDark,
    required this.bgCanvas,
    required this.bgSurface,
    required this.bgSurfaceAlt,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentSoft,
    required this.accentFg,
    required this.secondaryAccent,
    required this.success,
    required this.warning,
    required this.danger,
  });

  static const List<String> supportedSchemes = [
    'white',
    'red',
    'brown',
    'black',
  ];

  static const Map<String, Map<String, String>> schemeLabels = {
    'white': {
      'ar': 'الأبيض',
      'en': 'White',
      'fr': 'Blanc',
      'es': 'Blanco',
      'de': 'Weiß',
      'it': 'Bianco',
      'zh': '纯白',
      'ja': 'ホワイト',
      'ru': 'Белый',
      'tr': 'Beyaz',
    },
    'red': {
      'ar': 'الأحمر الدافئ',
      'en': 'Warm Red',
      'fr': 'Rouge Doux',
      'es': 'Rojo Cálido',
      'de': 'Warmes Rot',
      'it': 'Rosso Caldo',
      'zh': '暖红护眼',
      'ja': 'ウォームレッド',
      'ru': 'Тёплый красный',
      'tr': 'Sıcak Kırmızı',
    },
    'brown': {
      'ar': 'البني (ورق قديم)',
      'en': 'Antique Paper',
      'fr': 'Papier Ancien',
      'es': 'Papel Antiguo',
      'de': 'Altes Papier',
      'it': 'Carta Antica',
      'zh': '复古纸页',
      'ja': '古紙ブラウン',
      'ru': 'Старая бумага',
      'tr': 'Eski Kağıt',
    },
    'black': {
      'ar': 'الأسود',
      'en': 'Black',
      'fr': 'Noir',
      'es': 'Negro',
      'de': 'Schwarz',
      'it': 'Nero',
      'zh': '暗黑',
      'ja': 'ブラック',
      'ru': 'Чёрный',
      'tr': 'Siyah',
    },
  };

  static String normalizeScheme(String? raw, {bool fallbackDark = false}) {
    final s = (raw ?? '').trim().toLowerCase();
    switch (s) {
      case 'white':
      case 'light':
      case 'emerald':
      case 'ocean':
      case 'royal':
        return fallbackDark ? 'black' : 'white';
      case 'red':
      case 'terracotta':
        return 'red';
      case 'brown':
      case 'harvest':
      case 'forest':
        return 'brown';
      case 'black':
      case 'dark':
        return 'black';
      default:
        return fallbackDark ? 'black' : 'white';
    }
  }

  static String labelFor(String scheme, String lang) {
    final norm = normalizeScheme(scheme);
    return schemeLabels[norm]?[lang] ?? schemeLabels[norm]?['en'] ?? norm;
  }

  static Color swatchColor(String scheme) {
    switch (normalizeScheme(scheme)) {
      case 'red':
        return const Color(0xFFA63B32);
      case 'brown':
        return const Color(0xFFDFC79C);
      case 'black':
        return const Color(0xFF13151A);
      case 'white':
      default:
        return const Color(0xFFFFFFFF);
    }
  }

  // 1. White — Pure Crisp Paper
  static const whiteTheme = AppThemePalette(
    scheme: 'white',
    isDark: false,
    bgCanvas: Color(0xFFF5F7FA),
    bgSurface: Color(0xFFFFFFFF),
    bgSurfaceAlt: Color(0xFFF8F9FC),
    border: Color(0xFFCBD4E1),
    textPrimary: Color(0xFF111827),
    textSecondary: Color(0xFF334155),
    textMuted: Color(0xFF556275),
    accent: Color(0xFF1D4ED8),
    accentSoft: Color(0xFFE0ECFF),
    accentFg: Color(0xFFFFFFFF),
    secondaryAccent: Color(0xFF3949AB),
    success: Color(0xFF166534),
    warning: Color(0xFF8A4B08),
    danger: Color(0xFFB42318),
  );

  // 2. Warm Red — Soothing Eye-Comfort Rose/Terracotta (NOT bright red)
  static const warmRedTheme = AppThemePalette(
    scheme: 'red',
    isDark: false,
    bgCanvas: Color(0xFFFBF3F0),
    bgSurface: Color(0xFFFFFDFB),
    bgSurfaceAlt: Color(0xFFF6E8E3),
    border: Color(0xFFDFC2B8),
    textPrimary: Color(0xFF2C1614),
    textSecondary: Color(0xFF52302B),
    textMuted: Color(0xFF6E4740),
    accent: Color(0xFFA63B32),
    accentSoft: Color(0xFFF9DFDA),
    accentFg: Color(0xFFFFFFFF),
    secondaryAccent: Color(0xFF8E3B2E),
    success: Color(0xFF166534),
    warning: Color(0xFF8A4B08),
    danger: Color(0xFFB42318),
  );

  // 3. Antique Paper Brown — Vintage Aged Paper / Parchment (NOT soil brown)
  static const antiqueBrownTheme = AppThemePalette(
    scheme: 'brown',
    isDark: false,
    bgCanvas: Color(0xFFF1E7D0),
    bgSurface: Color(0xFFFBF5E6),
    bgSurfaceAlt: Color(0xFFEFE3C8),
    border: Color(0xFFD3BE96),
    textPrimary: Color(0xFF2A1F13),
    textSecondary: Color(0xFF4E3C27),
    textMuted: Color(0xFF6A543A),
    accent: Color(0xFF7C4D24),
    accentSoft: Color(0xFFEFE0C2),
    accentFg: Color(0xFFFFFFFF),
    secondaryAccent: Color(0xFF8B6234),
    success: Color(0xFF166534),
    warning: Color(0xFF8A4B08),
    danger: Color(0xFFB42318),
  );

  // 4. Black — Sleek Deep Obsidian Dark
  static const blackTheme = AppThemePalette(
    scheme: 'black',
    isDark: true,
    bgCanvas: Color(0xFF0A0B0E),
    bgSurface: Color(0xFF13151A),
    bgSurfaceAlt: Color(0xFF1B1E25),
    border: Color(0xFF2D323E),
    textPrimary: Color(0xFFF3F4F6),
    textSecondary: Color(0xFFC5CAD3),
    textMuted: Color(0xFF979FAE),
    accent: Color(0xFF60A5FA),
    accentSoft: Color(0xFF1B2E4B),
    accentFg: Color(0xFF061224),
    secondaryAccent: Color(0xFF818CF8),
    success: Color(0xFF5BE08A),
    warning: Color(0xFFF7BE4B),
    danger: Color(0xFFFF8A80),
  );

  static AppThemePalette resolve(String scheme, [bool? legacyDark]) {
    final norm = normalizeScheme(scheme, fallbackDark: legacyDark == true && (scheme == 'white' || scheme == 'emerald'));
    switch (norm) {
      case 'red':
        return warmRedTheme;
      case 'brown':
        return antiqueBrownTheme;
      case 'black':
        return blackTheme;
      case 'white':
      default:
        return whiteTheme;
    }
  }

  ThemeData toThemeData() {
    final schemeObj = ColorScheme(
      brightness: isDark ? Brightness.dark : Brightness.light,
      primary: accent,
      onPrimary: accentFg,
      primaryContainer: accentSoft,
      onPrimaryContainer: textPrimary,
      secondary: secondaryAccent,
      onSecondary: isDark ? const Color(0xFF061224) : Colors.white,
      secondaryContainer: accentSoft,
      onSecondaryContainer: textPrimary,
      tertiaryContainer: bgSurfaceAlt,
      onTertiaryContainer: textPrimary,
      surface: bgSurface,
      onSurface: textPrimary,
      surfaceContainerLow: bgSurface,
      surfaceContainerHigh: bgSurfaceAlt,
      surfaceContainerHighest: bgSurfaceAlt,
      onSurfaceVariant: textSecondary,
      error: danger,
      onError: Colors.white,
      outline: border,
      outlineVariant: border,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: schemeObj,
      scaffoldBackgroundColor: bgCanvas,
      cardTheme: CardThemeData(
        color: bgSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: border, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: bgSurface,
        foregroundColor: textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: textPrimary,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: bgSurface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: accentSoft,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: bgSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: accent, width: 1.8),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: bgSurfaceAlt,
        selectedColor: accentSoft,
        side: BorderSide(color: border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: accentFg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
