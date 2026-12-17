import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../models/notebook_models.dart';
import '../../services/notebook_repository.dart';
import 'note_detail_screen.dart';
import 'note_editor_screen.dart';

class NotesScreen extends StatefulWidget {
  final AppI18n i18n;
  final int? sectionId;
  final String? sectionTitle;
  final VoidCallback? onClearSection;
  final VoidCallback? onOpenVoiceTab;
  final int refreshToken;

  const NotesScreen({
    super.key,
    required this.i18n,
    this.sectionId,
    this.sectionTitle,
    this.onClearSection,
    this.onOpenVoiceTab,
    this.refreshToken = 0,
  });

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _repo = NotebookRepository();
  final _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  List<NoteModel> _notes = [];
  String? _selectedType;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant NotesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sectionId != widget.sectionId ||
        oldWidget.refreshToken != widget.refreshToken) {
      _load();
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String _) {
    setState(() {});
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), _load);
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final rows = await _repo.listNotes(
      query: _searchCtrl.text,
      sectionId: widget.sectionId,
      noteType: _selectedType,
      limit: 100,
    );
    if (!mounted) return;
    setState(() {
      _notes = rows;
      _loading = false;
    });
  }

  Future<void> _openCreate() async {
    final i18n = widget.i18n;
    final chosenType = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          minChildSize: 0.45,
          maxChildSize: 0.9,
          builder: (_, scrollCtrl) {
            final cs = Theme.of(ctx).colorScheme;
            final cols = MediaQuery.of(ctx).size.width >= 600 ? 3 : 2;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => Navigator.pop(ctx, '__quick_voice__'),
                    icon: const Icon(Icons.mic, size: 24),
                    label: Text(
                      '🎙️ ${i18n.t('quick_voice_note')}',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Text(
                    i18n.isAr ? 'أو اختر نوع الملاحظة (13 نوعاً)' : 'Or Choose Note Type (13 types)',
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                Expanded(
                  child: GridView.builder(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(14, 2, 14, 20),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 2.75,
                    ),
                    itemCount: AppI18n.noteTypes.length,
                    itemBuilder: (_, idx) {
                      final t = AppI18n.noteTypes[idx];
                      return Card(
                        margin: EdgeInsets.zero,
                        color: cs.surfaceContainerLow,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => Navigator.pop(ctx, t),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            child: Row(
                              children: [
                                Text(AppI18n.noteTypeIcons[t] ?? '📝', style: const TextStyle(fontSize: 20)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    i18n.noteTypeLabel(t),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
    if (chosenType == null || !mounted) return;
    if (chosenType == '__quick_voice__') {
      widget.onOpenVoiceTab?.call();
      return;
    }
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => NoteEditorScreen(
          i18n: i18n,
          initialSectionId: widget.sectionId,
          initialNoteType: chosenType,
        ),
      ),
    );
    if (created == true) {
      await _load();
    }
  }

  Future<void> _openDetail(NoteModel note) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => NoteDetailScreen(
          i18n: widget.i18n,
          noteId: note.id,
        ),
      ),
    );
    if (changed == true) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      body: Column(
        children: [
          if (widget.sectionTitle != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: cs.primaryContainer.withValues(alpha: 0.6),
              child: Row(
                children: [
                  const Text('📁 ', style: TextStyle(fontSize: 18)),
                  Expanded(
                    child: Text(
                      widget.sectionTitle!,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                  ),
                  if (widget.onClearSection != null)
                    TextButton.icon(
                      onPressed: widget.onClearSection,
                      icon: const Icon(Icons.close, size: 18),
                      label: Text(i18n.t('all_notes')),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: TextField(
              controller: _searchCtrl,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                isDense: true,
                hintText: i18n.t('search_hint'),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() {});
                          _load();
                        },
                      )
                    : null,
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    label: Text(i18n.t('all_types')),
                    selected: _selectedType == null,
                    onSelected: (_) {
                      setState(() => _selectedType = null);
                      _load();
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    label: Text('🎙️ ${i18n.t('voice_filter')}'),
                    selected: _selectedType == 'voice',
                    onSelected: (sel) {
                      setState(() => _selectedType = sel ? 'voice' : null);
                      _load();
                    },
                  ),
                ),
                for (final t in AppI18n.noteTypes)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      label: Text('${AppI18n.noteTypeIcons[t]} ${i18n.noteTypeLabel(t)}'),
                      selected: _selectedType == t,
                      onSelected: (sel) {
                        setState(() => _selectedType = sel ? t : null);
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _notes.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.note_alt_outlined, size: 64, color: cs.primary.withValues(alpha: 0.45)),
                              const SizedBox(height: 14),
                              Text(
                                i18n.t('no_notes'),
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final isWide = constraints.maxWidth >= 700;
                            if (isWide) {
                              return GridView.builder(
                                padding: const EdgeInsets.fromLTRB(14, 4, 14, 90),
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  crossAxisSpacing: 12,
                                  mainAxisSpacing: 12,
                                  childAspectRatio: 2.05,
                                ),
                                itemCount: _notes.length,
                                itemBuilder: (_, idx) => _NoteCard(
                                  note: _notes[idx],
                                  i18n: i18n,
                                  onTap: () => _openDetail(_notes[idx]),
                                ),
                              );
                            }
                            return ListView.separated(
                              padding: const EdgeInsets.fromLTRB(14, 4, 14, 90),
                              itemCount: _notes.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 10),
                              itemBuilder: (_, idx) => _NoteCard(
                                note: _notes[idx],
                                i18n: i18n,
                                onTap: () => _openDetail(_notes[idx]),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreate,
        icon: const Icon(Icons.add),
        label: Text(i18n.t('new_note')),
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  final NoteModel note;
  final AppI18n i18n;
  final VoidCallback onTap;

  const _NoteCard({
    required this.note,
    required this.i18n,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dateShort = note.updatedAt.length >= 16
        ? note.updatedAt.substring(0, 16).replaceFirst('T', ' ')
        : note.updatedAt;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(note.icon, style: const TextStyle(fontSize: 18)),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      i18n.noteTypeLabel(note.noteType),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onPrimaryContainer),
                    ),
                  ),
                  if (note.sectionName != null && note.sectionName!.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '📁 ${note.sectionName}',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (note.isPinned)
                    Icon(Icons.push_pin, size: 16, color: cs.secondary),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                note.body,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.4),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (note.commentCount > 0) ...[
                    Icon(Icons.comment_outlined, size: 14, color: cs.onSurfaceVariant),
                    const SizedBox(width: 3),
                    Text('${note.commentCount}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                    const SizedBox(width: 10),
                  ],
                  if (note.imageCount > 0) ...[
                    Icon(Icons.image_outlined, size: 14, color: cs.onSurfaceVariant),
                    const SizedBox(width: 3),
                    Text('${note.imageCount}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                    const SizedBox(width: 10),
                  ],
                  if (note.audioCount > 0) ...[
                    Icon(Icons.mic_none, size: 14, color: cs.primary),
                    const SizedBox(width: 3),
                    Text('${note.audioCount}', style: TextStyle(fontSize: 12, color: cs.primary)),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      note.tagList.map((t) => '#$t').join(' '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: cs.primary),
                    ),
                  ),
                  Text(
                    dateShort,
                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
