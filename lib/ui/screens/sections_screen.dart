import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../models/notebook_models.dart';
import '../../services/notebook_repository.dart';

class SectionsScreen extends StatefulWidget {
  final AppI18n i18n;
  final int refreshToken;
  final void Function(SectionModel section) onSelectSection;

  const SectionsScreen({
    super.key,
    required this.i18n,
    required this.onSelectSection,
    this.refreshToken = 0,
  });

  @override
  State<SectionsScreen> createState() => _SectionsScreenState();
}

class _SectionsScreenState extends State<SectionsScreen> {
  final _repo = NotebookRepository();
  List<SectionModel> _sections = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SectionsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final rows = await _repo.listSections();
    if (!mounted) return;
    setState(() {
      _sections = rows;
      _loading = false;
    });
  }

  Future<void> _showCreateSectionDialog() async {
    final i18n = widget.i18n;
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    int? parentId;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(i18n.t('new_section')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: InputDecoration(labelText: i18n.t('section_name')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                decoration: InputDecoration(labelText: i18n.t('section_desc')),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                isExpanded: true,
                initialValue: parentId,
                decoration: InputDecoration(labelText: i18n.t('parent_section')),
                items: [
                  DropdownMenuItem<int?>(value: null, child: Text(i18n.t('none'), overflow: TextOverflow.ellipsis)),
                  for (final s in _sections)
                    DropdownMenuItem<int?>(value: s.id, child: Text('${s.icon} ${s.name}', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setDlgState(() => parentId = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(i18n.t('cancel'))),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isNotEmpty) {
                  Navigator.pop(ctx, true);
                }
              },
              child: Text(i18n.t('save')),
            ),
          ],
        ),
      ),
    );

    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      await _repo.createSection(
        name: nameCtrl.text,
        description: descCtrl.text,
        parentId: parentId,
      );
      await _load();
    }
    nameCtrl.dispose();
    descCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final roots = _sections.where((s) => s.parentId == null).toList();
    final childrenByParent = <int, List<SectionModel>>{};
    for (final s in _sections) {
      if (s.parentId != null) {
        childrenByParent.putIfAbsent(s.parentId!, () => []).add(s);
      }
    }

    return Scaffold(
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _sections.isEmpty
              ? Center(child: Text(i18n.t('no_sections')))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
                    itemCount: roots.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, idx) {
                      final root = roots[idx];
                      final kids = childrenByParent[root.id] ?? const [];
                      if (kids.isEmpty) {
                        return _SectionTile(
                          section: root,
                          onTap: () => widget.onSelectSection(root),
                        );
                      }
                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: ExpansionTile(
                          initiallyExpanded: true,
                          leading: Text(root.icon, style: const TextStyle(fontSize: 22)),
                          title: Text(root.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: root.description.isNotEmpty ? Text(root.description) : null,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Chip(label: Text('${root.noteCount}')),
                              IconButton(
                                icon: const Icon(Icons.open_in_new, size: 18),
                                onPressed: () => widget.onSelectSection(root),
                              ),
                            ],
                          ),
                          children: [
                            for (final child in kids)
                              ListTile(
                                contentPadding: const EdgeInsetsDirectional.only(start: 36, end: 16),
                                leading: Text(child.icon, style: const TextStyle(fontSize: 18)),
                                title: Text(child.name),
                                subtitle: child.description.isNotEmpty ? Text(child.description) : null,
                                trailing: Chip(label: Text('${child.noteCount}')),
                                onTap: () => widget.onSelectSection(child),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateSectionDialog,
        icon: const Icon(Icons.create_new_folder_outlined),
        label: Text(i18n.t('new_section')),
      ),
    );
  }
}

class _SectionTile extends StatelessWidget {
  final SectionModel section;
  final VoidCallback onTap;

  const _SectionTile({required this.section, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Text(section.icon, style: const TextStyle(fontSize: 22)),
        title: Text(section.name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: section.description.isNotEmpty ? Text(section.description) : null,
        trailing: Chip(label: Text('${section.noteCount}')),
        onTap: onTap,
      ),
    );
  }
}
