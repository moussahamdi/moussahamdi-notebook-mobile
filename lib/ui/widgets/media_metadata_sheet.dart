import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../models/notebook_models.dart';
import '../../services/notebook_repository.dart';

class MediaMetadataResult {
  final String caption;
  final String mediaKind; // used for images ('photo', 'document', 'handwritten')
  final String category;
  final List<VisualProperty> properties;
  final String objects;
  final String actions;
  final List<int> contactNoteIds;
  final String extraPeople;

  const MediaMetadataResult({
    required this.caption,
    required this.mediaKind,
    required this.category,
    required this.properties,
    required this.objects,
    required this.actions,
    required this.contactNoteIds,
    required this.extraPeople,
  });
}

/// Shared bottom sheet for tagging Visual Properties (e.g. flower color, carpet color,
/// wall color), Classifications/Categories, and Linked Contacts on both Photos and Video Reels.
Future<MediaMetadataResult?> showMediaMetadataSheet(
  BuildContext context, {
  required AppI18n i18n,
  required bool isVideo,
  String initialCaption = '',
  String initialMediaKind = 'photo',
  String initialCategory = '',
  List<VisualProperty> initialProperties = const [],
  String initialObjects = '',
  String initialActions = '',
  List<int> initialContactIds = const [],
  String initialExtraPeople = '',
}) {
  return showModalBottomSheet<MediaMetadataResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _MediaMetadataSheetBody(
      i18n: i18n,
      isVideo: isVideo,
      initialCaption: initialCaption,
      initialMediaKind: initialMediaKind,
      initialCategory: initialCategory,
      initialProperties: initialProperties,
      initialObjects: initialObjects,
      initialActions: initialActions,
      initialContactIds: initialContactIds,
      initialExtraPeople: initialExtraPeople,
    ),
  );
}

class _MediaMetadataSheetBody extends StatefulWidget {
  final AppI18n i18n;
  final bool isVideo;
  final String initialCaption;
  final String initialMediaKind;
  final String initialCategory;
  final List<VisualProperty> initialProperties;
  final String initialObjects;
  final String initialActions;
  final List<int> initialContactIds;
  final String initialExtraPeople;

  const _MediaMetadataSheetBody({
    required this.i18n,
    required this.isVideo,
    required this.initialCaption,
    required this.initialMediaKind,
    required this.initialCategory,
    required this.initialProperties,
    required this.initialObjects,
    required this.initialActions,
    required this.initialContactIds,
    required this.initialExtraPeople,
  });

  @override
  State<_MediaMetadataSheetBody> createState() => _MediaMetadataSheetBodyState();
}

class _MediaMetadataSheetBodyState extends State<_MediaMetadataSheetBody> {
  final _repo = NotebookRepository();
  late final TextEditingController _captionCtrl;
  late final TextEditingController _categoryCtrl;
  late final TextEditingController _objectsCtrl;
  late final TextEditingController _actionsCtrl;
  late final TextEditingController _extraPeopleCtrl;
  final _propKeyCtrl = TextEditingController();
  final _propValCtrl = TextEditingController();

  late String _mediaKind;
  late List<VisualProperty> _properties;
  late Set<int> _selectedContactIds;
  List<ContactRefModel> _contacts = [];
  bool _loadingContacts = true;

  @override
  void initState() {
    super.initState();
    _captionCtrl = TextEditingController(text: widget.initialCaption);
    _categoryCtrl = TextEditingController(text: widget.initialCategory);
    _objectsCtrl = TextEditingController(text: widget.initialObjects);
    _actionsCtrl = TextEditingController(text: widget.initialActions);
    _extraPeopleCtrl = TextEditingController(text: widget.initialExtraPeople);
    _mediaKind = widget.initialMediaKind;
    _properties = List<VisualProperty>.from(widget.initialProperties);
    _selectedContactIds = Set<int>.from(widget.initialContactIds);
    _loadContacts();
  }

  @override
  void dispose() {
    _captionCtrl.dispose();
    _categoryCtrl.dispose();
    _objectsCtrl.dispose();
    _actionsCtrl.dispose();
    _extraPeopleCtrl.dispose();
    _propKeyCtrl.dispose();
    _propValCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadContacts() async {
    final list = await _repo.listContactsForLinking();
    if (!mounted) return;
    setState(() {
      _contacts = list;
      _loadingContacts = false;
    });
  }

  void _addProperty([String? presetKey]) {
    if (presetKey != null) {
      _propKeyCtrl.text = presetKey;
      return;
    }
    final k = _propKeyCtrl.text.trim();
    final v = _propValCtrl.text.trim();
    if (k.isEmpty && v.isEmpty) return;
    setState(() {
      _properties.add(VisualProperty(key: k, value: v));
      _propKeyCtrl.clear();
      _propValCtrl.clear();
    });
  }

  Future<void> _createQuickContactDialog() async {
    final isAr = widget.i18n.isAr;
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final created = await showDialog<ContactRefModel>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isAr ? 'إضافة جهة اتصال سريعة' : 'Quick Add Contact'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: InputDecoration(labelText: isAr ? 'الاسم الكامل' : 'Full Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: isAr ? 'رقم الهاتف (اختياري)' : 'Phone (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(widget.i18n.t('cancel'))),
          FilledButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              final c = await _repo.createQuickContact(
                fullName: nameCtrl.text,
                phone: phoneCtrl.text,
              );
              if (ctx.mounted) Navigator.pop(ctx, c);
            },
            child: Text(widget.i18n.t('save')),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    phoneCtrl.dispose();
    if (created != null && mounted) {
      setState(() {
        _contacts = [created, ..._contacts];
        _selectedContactIds.add(created.noteId);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAr = widget.i18n.isAr;
    final cs = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final suggestedCategories = widget.isVideo
        ? (isAr
            ? ['ذكريات', 'منزل', 'نباتات', 'دراسة', 'عمل', 'عام']
            : ['Memories', 'Home', 'Plants', 'Study', 'Work', 'General'])
        : (isAr
            ? ['محاضرات', 'ملاحظات يدوية', 'مستندات دراسية', 'نباتات', 'ذكريات', 'فواتير', 'عمل']
            : ['Lectures', 'Handwritten', 'Student Docs', 'Plants', 'Memories', 'Receipts', 'Work']);

    final suggestedPropKeys = widget.isVideo
        ? (isAr
            ? ['لون السجادة', 'لون الحائط', 'لون الزهرة', 'المكان', 'الإضاءة', 'اللون']
            : ['Carpet Color', 'Wall Color', 'Flower Color', 'Place', 'Lighting', 'Color'])
        : (isAr
            ? ['لون الزهرة', 'نوع النبات', 'المادة/المقرر', 'اللون', 'لون الحائط', 'المكان']
            : ['Flower Color', 'Plant Type', 'Subject', 'Color', 'Wall Color', 'Place']);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Icon(widget.isVideo ? Icons.video_settings : Icons.photo_filter, color: cs.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.isVideo
                          ? (isAr ? 'خصائص وذكريات مقطع الفيديو (8 ثوانٍ)' : 'Video Reel Properties & Memories')
                          : (isAr ? 'خصائص وتصنيف الصورة / المستند' : 'Photo / Document Note Properties'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () {
                      // Auto-commit pending property if user typed one without pressing +
                      if (_propKeyCtrl.text.trim().isNotEmpty || _propValCtrl.text.trim().isNotEmpty) {
                        _properties.add(
                          VisualProperty(key: _propKeyCtrl.text.trim(), value: _propValCtrl.text.trim()),
                        );
                      }
                      Navigator.pop(
                        context,
                        MediaMetadataResult(
                          caption: _captionCtrl.text.trim(),
                          mediaKind: _mediaKind,
                          category: _categoryCtrl.text.trim(),
                          properties: _properties,
                          objects: _objectsCtrl.text.trim(),
                          actions: _actionsCtrl.text.trim(),
                          contactNoteIds: _selectedContactIds.toList(),
                          extraPeople: _extraPeopleCtrl.text.trim(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.check, size: 18),
                    label: Text(widget.i18n.t('save')),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.all(16),
                children: [
                  // Caption / Note title
                  TextField(
                    controller: _captionCtrl,
                    decoration: InputDecoration(
                      labelText: widget.isVideo
                          ? (isAr ? 'وصف الملاحظة المرئية (الفيديو)' : 'Video Note Caption')
                          : (isAr ? 'عنوان / ملاحظة الصورة' : 'Photo / Document Note Title'),
                      prefixIcon: Icon(widget.isVideo ? Icons.movie_outlined : Icons.description_outlined),
                    ),
                    maxLines: 2,
                  ),
                  const SizedBox(height: 14),

                  // Media Kind selector (for Images)
                  if (!widget.isVideo) ...[
                    Text(
                      isAr ? 'نوع العنصر' : 'Item Kind',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    SegmentedButton<String>(
                      segments: [
                        ButtonSegment(
                          value: 'photo',
                          icon: const Icon(Icons.photo_outlined),
                          label: Text(isAr ? 'صورة ملاحظة' : 'Photo'),
                        ),
                        ButtonSegment(
                          value: 'document',
                          icon: const Icon(Icons.document_scanner_outlined),
                          label: Text(isAr ? 'مستند' : 'Document'),
                        ),
                        ButtonSegment(
                          value: 'handwritten',
                          icon: const Icon(Icons.draw_outlined),
                          label: Text(isAr ? 'ملاحظة يدوية' : 'Handwritten'),
                        ),
                      ],
                      selected: {_mediaKind},
                      onSelectionChanged: (s) => setState(() => _mediaKind = s.first),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Classification / Category
                  TextField(
                    controller: _categoryCtrl,
                    decoration: InputDecoration(
                      labelText: isAr ? 'التصنيف لسهولة الاسترجاع' : 'Classification / Category',
                      hintText: isAr ? 'مثال: محاضرات، نباتات، ذكريات...' : 'e.g. Lectures, Plants, Memories...',
                      prefixIcon: const Icon(Icons.category_outlined),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final cat in suggestedCategories)
                        ActionChip(
                          label: Text(cat),
                          onPressed: () => setState(() => _categoryCtrl.text = cat),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Structured Visual Properties (flower color, carpet color, wall color...)
                  Row(
                    children: [
                      Icon(Icons.palette_outlined, size: 20, color: cs.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          isAr
                              ? 'الخصائص البصرية (مثل لون الزهرة، لون السجادة، لون الحائط)'
                              : 'Visual Properties (e.g. flower color, carpet color, wall color)',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final k in suggestedPropKeys)
                        ActionChip(
                          avatar: const Icon(Icons.add, size: 15),
                          label: Text(k),
                          onPressed: () => _addProperty(k),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _propKeyCtrl,
                          decoration: InputDecoration(
                            isDense: true,
                            labelText: isAr ? 'الخاصية (مثل: لون السجادة)' : 'Property (e.g. Carpet Color)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _propValCtrl,
                          decoration: InputDecoration(
                            isDense: true,
                            labelText: isAr ? 'القيمة (مثل: أحمر)' : 'Value (e.g. Red)',
                          ),
                          onSubmitted: (_) => _addProperty(),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton.filled(
                        onPressed: () => _addProperty(),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                  if (_properties.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (int i = 0; i < _properties.length; i++)
                          InputChip(
                            avatar: const Icon(Icons.label_important_outline, size: 16),
                            label: Text(
                              _properties[i].key.isEmpty
                                  ? _properties[i].value
                                  : '${_properties[i].key}: ${_properties[i].value}',
                            ),
                            onDeleted: () => setState(() => _properties.removeAt(i)),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 18),

                  // Linked Contacts (People in the Video / Photo as Memories!)
                  Row(
                    children: [
                      Icon(Icons.people_alt_outlined, size: 20, color: cs.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          isAr
                              ? 'ربط جهات الاتصال (الأشخاص المتواجدون كذكريات)'
                              : 'Link Contacts (People appearing as memories)',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _createQuickContactDialog,
                        icon: const Icon(Icons.person_add_alt_1, size: 18),
                        label: Text(isAr ? 'جديد' : 'New'),
                      ),
                    ],
                  ),
                  if (_loadingContacts)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: LinearProgressIndicator(),
                    )
                  else if (_contacts.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        isAr
                            ? 'لا توجد جهات اتصال محفوظة بعد — اضغط "جديد" لإضافة شخص وربطه بهذه الذكرى.'
                            : 'No contacts saved yet — tap "New" to add a person and link them to this memory.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final c in _contacts)
                          FilterChip(
                            avatar: const Icon(Icons.person_outline, size: 16),
                            label: Text(c.fullName),
                            selected: _selectedContactIds.contains(c.noteId),
                            onSelected: (sel) {
                              setState(() {
                                if (sel) {
                                  _selectedContactIds.add(c.noteId);
                                } else {
                                  _selectedContactIds.remove(c.noteId);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _extraPeopleCtrl,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: isAr ? 'أسماء أشخاص إضافيين (اختياري)' : 'Additional People Names (optional)',
                      prefixIcon: const Icon(Icons.group_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _objectsCtrl,
                          decoration: InputDecoration(
                            isDense: true,
                            labelText: isAr ? 'الأشياء الظاهرة' : 'Objects',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _actionsCtrl,
                          decoration: InputDecoration(
                            isDense: true,
                            labelText: isAr ? 'الأحداث / الأفعال' : 'Actions',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
