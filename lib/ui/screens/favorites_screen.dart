import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../models/notebook_models.dart';
import '../../services/notebook_repository.dart';
import 'note_detail_screen.dart';

class FavoritesScreen extends StatefulWidget {
  final AppI18n i18n;
  final int refreshToken;

  const FavoritesScreen({
    super.key,
    required this.i18n,
    this.refreshToken = 0,
  });

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  final _repo = NotebookRepository();
  List<FavoriteListModel> _lists = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant FavoritesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final rows = await _repo.listFavoriteLists();
    if (!mounted) return;
    setState(() {
      _lists = rows;
      _loading = false;
    });
  }

  Future<void> _openList(FavoriteListModel fav) async {
    final notes = await _repo.listNotesInFavorite(fav.id);
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        builder: (_, ctrl) => Column(
          children: [
            ListTile(
              leading: Text(fav.icon, style: const TextStyle(fontSize: 22)),
              title: Text(fav.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: fav.description.isNotEmpty ? Text(fav.description) : null,
            ),
            const Divider(height: 1),
            Expanded(
              child: notes.isEmpty
                  ? Center(child: Text(widget.i18n.t('no_notes')))
                  : ListView.separated(
                      controller: ctrl,
                      itemCount: notes.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, idx) {
                        final n = notes[idx];
                        return ListTile(
                          leading: Text(n.icon, style: const TextStyle(fontSize: 20)),
                          title: Text(n.titleLine, maxLines: 2, overflow: TextOverflow.ellipsis),
                          subtitle: Text(widget.i18n.noteTypeLabel(n.noteType)),
                          onTap: () {
                            Navigator.pop(ctx);
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => NoteDetailScreen(
                                  i18n: widget.i18n,
                                  noteId: n.id,
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_lists.isEmpty) {
      return Center(child: Text(widget.i18n.t('no_favorites')));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(14),
        itemCount: _lists.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, idx) {
          final fav = _lists[idx];
          return Card(
            child: ListTile(
              leading: Text(fav.icon, style: const TextStyle(fontSize: 22)),
              title: Text(fav.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: fav.description.isNotEmpty ? Text(fav.description) : null,
              trailing: Chip(label: Text('${fav.itemCount}')),
              onTap: () => _openList(fav),
            ),
          );
        },
      ),
    );
  }
}
