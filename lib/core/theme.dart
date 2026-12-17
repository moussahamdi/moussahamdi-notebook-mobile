import 'package:material_ui/material_ui.dart';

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
  final Color gold;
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
    required this.gold,
    required this.success,
    required this.warning,
    required this.danger,
  });

  static const List<String> supportedSchemes = [
    'emerald',
    'forest',
    'ocean',
    'harvest',
    'terracotta',
    'royal',
  ];

  static const Map<String, Map<String, String>> schemeLabels = {
    'emerald': {'ar': 'الزمرد', 'en': 'Emerald', 'fr': 'Émeraude', 'es': 'Esmeralda', 'de': 'Smaragd', 'it': 'Smeraldo', 'zh': '祖母绿', 'ja': 'エメラルド', 'ru': 'Изумруд', 'tr': 'Zümrüt'},
    'forest': {'ar': 'الزيتون', 'en': 'Olive', 'fr': 'Olive', 'es': 'Olivo', 'de': 'Olive', 'it': 'Olivo', 'zh': '橄榄绿', 'ja': 'オリーブ', 'ru': 'Олива', 'tr': 'Zeytin'},
    'ocean': {'ar': 'الأزرق', 'en': 'Cobalt', 'fr': 'Cobalt', 'es': 'Cobalto', 'de': 'Kobalt', 'it': 'Cobalto', 'zh': '钴蓝', 'ja': 'コバルト', 'ru': 'Кобальт', 'tr': 'Kobalt'},
    'harvest': {'ar': 'الذهبي', 'en': 'Harvest', 'fr': 'Doré', 'es': 'Dorado', 'de': 'Gold', 'it': 'Dorato', 'zh': '丰收金', 'ja': 'ゴールド', 'ru': 'Золотой', 'tr': 'Altın'},
    'terracotta': {'ar': 'الطمي', 'en': 'Terracotta', 'fr': 'Terre Cuite', 'es': 'Terracota', 'de': 'Terrakotta', 'it': 'Terra Cotta', 'zh': '赤陶红', 'ja': 'テラコッタ', 'ru': 'Терракота', 'tr': 'Terrakota'},
    'royal': {'ar': 'الملكي', 'en': 'Royal', 'fr': 'Royal', 'es': 'Real', 'de': 'Indigo', 'it': 'Indaco', 'zh': '皇家靛', 'ja': 'ロイヤル', 'ru': 'Индиго', 'tr': 'Kraliyet'},
  };

  static String labelFor(String scheme, String lang) =>
      schemeLabels[scheme]?[lang] ?? schemeLabels[scheme]?['en'] ?? scheme;

  static const emeraldLight = AppThemePalette(
    scheme: 'emerald', isDark: false,
    bgCanvas: Color(0xFFF2F5F4), bgSurface: Color(0xFFFFFFFF), bgSurfaceAlt: Color(0xFFF8FAF9),
    border: Color(0xFFC8D5CF), textPrimary: Color(0xFF12231B), textSecondary: Color(0xFF304B3E), textMuted: Color(0xFF516C5F),
    accent: Color(0xFF0A7456), accentSoft: Color(0xFFD9F2E7), accentFg: Color(0xFFFFFFFF), gold: Color(0xFFC9972E),
    success: Color(0xFF166534), warning: Color(0xFF8A4B08), danger: Color(0xFFB42318),
  );
  static const emeraldDark = AppThemePalette(
    scheme: 'emerald', isDark: true,
    bgCanvas: Color(0xFF0B130F), bgSurface: Color(0xFF111E18), bgSurfaceAlt: Color(0xFF16261F),
    border: Color(0xFF2C4439), textPrimary: Color(0xFFECF3F0), textSecondary: Color(0xFFC4D4CD), textMuted: Color(0xFF95ACA1),
    accent: Color(0xFF34D3A0), accentSoft: Color(0xFF0E3B2D), accentFg: Color(0xFF04170F), gold: Color(0xFFF5B63F),
    success: Color(0xFF5BE08A), warning: Color(0xFFF7BE4B), danger: Color(0xFFFF8A80),
  );

  static const forestLight = AppThemePalette(
    scheme: 'forest', isDark: false,
    bgCanvas: Color(0xFFF4F5F2), bgSurface: Color(0xFFFFFFFF), bgSurfaceAlt: Color(0xFFF9FAF8),
    border: Color(0xFFD0D5C8), textPrimary: Color(0xFF1C2312), textSecondary: Color(0xFF404B30), textMuted: Color(0xFF616C51),
    accent: Color(0xFF476F0F), accentSoft: Color(0xFFE6F1CF), accentFg: Color(0xFFFFFFFF), gold: Color(0xFFC9972E),
    success: Color(0xFF166534), warning: Color(0xFF8A4B08), danger: Color(0xFFB42318),
  );
  static const forestDark = AppThemePalette(
    scheme: 'forest', isDark: true,
    bgCanvas: Color(0xFF0F120C), bgSurface: Color(0xFF181D12), bgSurfaceAlt: Color(0xFF1F2517),
    border: Color(0xFF3A422E), textPrimary: Color(0xFFF0F3EC), textSecondary: Color(0xFFCED4C4), textMuted: Color(0xFFA3AC95),
    accent: Color(0xFFB3D95A), accentSoft: Color(0xFF2A3A0E), accentFg: Color(0xFF141C03), gold: Color(0xFFF5B63F),
    success: Color(0xFF5BE08A), warning: Color(0xFFF7BE4B), danger: Color(0xFFFF8A80),
  );

  static const oceanLight = AppThemePalette(
    scheme: 'ocean', isDark: false,
    bgCanvas: Color(0xFFF1F3F6), bgSurface: Color(0xFFFFFFFF), bgSurfaceAlt: Color(0xFFF8F9FA),
    border: Color(0xFFC5CDD8), textPrimary: Color(0xFF121923), textSecondary: Color(0xFF303B4B), textMuted: Color(0xFF515C6C),
    accent: Color(0xFF1B5FC4), accentSoft: Color(0xFFDAE8FC), accentFg: Color(0xFFFFFFFF), gold: Color(0xFFC9972E),
    success: Color(0xFF166534), warning: Color(0xFF8A4B08), danger: Color(0xFFB42318),
  );
  static const oceanDark = AppThemePalette(
    scheme: 'ocean', isDark: true,
    bgCanvas: Color(0xFF0A0E14), bgSurface: Color(0xFF0F161F), bgSurfaceAlt: Color(0xFF141C28),
    border: Color(0xFF273549), textPrimary: Color(0xFFECEFF3), textSecondary: Color(0xFFC4CAD4), textMuted: Color(0xFF959EAC),
    accent: Color(0xFF6AAEFF), accentSoft: Color(0xFF123259), accentFg: Color(0xFF041226), gold: Color(0xFFF5B63F),
    success: Color(0xFF5BE08A), warning: Color(0xFFF7BE4B), danger: Color(0xFFFF8A80),
  );

  static const harvestLight = AppThemePalette(
    scheme: 'harvest', isDark: false,
    bgCanvas: Color(0xFFF6F4F1), bgSurface: Color(0xFFFFFFFF), bgSurfaceAlt: Color(0xFFFAF9F8),
    border: Color(0xFFD8D2C5), textPrimary: Color(0xFF231E12), textSecondary: Color(0xFF4B4230), textMuted: Color(0xFF6C6351),
    accent: Color(0xFF955807), accentSoft: Color(0xFFFBEBC6), accentFg: Color(0xFFFFFFFF), gold: Color(0xFFC9972E),
    success: Color(0xFF166534), warning: Color(0xFF8A4B08), danger: Color(0xFFB42318),
  );
  static const harvestDark = AppThemePalette(
    scheme: 'harvest', isDark: true,
    bgCanvas: Color(0xFF12100B), bgSurface: Color(0xFF1D1912), bgSurfaceAlt: Color(0xFF252017),
    border: Color(0xFF433C2D), textPrimary: Color(0xFFF3F1EC), textSecondary: Color(0xFFD4CFC4), textMuted: Color(0xFFACA495),
    accent: Color(0xFFF5B63F), accentSoft: Color(0xFF40300B), accentFg: Color(0xFF241602), gold: Color(0xFFF5B63F),
    success: Color(0xFF5BE08A), warning: Color(0xFFF7BE4B), danger: Color(0xFFFF8A80),
  );

  static const terracottaLight = AppThemePalette(
    scheme: 'terracotta', isDark: false,
    bgCanvas: Color(0xFFF6F2F1), bgSurface: Color(0xFFFFFFFF), bgSurfaceAlt: Color(0xFFFAF8F8),
    border: Color(0xFFD8CAC5), textPrimary: Color(0xFF231712), textSecondary: Color(0xFF4B3730), textMuted: Color(0xFF6C5851),
    accent: Color(0xFFB03E17), accentSoft: Color(0xFFFBE2D6), accentFg: Color(0xFFFFFFFF), gold: Color(0xFFC9972E),
    success: Color(0xFF166534), warning: Color(0xFF8A4B08), danger: Color(0xFFB42318),
  );
  static const terracottaDark = AppThemePalette(
    scheme: 'terracotta', isDark: true,
    bgCanvas: Color(0xFF120D0B), bgSurface: Color(0xFF1D1512), bgSurfaceAlt: Color(0xFF251B17),
    border: Color(0xFF43332D), textPrimary: Color(0xFFF3EEEC), textSecondary: Color(0xFFD4C8C4), textMuted: Color(0xFFAC9B95),
    accent: Color(0xFFF59868), accentSoft: Color(0xFF4A2314), accentFg: Color(0xFF260D03), gold: Color(0xFFF5B63F),
    success: Color(0xFF5BE08A), warning: Color(0xFFF7BE4B), danger: Color(0xFFFF8A80),
  );

  static const royalLight = AppThemePalette(
    scheme: 'royal', isDark: false,
    bgCanvas: Color(0xFFF3F1F6), bgSurface: Color(0xFFFFFFFF), bgSurfaceAlt: Color(0xFFF8F8FA),
    border: Color(0xFFCBC5D8), textPrimary: Color(0xFF171223), textSecondary: Color(0xFF38304B), textMuted: Color(0xFF59516C),
    accent: Color(0xFF5B3BC4), accentSoft: Color(0xFFE7E0FA), accentFg: Color(0xFFFFFFFF), gold: Color(0xFFC9972E),
    success: Color(0xFF166534), warning: Color(0xFF8A4B08), danger: Color(0xFFB42318),
  );
  static const royalDark = AppThemePalette(
    scheme: 'royal', isDark: true,
    bgCanvas: Color(0xFF0D0A14), bgSurface: Color(0xFF14101F), bgSurfaceAlt: Color(0xFF1A1428),
    border: Color(0xFF322848), textPrimary: Color(0xFFEEECF3), textSecondary: Color(0xFFC9C4D4), textMuted: Color(0xFF9C95AC),
    accent: Color(0xFFB0A2FA), accentSoft: Color(0xFF2F2560), accentFg: Color(0xFF140B30), gold: Color(0xFFF5B63F),
    success: Color(0xFF5BE08A), warning: Color(0xFFF7BE4B), danger: Color(0xFFFF8A80),
  );

  static AppThemePalette resolve(String scheme, bool isDark) {
    switch (scheme) {
      case 'forest':
        return isDark ? forestDark : forestLight;
      case 'ocean':
        return isDark ? oceanDark : oceanLight;
      case 'harvest':
        return isDark ? harvestDark : harvestLight;
      case 'terracotta':
        return isDark ? terracottaDark : terracottaLight;
      case 'royal':
        return isDark ? royalDark : royalLight;
      case 'emerald':
      default:
        return isDark ? emeraldDark : emeraldLight;
    }
  }

  ThemeData toThemeData() {
    final schemeObj = ColorScheme(
      brightness: isDark ? Brightness.dark : Brightness.light,
      primary: accent,
      onPrimary: accentFg,
      primaryContainer: accentSoft,
      onPrimaryContainer: textPrimary,
      secondary: gold,
      onSecondary: isDark ? const Color(0xFF241602) : Colors.white,
      secondaryContainer: isDark ? const Color(0xFF40300B) : const Color(0xFFFBEBC6),
      onSecondaryContainer: textPrimary,
      surface: bgSurface,
      onSurface: textPrimary,
      surfaceContainerHighest: bgSurfaceAlt,
      onSurfaceVariant: textSecondary,
      error: danger,
      onError: Colors.white,
      outline: border,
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
        backgroundColor: isDark ? bgSurface : accent,
        foregroundColor: isDark ? textPrimary : Colors.white,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: isDark ? textPrimary : Colors.white,
        ),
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
