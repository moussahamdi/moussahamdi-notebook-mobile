import 'package:material_ui/material_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;

import 'core/i18n.dart';
import 'core/theme.dart';
import 'services/notebook_repository.dart';
import 'ui/home_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MoussaHamdiNotebookApp());
}

class MoussaHamdiNotebookApp extends StatefulWidget {
  const MoussaHamdiNotebookApp({super.key});

  @override
  State<MoussaHamdiNotebookApp> createState() => _MoussaHamdiNotebookAppState();
}

class _MoussaHamdiNotebookAppState extends State<MoussaHamdiNotebookApp> {
  final _repo = NotebookRepository();
  String _scheme = 'white';
  String _lang = 'ar';

  bool get _isDark => _scheme == 'black';

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final theme = await _repo.getSetting('theme', fallback: 'light');
    final rawScheme = await _repo.getSetting('color_scheme', fallback: 'white');
    final lang = await _repo.getSetting('lang', fallback: 'ar');
    if (!mounted) return;
    setState(() {
      _scheme = AppThemePalette.normalizeScheme(rawScheme, fallbackDark: theme == 'dark');
      _lang = AppI18n.supportedLanguages.contains(lang) ? lang : 'ar';
    });
  }

  void _setScheme(String s) {
    final norm = AppThemePalette.normalizeScheme(s);
    setState(() => _scheme = norm);
    _repo.setSetting('color_scheme', norm);
    _repo.setSetting('theme', norm == 'black' ? 'dark' : 'light');
  }

  void _toggleTheme() {
    _setScheme(_isDark ? 'white' : 'black');
  }

  void _setLang(String l) {
    setState(() => _lang = l);
    _repo.setSetting('lang', l);
  }

  @override
  Widget build(BuildContext context) {
    final i18n = AppI18n(_lang);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'MOUSSAHAMDI Notebook',
      locale: Locale(_lang),
      supportedLocales: const [
        Locale('ar'),
        Locale('en'),
        Locale('fr'),
        Locale('es'),
        Locale('de'),
        Locale('it'),
        Locale('zh'),
        Locale('ja'),
        Locale('ru'),
        Locale('tr'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      theme: AppThemePalette.resolve(_scheme).toThemeData(),
      darkTheme: AppThemePalette.blackTheme.toThemeData(),
      themeMode: _isDark ? ThemeMode.dark : ThemeMode.light,
      home: HomeShell(
        i18n: i18n,
        currentScheme: _scheme,
        isDark: _isDark,
        onSelectScheme: _setScheme,
        onToggleTheme: _toggleTheme,
        onSelectLanguage: _setLang,
      ),
    );
  }
}
