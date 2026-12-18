import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../models/notebook_models.dart';
import 'calendar_screen.dart';
import 'favorites_screen.dart';
import 'notes_screen.dart';
import 'sections_screen.dart';

/// Pillar 3 (Center / Middle Icon of the 5 Bottom Tabs):
/// The original core Written Notes application — housing all 13 Note Types,
/// Hierarchical Sections, Appointments Calendar, and Favorites lists seamlessly.
class WrittenNotesHubScreen extends StatefulWidget {
  final AppI18n i18n;
  final int refreshToken;
  final VoidCallback? onOpenRadioTab;

  const WrittenNotesHubScreen({
    super.key,
    required this.i18n,
    this.refreshToken = 0,
    this.onOpenRadioTab,
  });

  @override
  State<WrittenNotesHubScreen> createState() => _WrittenNotesHubScreenState();
}

class _WrittenNotesHubScreenState extends State<WrittenNotesHubScreen> {
  int _subIndex = 0; // 0: Notes, 1: Sections, 2: Calendar, 3: Favorites
  int? _activeSectionId;
  String? _activeSectionTitle;

  void _openSection(SectionModel sec) {
    setState(() {
      _activeSectionId = sec.id;
      _activeSectionTitle = sec.name;
      _subIndex = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final cs = Theme.of(context).colorScheme;

    return Column(
      children: [
        // Compact segmented sub-navigation bar for all classic core modules
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLow,
            border: Border(bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.45))),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _subPill(
                  index: 0,
                  icon: Icons.notes_rounded,
                  label: _activeSectionTitle != null ? '📁 $_activeSectionTitle' : i18n.t('notes'),
                  cs: cs,
                ),
                const SizedBox(width: 6),
                _subPill(
                  index: 1,
                  icon: Icons.folder_outlined,
                  label: i18n.t('sections'),
                  cs: cs,
                ),
                const SizedBox(width: 6),
                _subPill(
                  index: 2,
                  icon: Icons.calendar_month_outlined,
                  label: i18n.t('calendar'),
                  cs: cs,
                ),
                const SizedBox(width: 6),
                _subPill(
                  index: 3,
                  icon: Icons.star_outline_rounded,
                  label: i18n.t('favorites'),
                  cs: cs,
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _subIndex,
            children: [
              NotesScreen(
                i18n: i18n,
                sectionId: _activeSectionId,
                sectionTitle: _activeSectionTitle,
                refreshToken: widget.refreshToken,
                onClearSection: () => setState(() {
                  _activeSectionId = null;
                  _activeSectionTitle = null;
                }),
                onOpenVoiceTab: widget.onOpenRadioTab,
              ),
              SectionsScreen(
                i18n: i18n,
                refreshToken: widget.refreshToken,
                onSelectSection: _openSection,
              ),
              CalendarScreen(
                i18n: i18n,
                refreshToken: widget.refreshToken,
              ),
              FavoritesScreen(
                i18n: i18n,
                refreshToken: widget.refreshToken,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _subPill({
    required int index,
    required IconData icon,
    required String label,
    required ColorScheme cs,
  }) {
    final selected = _subIndex == index;
    return ChoiceChip(
      avatar: Icon(
        icon,
        size: 17,
        color: selected ? cs.onSecondaryContainer : cs.onSurfaceVariant,
      ),
      label: Text(
        label,
        style: TextStyle(
          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          fontSize: 13,
        ),
      ),
      selected: selected,
      onSelected: (_) => setState(() => _subIndex = index),
    );
  }
}
