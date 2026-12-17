import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../models/notebook_models.dart';
import '../services/usb_sync_service.dart';
import '../services/wireless_share_service.dart';
import 'screens/about_guide_screen.dart';
import 'screens/calendar_screen.dart';
import 'screens/favorites_screen.dart';
import 'screens/notes_screen.dart';
import 'screens/sections_screen.dart';
import 'screens/tools_hub_screen.dart';
import 'screens/usb_sync_screen.dart';
import 'screens/voice_notes_screen.dart';

class HomeShell extends StatefulWidget {
  final AppI18n i18n;
  final String currentScheme;
  final bool isDark;
  final ValueChanged<String> onSelectScheme;
  final VoidCallback onToggleTheme;
  final ValueChanged<String> onSelectLanguage;

  const HomeShell({
    super.key,
    required this.i18n,
    required this.currentScheme,
    required this.isDark,
    required this.onSelectScheme,
    required this.onToggleTheme,
    required this.onSelectLanguage,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  // Logical indices:
  // 0: Voice Notes (FIRST option — accessible for non-readers & field workers!)
  // 1: Notes, 2: Sections, 3: Calendar, 4: Favorites, 5: Tools, 6: USB Sync
  int _tabIndex = 0;
  int? _activeSectionId;
  String? _activeSectionTitle;
  int _refreshToken = 0;
  StreamSubscription? _syncSub;
  StreamSubscription? _wirelessSub;

  // Phone bottom bar: 5 primary destinations starting with Voice Notes FIRST
  // (Favorites & Tools are 1-tap buttons in the phone AppBar)
  static const List<int> _phoneTabMap = [0, 1, 2, 3, 6];

  @override
  void initState() {
    super.initState();
    UsbSyncService.instance.startUsbServer().catchError((_) {});
    _syncSub = UsbSyncService.instance.onSyncCompleted.listen((rep) {
      if (!mounted) return;
      setState(() => _refreshToken++);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.i18n.isAr
                ? 'تمت مزامنة USB بنجاح (+${rep.notesAdded} ملاحظة، ~${rep.notesUpdated} محدّثة)'
                : 'USB Sync completed (+${rep.notesAdded} notes, ~${rep.notesUpdated} updated)',
          ),
        ),
      );
    });
    _wirelessSub = WirelessShareService.instance.onReceived.listen((info) {
      if (!mounted) return;
      setState(() => _refreshToken++);
      final added = info['notes_added'] ?? 0;
      final upd = info['notes_updated'] ?? 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.i18n.isAr
                ? '📡 تم استلام ملاحظات لاسلكياً (+$added جديدة، ~$upd محدّثة)'
                : '📡 Received notes wirelessly (+$added new, ~$upd updated)',
          ),
        ),
      );
    });
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    _wirelessSub?.cancel();
    super.dispose();
  }

  void _openSection(SectionModel sec) {
    setState(() {
      _activeSectionId = sec.id;
      _activeSectionTitle = sec.name;
      _tabIndex = 1;
    });
  }

  void _openAboutGuidePage() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AboutGuideScreen(i18n: widget.i18n)),
    );
  }

  void _openFavoritesPage() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('⭐ ${widget.i18n.t('favorites')}')),
          body: FavoritesScreen(
            i18n: widget.i18n,
            refreshToken: _refreshToken,
          ),
        ),
      ),
    );
  }

  void _openToolsPage() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('🛠️ ${widget.i18n.t('tools')}')),
          body: ToolsHubScreen(
            i18n: widget.i18n,
            currentScheme: widget.currentScheme,
            isDark: widget.isDark,
            onSelectScheme: widget.onSelectScheme,
            onToggleDark: widget.onToggleTheme,
            onSelectLanguage: widget.onSelectLanguage,
          ),
        ),
      ),
    );
  }

  String _phoneTitle(AppI18n i18n) {
    switch (_tabIndex) {
      case 0:
        return '🎙️ ${i18n.t('voice_notes')}';
      case 1:
        return _activeSectionTitle != null ? '📁 $_activeSectionTitle' : i18n.t('notes');
      case 2:
        return i18n.t('sections');
      case 3:
        return i18n.t('calendar');
      case 4:
        return i18n.t('favorites');
      case 5:
        return i18n.t('tools');
      case 6:
        return i18n.t('usb_sync');
      default:
        return i18n.t('app_title');
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final pages = [
      VoiceNotesScreen(
        i18n: i18n,
        refreshToken: _refreshToken,
        onDataChanged: () => setState(() => _refreshToken++),
      ),
      NotesScreen(
        i18n: i18n,
        sectionId: _activeSectionId,
        sectionTitle: _activeSectionTitle,
        refreshToken: _refreshToken,
        onClearSection: () => setState(() {
          _activeSectionId = null;
          _activeSectionTitle = null;
        }),
        onOpenVoiceTab: () => setState(() => _tabIndex = 0),
      ),
      SectionsScreen(
        i18n: i18n,
        refreshToken: _refreshToken,
        onSelectSection: _openSection,
      ),
      CalendarScreen(
        i18n: i18n,
        refreshToken: _refreshToken,
      ),
      FavoritesScreen(
        i18n: i18n,
        refreshToken: _refreshToken,
      ),
      ToolsHubScreen(
        i18n: i18n,
        currentScheme: widget.currentScheme,
        isDark: widget.isDark,
        onSelectScheme: widget.onSelectScheme,
        onToggleDark: widget.onToggleTheme,
        onSelectLanguage: widget.onSelectLanguage,
      ),
      UsbSyncScreen(
        i18n: i18n,
        onDataChanged: () => setState(() => _refreshToken++),
      ),
    ];

    final isTablet = MediaQuery.of(context).size.width >= 640;
    final phoneSelected = _phoneTabMap.indexOf(_tabIndex);
    final effectivePhoneTab = phoneSelected >= 0 ? phoneSelected : 0;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: isTablet ? null : 54,
        titleSpacing: isTablet ? null : 12,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/icon.png',
                width: isTablet ? 32 : 28,
                height: isTablet ? 32 : 28,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isTablet ? i18n.t('app_title') : _phoneTitle(i18n),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: isTablet
                    ? null
                    : Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        actions: [
          if (!isTablet) ...[
            IconButton(
              tooltip: i18n.t('favorites'),
              onPressed: _openFavoritesPage,
              icon: const Icon(Icons.star_outline),
            ),
            IconButton(
              tooltip: i18n.t('tools'),
              onPressed: _openToolsPage,
              icon: const Icon(Icons.handyman_outlined),
            ),
          ],
          PopupMenuButton<String>(
            tooltip: i18n.t('lang_toggle'),
            icon: const Icon(Icons.translate),
            onSelected: widget.onSelectLanguage,
            itemBuilder: (_) => [
              for (final l in AppI18n.supportedLanguages)
                PopupMenuItem(
                  value: l,
                  child: Text('${l == i18n.lang ? '✓ ' : ''}${AppI18n.languageLabels[l]}'),
                ),
            ],
          ),
          IconButton(
            tooltip: i18n.t('theme_toggle'),
            onPressed: widget.onToggleTheme,
            icon: Icon(widget.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
          ),
          IconButton(
            tooltip: i18n.t('about_and_guide'),
            onPressed: _openAboutGuidePage,
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      body: isTablet
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _tabIndex,
                  labelType: NavigationRailLabelType.all,
                  onDestinationSelected: (i) => setState(() => _tabIndex = i),
                  destinations: [
                    NavigationRailDestination(
                      icon: const Icon(Icons.mic_none),
                      selectedIcon: const Icon(Icons.mic),
                      label: Text(i18n.t('voice_tab')),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.notes_outlined),
                      selectedIcon: const Icon(Icons.notes),
                      label: Text(i18n.t('notes')),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.folder_outlined),
                      selectedIcon: const Icon(Icons.folder),
                      label: Text(i18n.t('sections')),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.calendar_month_outlined),
                      selectedIcon: const Icon(Icons.calendar_month),
                      label: Text(i18n.t('calendar')),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.star_border),
                      selectedIcon: const Icon(Icons.star),
                      label: Text(i18n.t('favorites')),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.handyman_outlined),
                      selectedIcon: const Icon(Icons.handyman),
                      label: Text(i18n.t('tools')),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.usb_outlined),
                      selectedIcon: const Icon(Icons.usb),
                      label: Text(i18n.t('usb_sync')),
                    ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: IndexedStack(index: _tabIndex, children: pages)),
              ],
            )
          : IndexedStack(
              index: _phoneTabMap[effectivePhoneTab],
              children: pages,
            ),
      bottomNavigationBar: isTablet
          ? null
          : NavigationBar(
              height: 66,
              selectedIndex: effectivePhoneTab,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              onDestinationSelected: (i) => setState(() => _tabIndex = _phoneTabMap[i]),
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.mic_none),
                  selectedIcon: const Icon(Icons.mic),
                  label: i18n.t('voice_tab'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.notes_outlined),
                  selectedIcon: const Icon(Icons.notes),
                  label: i18n.t('notes'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.folder_outlined),
                  selectedIcon: const Icon(Icons.folder),
                  label: i18n.t('sections'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.calendar_month_outlined),
                  selectedIcon: const Icon(Icons.calendar_month),
                  label: i18n.t('calendar'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.usb_outlined),
                  selectedIcon: const Icon(Icons.usb),
                  label: i18n.t('usb_sync'),
                ),
              ],
            ),
    );
  }
}
