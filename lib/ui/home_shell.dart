import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../services/usb_sync_service.dart';
import '../services/wireless_share_service.dart';
import 'screens/about_guide_screen.dart';
import 'screens/photo_album_screen.dart';
import 'screens/reels_screen.dart';
import 'screens/tools_hub_screen.dart';
import 'screens/voice_notes_screen.dart';
import 'screens/written_notes_hub_screen.dart';

/// 5-Pillar Mobile Super-App Shell:
/// 0. Reels (DEFAULT ON LAUNCH) — 8-second TikTok-style Video Note Reels
/// 1. Photo Album — Document Scanner, Handwritten Notes & Visual Properties
/// 2. Written Notes (MIDDLE ICON — Core App!) — All 13 Note Types, Sections, Calendar & Favorites
/// 3. Radio — Voice Notes & Sequential Radio Player with Second-by-Second Timestamp Markers
/// 4. Tools & Options — Themes, Languages, USB/Wireless Sync, Converters, Visual Search & Stats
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
  // Exact 5 primary tabs:
  // 0: Reels (Opens immediately on app launch!)
  // 1: Photo Album & Document Scanner
  // 2: Written Notes (MIDDLE ICON — Core classic app)
  // 3: Radio (Voice Notes + Timestamp Markers)
  // 4: Tools & Options
  int _tabIndex = 0;
  int _refreshToken = 0;
  StreamSubscription? _syncSub;
  StreamSubscription? _wirelessSub;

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

  void _bumpRefresh() => setState(() => _refreshToken++);

  void _openAboutGuidePage() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AboutGuideScreen(i18n: widget.i18n)),
    );
  }

  String _tabTitle(AppI18n i18n) {
    switch (_tabIndex) {
      case 0:
        return '🎬 ${i18n.t('reels_tab')}';
      case 1:
        return '🖼️ ${i18n.t('album_tab')}';
      case 2:
        return '📝 ${i18n.t('written_notes_tab')}';
      case 3:
        return '📻 ${i18n.t('radio_tab')}';
      case 4:
        return '🛠️ ${i18n.t('tools_options_tab')}';
      default:
        return i18n.t('app_title');
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final cs = Theme.of(context).colorScheme;
    final isTablet = MediaQuery.of(context).size.width >= 640;
    final isImmersiveReels = !isTablet && _tabIndex == 0;

    final pages = [
      ReelsScreen(
        i18n: i18n,
        isActiveTab: _tabIndex == 0,
        refreshToken: _refreshToken,
        onDataChanged: _bumpRefresh,
      ),
      PhotoAlbumScreen(
        i18n: i18n,
        refreshToken: _refreshToken,
        onDataChanged: _bumpRefresh,
      ),
      WrittenNotesHubScreen(
        i18n: i18n,
        refreshToken: _refreshToken,
        onOpenRadioTab: () => setState(() => _tabIndex = 3),
      ),
      VoiceNotesScreen(
        i18n: i18n,
        refreshToken: _refreshToken,
        onDataChanged: _bumpRefresh,
      ),
      ToolsHubScreen(
        i18n: i18n,
        currentScheme: widget.currentScheme,
        isDark: widget.isDark,
        onSelectScheme: widget.onSelectScheme,
        onToggleDark: widget.onToggleTheme,
        onSelectLanguage: widget.onSelectLanguage,
        onDataChanged: _bumpRefresh,
      ),
    ];

    // Distinctive elevated center icon for Pillar 3 (Written Notes — core app)
    Widget centerNotesIcon(bool selected) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? cs.primary : cs.primaryContainer,
          borderRadius: BorderRadius.circular(14),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: cs.primary.withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Icon(
          selected ? Icons.edit_note_rounded : Icons.edit_note_outlined,
          color: selected ? cs.onPrimary : cs.onPrimaryContainer,
          size: 26,
        ),
      );
    }

    return Scaffold(
      appBar: isImmersiveReels
          ? null
          : AppBar(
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
                      isTablet ? i18n.t('app_title') : _tabTitle(i18n),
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
                PopupMenuButton<String>(
                  tooltip: i18n.isAr ? 'التنسيقات الأربعة' : '4 Themes',
                  icon: const Icon(Icons.palette_outlined),
                  onSelected: widget.onSelectScheme,
                  itemBuilder: (_) => [
                    for (final s in AppThemePalette.supportedSchemes)
                      PopupMenuItem(
                        value: s,
                        child: Row(
                          children: [
                            Container(
                              width: 16,
                              height: 16,
                              decoration: BoxDecoration(
                                color: AppThemePalette.swatchColor(s),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.grey),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text('${s == widget.currentScheme ? '✓ ' : ''}${AppThemePalette.labelFor(s, i18n.lang)}'),
                          ],
                        ),
                      ),
                  ],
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
                      icon: const Icon(Icons.play_circle_outline),
                      selectedIcon: const Icon(Icons.play_circle_filled),
                      label: Text(i18n.t('reels_tab')),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.photo_library_outlined),
                      selectedIcon: const Icon(Icons.photo_library),
                      label: Text(i18n.t('album_tab')),
                    ),
                    NavigationRailDestination(
                      icon: centerNotesIcon(false),
                      selectedIcon: centerNotesIcon(true),
                      label: Text(i18n.t('written_notes_tab')),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.radio_outlined),
                      selectedIcon: const Icon(Icons.radio),
                      label: Text(i18n.t('radio_tab')),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.tune_outlined),
                      selectedIcon: const Icon(Icons.tune),
                      label: Text(i18n.t('tools_options_tab')),
                    ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: IndexedStack(index: _tabIndex, children: pages)),
              ],
            )
          : IndexedStack(
              index: _tabIndex,
              children: pages,
            ),
      bottomNavigationBar: isTablet
          ? null
          : NavigationBarTheme(
              data: _tabIndex == 0
                  ? NavigationBarThemeData(
                      backgroundColor: const Color(0xFF0E0E10),
                      surfaceTintColor: Colors.transparent,
                      indicatorColor: Colors.white12,
                      labelTextStyle: WidgetStateProperty.resolveWith((states) {
                        final selected = states.contains(WidgetState.selected);
                        return TextStyle(
                          fontSize: 11.5,
                          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                          color: selected ? Colors.white : Colors.white70,
                        );
                      }),
                    )
                  : const NavigationBarThemeData(),
              child: NavigationBar(
                height: 68,
                selectedIndex: _tabIndex,
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                onDestinationSelected: (i) => setState(() => _tabIndex = i),
                destinations: [
                  NavigationDestination(
                    icon: Icon(
                      Icons.play_circle_outline,
                      color: _tabIndex == 0 ? Colors.white70 : null,
                    ),
                    selectedIcon: const Icon(Icons.play_circle_filled, color: Colors.redAccent),
                    label: i18n.t('reels_tab'),
                  ),
                  NavigationDestination(
                    icon: Icon(
                      Icons.photo_library_outlined,
                      color: _tabIndex == 0 ? Colors.white70 : null,
                    ),
                    selectedIcon: const Icon(Icons.photo_library),
                    label: i18n.t('album_tab'),
                  ),
                  NavigationDestination(
                    icon: centerNotesIcon(false),
                    selectedIcon: centerNotesIcon(true),
                    label: i18n.t('written_notes_tab'),
                  ),
                  NavigationDestination(
                    icon: Icon(
                      Icons.radio_outlined,
                      color: _tabIndex == 0 ? Colors.white70 : null,
                    ),
                    selectedIcon: const Icon(Icons.radio),
                    label: i18n.t('radio_tab'),
                  ),
                  NavigationDestination(
                    icon: Icon(
                      Icons.tune_outlined,
                      color: _tabIndex == 0 ? Colors.white70 : null,
                    ),
                    selectedIcon: const Icon(Icons.tune),
                    label: i18n.t('tools_options_tab'),
                  ),
                ],
              ),
            ),
    );
  }
}
