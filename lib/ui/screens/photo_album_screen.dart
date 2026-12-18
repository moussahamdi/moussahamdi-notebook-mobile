import 'dart:async';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/database_helper.dart';
import '../../core/i18n.dart';
import '../../models/notebook_models.dart';
import '../../services/document_scanner_service.dart';
import '../../services/notebook_repository.dart';
import '../widgets/media_metadata_sheet.dart';
import 'document_scanner_screen.dart';
import 'note_detail_screen.dart';

/// Pillar 2: Photo Album, Student Document Scanner, Handwritten Notes Classifier,
/// and Visual Properties Note Explorer (e.g. flower color, plant species, linked contacts).
class PhotoAlbumScreen extends StatefulWidget {
  final AppI18n i18n;
  final int refreshToken;
  final VoidCallback? onDataChanged;

  const PhotoAlbumScreen({
    super.key,
    required this.i18n,
    this.refreshToken = 0,
    this.onDataChanged,
  });

  @override
  State<PhotoAlbumScreen> createState() => _PhotoAlbumScreenState();
}

class _PhotoAlbumScreenState extends State<PhotoAlbumScreen> {
  final _repo = NotebookRepository();
  final _picker = ImagePicker();
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  Directory? _dataDir;
  List<NoteImageModel> _images = [];
  List<String> _categories = [];
  List<ContactRefModel> _contacts = [];
  String _selectedKind = 'all'; // 'all', 'document', 'handwritten', 'photo'
  String? _selectedCategory;
  int? _selectedContactId;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PhotoAlbumScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _load();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final dir = await DatabaseHelper.instance.dataDir;
    final imgs = await _repo.listAlbumImages(
      query: _searchCtrl.text,
      mediaKind: _selectedKind,
      category: _selectedCategory,
      contactNoteId: _selectedContactId,
    );
    final cats = await _repo.listImageCategories();
    final contacts = await _repo.listContactsForLinking();
    if (!mounted) return;
    setState(() {
      _dataDir = dir;
      _images = imgs;
      _categories = cats;
      _contacts = contacts;
      _loading = false;
    });
  }

  void _onSearchChanged(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), _load);
  }

  Future<void> _capturePhotoNote({
    required String mediaKind,
    required ImageSource source,
    bool openScanner = false,
  }) async {
    final isAr = widget.i18n.isAr;
    try {
      final picked = await _picker.pickImage(source: source, imageQuality: 92);
      if (picked == null || !mounted) return;

      File fileToSave = File(picked.path);
      if (openScanner) {
        final mode = mediaKind == 'handwritten'
            ? DocumentFilterMode.handwrittenBoost
            : DocumentFilterMode.documentColor;
        final scanned = await Navigator.of(context).push<File>(
          MaterialPageRoute(
            builder: (_) => DocumentScannerScreen(
              i18n: widget.i18n,
              sourceFile: fileToSave,
              initialMode: mode,
            ),
          ),
        );
        if (scanned == null || !mounted) return;
        fileToSave = scanned;
      }

      final defaultCat = mediaKind == 'document'
          ? (isAr ? 'مستندات دراسية' : 'Student Docs')
          : (mediaKind == 'handwritten'
              ? (isAr ? 'ملاحظات يدوية' : 'Handwritten')
              : '');

      final meta = await showMediaMetadataSheet(
        context,
        i18n: widget.i18n,
        isVideo: false,
        initialMediaKind: mediaKind,
        initialCategory: defaultCat,
      );
      if (meta == null || !mounted) return;

      await _repo.createPhotoNote(
        sourceFile: fileToSave,
        caption: meta.caption,
        mediaKind: meta.mediaKind,
        category: meta.category,
        properties: meta.properties,
        objects: meta.objects,
        actions: meta.actions,
        contactNoteIds: meta.contactNoteIds,
        extraPeople: meta.extraPeople,
      );
      widget.onDataChanged?.call();
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              mediaKind == 'document'
                  ? (isAr ? 'تم تحويل الصورة وحفظها كمستند مصنّف 📄' : 'Document scanned and saved 📄')
                  : (mediaKind == 'handwritten'
                      ? (isAr ? 'تم حفظ الملاحظة اليدوية وتصنيفها ✍️' : 'Handwritten note saved & classified ✍️')
                      : (isAr ? 'تم حفظ الصورة كملاحظة بخصائصها 🖼️' : 'Photo note saved with properties 🖼️')),
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isAr ? 'تعذر التقاط الصورة: $e' : 'Capture failed: $e')),
      );
    }
  }

  Future<void> _pickSourceAndCapture({
    required String mediaKind,
    required bool openScanner,
  }) async {
    final isAr = widget.i18n.isAr;
    final src = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.camera_alt)),
              title: Text(isAr ? 'التقاط بالكاميرا' : 'Take Photo with Camera'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.photo_library_outlined)),
              title: Text(isAr ? 'اختيار من المعرض' : 'Choose from Gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (src != null && mounted) {
      await _capturePhotoNote(
        mediaKind: mediaKind,
        source: src,
        openScanner: openScanner,
      );
    }
  }

  Future<void> _openDetail(NoteImageModel item) async {
    if (_dataDir == null) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _PhotoNoteDetailScreen(
          i18n: widget.i18n,
          image: item,
          dataDir: _dataDir!,
          contacts: _contacts,
        ),
      ),
    );
    if (changed == true) {
      widget.onDataChanged?.call();
      await _load();
    }
  }

  String _kindBadge(String kind, bool isAr) {
    switch (kind) {
      case 'document':
        return isAr ? '📄 مستند' : '📄 Doc';
      case 'handwritten':
        return isAr ? '✍️ يدوي' : '✍️ Hand';
      default:
        return isAr ? '🖼️ صورة' : '🖼️ Photo';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAr = widget.i18n.isAr;
    final cs = Theme.of(context).colorScheme;
    final width = MediaQuery.of(context).size.width;
    final cols = width >= 900 ? 4 : (width >= 600 ? 3 : 2);

    return Scaffold(
      body: Column(
        children: [
          // 3 Quick-Action Capture Cards: Document Scan | Handwritten Note | Photo Note
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: _QuickCaptureCard(
                    icon: Icons.document_scanner_rounded,
                    title: isAr ? 'تحويل لمستند' : 'Scan Doc',
                    subtitle: isAr ? 'للطلاب والأوراق' : 'Student pages',
                    color: cs.primaryContainer,
                    onColor: cs.onPrimaryContainer,
                    onTap: () => _pickSourceAndCapture(mediaKind: 'document', openScanner: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickCaptureCard(
                    icon: Icons.draw_rounded,
                    title: isAr ? 'ملاحظة يدوية' : 'Handwritten',
                    subtitle: isAr ? 'تصوير وتصنيف' : 'Capture & tag',
                    color: cs.secondaryContainer,
                    onColor: cs.onSecondaryContainer,
                    onTap: () => _pickSourceAndCapture(mediaKind: 'handwritten', openScanner: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickCaptureCard(
                    icon: Icons.add_a_photo_rounded,
                    title: isAr ? 'صورة ملاحظة' : 'Photo Note',
                    subtitle: isAr ? 'خصائص وألوان' : 'Props & colors',
                    color: cs.tertiaryContainer,
                    onColor: cs.onTertiaryContainer,
                    onTap: () => _pickSourceAndCapture(mediaKind: 'photo', openScanner: false),
                  ),
                ),
              ],
            ),
          ),

          // Search Bar (searches captions, categories, flower color / properties, people)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
            child: TextField(
              controller: _searchCtrl,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search),
                hintText: isAr
                    ? 'ابحث بالخصائص (لون الزهرة، التصنيف، الأشخاص، الوصف)...'
                    : 'Search by properties (flower color, category, people)...',
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          _load();
                        },
                      )
                    : null,
              ),
            ),
          ),

          // Kind & Category Filter Ribbon
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                _kindChip('all', isAr ? 'الكل' : 'All'),
                _kindChip('document', isAr ? '📄 مستندات' : '📄 Documents'),
                _kindChip('handwritten', isAr ? '✍️ ملاحظات يدوية' : '✍️ Handwritten'),
                _kindChip('photo', isAr ? '🖼️ صور' : '🖼️ Photos'),
                for (final cat in _categories)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: FilterChip(
                      label: Text('📂 $cat'),
                      selected: _selectedCategory == cat,
                      onSelected: (_) {
                        setState(() => _selectedCategory = _selectedCategory == cat ? null : cat);
                        _load();
                      },
                    ),
                  ),
                for (final c in _contacts)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: FilterChip(
                      label: Text('👤 ${c.fullName}'),
                      selected: _selectedContactId == c.noteId,
                      onSelected: (_) {
                        setState(() => _selectedContactId = _selectedContactId == c.noteId ? null : c.noteId);
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // Photo Notes & Scanned Documents Grid
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _images.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.photo_album_outlined, size: 64, color: cs.outline),
                              const SizedBox(height: 12),
                              Text(
                                isAr
                                    ? 'ألبومك فارغ حالياً.\nصوّر مستنداً دراسياً أو ملاحظة مكتوبة باليد أو التقط صورة وأضف خصائصها مثل لون الزهرة!'
                                    : 'Your Photo Album is empty.\nScan a student document, capture handwritten notes, or save photo notes with custom properties!',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: GridView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: 0.78,
                          ),
                          itemCount: _images.length,
                          itemBuilder: (_, idx) {
                            final item = _images[idx];
                            final file = _dataDir != null
                                ? File(p.join(_dataDir!.path, 'images', item.filename))
                                : null;
                            final exists = file != null && file.existsSync();
                            final firstProp = item.properties.isNotEmpty
                                ? (item.properties.first.key.isEmpty
                                    ? item.properties.first.value
                                    : '${item.properties.first.key}: ${item.properties.first.value}')
                                : item.objectProperties;

                            return Card(
                              clipBehavior: Clip.antiAlias,
                              elevation: 1.5,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              child: InkWell(
                                onTap: () => _openDetail(item),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          if (exists)
                                            Image.file(file, fit: BoxFit.cover)
                                          else
                                            Container(
                                              color: cs.surfaceContainerHighest,
                                              child: const Icon(Icons.broken_image_outlined, size: 42),
                                            ),
                                          // Kind badge
                                          PositionedDirectional(
                                            top: 6,
                                            start: 6,
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: Colors.black.withValues(alpha: 0.68),
                                                borderRadius: BorderRadius.circular(10),
                                              ),
                                              child: Text(
                                                _kindBadge(item.mediaKind, isAr),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (item.category.isNotEmpty)
                                            PositionedDirectional(
                                              top: 6,
                                              end: 6,
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: cs.primary.withValues(alpha: 0.88),
                                                  borderRadius: BorderRadius.circular(10),
                                                ),
                                                child: Text(
                                                  item.category,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: cs.onPrimary,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(9, 7, 9, 8),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.caption.isNotEmpty
                                                ? item.caption
                                                : (item.noteBody?.split('\n').first ?? item.filename),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                          ),
                                          if (firstProp.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              '🎨 $firstProp',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                                    color: cs.primary,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                          ],
                                          if (item.people.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              '👤 ${item.people}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context).textTheme.bodySmall,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _kindChip(String value, String label) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: _selectedKind == value,
        onSelected: (_) {
          setState(() => _selectedKind = value);
          _load();
        },
      ),
    );
  }
}

class _QuickCaptureCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final Color onColor;
  final VoidCallback onTap;

  const _QuickCaptureCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: onColor, size: 26),
              const SizedBox(height: 4),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: onColor, fontWeight: FontWeight.w800, fontSize: 12.5),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: onColor.withValues(alpha: 0.8), fontSize: 10.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhotoNoteDetailScreen extends StatefulWidget {
  final AppI18n i18n;
  final NoteImageModel image;
  final Directory dataDir;
  final List<ContactRefModel> contacts;

  const _PhotoNoteDetailScreen({
    required this.i18n,
    required this.image,
    required this.dataDir,
    required this.contacts,
  });

  @override
  State<_PhotoNoteDetailScreen> createState() => _PhotoNoteDetailScreenState();
}

class _PhotoNoteDetailScreenState extends State<_PhotoNoteDetailScreen> {
  final _repo = NotebookRepository();
  late NoteImageModel _item;
  bool _changed = false;
  int _imgKey = 0;

  @override
  void initState() {
    super.initState();
    _item = widget.image;
  }

  File get _file => File(p.join(widget.dataDir.path, 'images', _item.filename));

  Future<void> _editMetadata() async {
    final res = await showMediaMetadataSheet(
      context,
      i18n: widget.i18n,
      isVideo: false,
      initialCaption: _item.caption,
      initialMediaKind: _item.mediaKind,
      initialCategory: _item.category,
      initialProperties: _item.properties,
      initialObjects: _item.objects,
      initialActions: _item.actions,
      initialContactIds: _item.contactIds,
    );
    if (res == null || !mounted) return;
    await _repo.updateImageMetadata(
      imageId: _item.id,
      caption: res.caption,
      mediaKind: res.mediaKind,
      category: res.category,
      properties: res.properties,
      objects: res.objects,
      actions: res.actions,
      contactNoteIds: res.contactNoteIds,
      extraPeople: res.extraPeople,
    );
    _changed = true;
    final refreshed = await _repo.listAlbumImages(limit: 300);
    final match = refreshed.where((e) => e.id == _item.id);
    if (mounted && match.isNotEmpty) {
      setState(() => _item = match.first);
    }
  }

  Future<void> _enhanceAsDocument() async {
    if (!await _file.exists() || !mounted) return;
    final scanned = await Navigator.of(context).push<File>(
      MaterialPageRoute(
        builder: (_) => DocumentScannerScreen(
          i18n: widget.i18n,
          sourceFile: _file,
          initialMode: _item.mediaKind == 'handwritten'
              ? DocumentFilterMode.handwrittenBoost
              : DocumentFilterMode.documentColor,
        ),
      ),
    );
    if (scanned == null || !mounted) return;
    await _repo.replaceImageFile(_item.id, scanned);
    imageCache.clear();
    imageCache.clearLiveImages();
    _changed = true;
    setState(() => _imgKey++);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.i18n.isAr ? 'تم تحديث الصورة بنسخة المستند المحسّنة 📄' : 'Updated with enhanced document scan 📄',
          ),
        ),
      );
    }
  }

  Future<void> _delete() async {
    final isAr = widget.i18n.isAr;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(widget.i18n.t('confirm_delete')),
        content: Text(isAr ? 'هل تريد حذف هذه الصورة من الألبوم؟' : 'Delete this photo from the album?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(widget.i18n.t('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(widget.i18n.t('delete')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _repo.deleteImage(_item.id);
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAr = widget.i18n.isAr;
    final cs = Theme.of(context).colorScheme;
    final linkedContacts = widget.contacts.where((c) => _item.contactIds.contains(c.noteId)).toList();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_item.caption.isEmpty ? (isAr ? 'تفاصيل الصورة' : 'Photo Note') : _item.caption),
          actions: [
            IconButton(
              tooltip: isAr ? 'تحويل / تحسين كمستند' : 'Enhance as Document',
              onPressed: _enhanceAsDocument,
              icon: const Icon(Icons.document_scanner_outlined),
            ),
            IconButton(
              tooltip: isAr ? 'تعديل الخصائص والتصنيف' : 'Edit Properties & Category',
              onPressed: _editMetadata,
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: isAr ? 'فتح الملاحظة المرتبطة' : 'Open Linked Note',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => NoteDetailScreen(i18n: widget.i18n, noteId: _item.noteId),
                ),
              ),
              icon: const Icon(Icons.open_in_new),
            ),
            IconButton(
              tooltip: widget.i18n.t('delete'),
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            // Zoomable Photo / Scanned Document
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Container(
                height: 360,
                color: Colors.black,
                child: _file.existsSync()
                    ? InteractiveViewer(
                        minScale: 1.0,
                        maxScale: 4.5,
                        child: Image.file(
                          _file,
                          key: ValueKey('img_${_item.id}_$_imgKey'),
                          fit: BoxFit.contain,
                        ),
                      )
                    : const Center(child: Icon(Icons.broken_image_outlined, color: Colors.white54, size: 64)),
              ),
            ),
            const SizedBox(height: 14),

            // Metadata & Classification Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Chip(
                          avatar: Icon(
                            _item.mediaKind == 'document'
                                ? Icons.document_scanner_outlined
                                : (_item.mediaKind == 'handwritten'
                                    ? Icons.draw_outlined
                                    : Icons.photo_outlined),
                            size: 16,
                          ),
                          label: Text(
                            _item.mediaKind == 'document'
                                ? (isAr ? 'مستند محوّل' : 'Scanned Document')
                                : (_item.mediaKind == 'handwritten'
                                    ? (isAr ? 'ملاحظة يدوية' : 'Handwritten Note')
                                    : (isAr ? 'صورة ملاحظة' : 'Photo Note')),
                          ),
                        ),
                        if (_item.category.isNotEmpty)
                          Chip(
                            avatar: const Icon(Icons.category_outlined, size: 16),
                            label: Text(_item.category),
                          ),
                      ],
                    ),
                    if (_item.caption.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      SelectableText(
                        _item.caption,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                    if (_item.properties.isNotEmpty) ...[
                      const Divider(height: 22),
                      Text(
                        isAr ? '🎨 الخصائص البصرية' : '🎨 Visual Properties',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final prop in _item.properties)
                            Chip(
                              backgroundColor: cs.primaryContainer,
                              label: Text(
                                prop.key.isEmpty ? prop.value : '${prop.key}: ${prop.value}',
                                style: TextStyle(color: cs.onPrimaryContainer, fontWeight: FontWeight.w700),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (linkedContacts.isNotEmpty || _item.people.isNotEmpty) ...[
                      const Divider(height: 22),
                      Text(
                        isAr ? '👥 الأشخاص وجهات الاتصال المرتبطة' : '👥 Linked Contacts & People',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final c in linkedContacts)
                            ActionChip(
                              avatar: const Icon(Icons.person, size: 16),
                              label: Text(c.fullName),
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => NoteDetailScreen(i18n: widget.i18n, noteId: c.noteId),
                                ),
                              ),
                            ),
                          if (linkedContacts.isEmpty && _item.people.isNotEmpty)
                            Chip(label: Text(_item.people)),
                        ],
                      ),
                    ],
                    if (_item.objects.isNotEmpty || _item.actions.isNotEmpty) ...[
                      const Divider(height: 22),
                      if (_item.objects.isNotEmpty)
                        Text('${isAr ? "الأشياء:" : "Objects:"} ${_item.objects}'),
                      if (_item.actions.isNotEmpty)
                        Text('${isAr ? "الأحداث:" : "Actions:"} ${_item.actions}'),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _editMetadata,
                            icon: const Icon(Icons.palette_outlined),
                            label: Text(isAr ? 'تعديل الخصائص' : 'Edit Properties'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _enhanceAsDocument,
                            icon: const Icon(Icons.document_scanner),
                            label: Text(isAr ? 'تحسين كمستند' : 'Scan Filter'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
