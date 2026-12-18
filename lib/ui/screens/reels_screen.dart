import 'dart:async';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:video_player/video_player.dart';

import '../../core/database_helper.dart';
import '../../core/i18n.dart';
import '../../models/notebook_models.dart';
import '../../services/notebook_repository.dart';
import '../../services/reel_rules.dart';
import '../widgets/media_metadata_sheet.dart';
import 'note_detail_screen.dart';

/// Pillar 1 (Default Landing Tab):
/// Vertical TikTok-style 8-second Video Note Reels feed.
/// - Records 8s video notes directly from camera (or imports clips, played in 8s loops)
/// - Daily Like rule: unlimited cumulative likes across days, max 1 like per reel per day
/// - Daily View rule: unlimited replays, counted up to 5 views per reel per day
/// - Visual Properties (carpet color, wall color, flower color...) & Linked Contacts memories
class ReelsScreen extends StatefulWidget {
  final AppI18n i18n;
  final bool isActiveTab;
  final int refreshToken;
  final VoidCallback? onDataChanged;

  const ReelsScreen({
    super.key,
    required this.i18n,
    required this.isActiveTab,
    this.refreshToken = 0,
    this.onDataChanged,
  });

  @override
  State<ReelsScreen> createState() => _ReelsScreenState();
}

class _ReelsScreenState extends State<ReelsScreen> {
  final _repo = NotebookRepository();
  final _picker = ImagePicker();
  final _pageCtrl = PageController();
  final _searchCtrl = TextEditingController();

  List<VideoReelModel> _reels = [];
  List<ContactRefModel> _contacts = [];
  Directory? _dataDir;
  bool _loading = true;
  bool _showSearchBar = false;
  int _currentPage = 0;
  int? _filterContactId;
  String _filterQuery = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ReelsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _load(keepPage: true);
    }
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool keepPage = false}) async {
    if (!keepPage) setState(() => _loading = true);
    final dir = await DatabaseHelper.instance.dataDir;
    final reels = await _repo.listReels(
      query: _filterQuery,
      contactNoteId: _filterContactId,
    );
    final contacts = await _repo.listContactsForLinking();
    if (!mounted) return;
    setState(() {
      _dataDir = dir;
      _reels = reels;
      _contacts = contacts;
      if (_currentPage >= reels.length) {
        _currentPage = reels.isEmpty ? 0 : reels.length - 1;
      }
      _loading = false;
    });
  }

  Future<void> _captureOrPickReel(ImageSource source) async {
    final isAr = widget.i18n.isAr;
    try {
      final picked = await _picker.pickVideo(
        source: source,
        maxDuration: const Duration(seconds: ReelRules.maxReelDurationSeconds),
      );
      if (picked == null || !mounted) return;

      final meta = await showMediaMetadataSheet(
        context,
        i18n: widget.i18n,
        isVideo: true,
        initialCategory: isAr ? 'ذكريات' : 'Memories',
      );
      if (meta == null || !mounted) return;

      await _repo.createReel(
        sourceVideoFile: File(picked.path),
        caption: meta.caption,
        category: meta.category.isEmpty ? (isAr ? 'عام' : 'General') : meta.category,
        durationMs: ReelRules.maxReelDurationMs,
        properties: meta.properties,
        objects: meta.objects,
        actions: meta.actions,
        contactNoteIds: meta.contactNoteIds,
        extraPeople: meta.extraPeople,
      );
      widget.onDataChanged?.call();
      await _load();
      if (_pageCtrl.hasClients && _reels.isNotEmpty) {
        _pageCtrl.jumpToPage(0);
        setState(() => _currentPage = 0);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isAr ? 'تم حفظ مقطع الريلز (8 ثوانٍ) كملاحظة فيديو 🎬' : 'Saved 8-second Video Note Reel 🎬',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAr ? 'تعذر التقاط الفيديو: $e' : 'Could not capture video: $e',
          ),
        ),
      );
    }
  }

  Future<void> _showCaptureChooser() async {
    final isAr = widget.i18n.isAr;
    final choice = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.videocam)),
              title: Text(
                isAr ? 'تصوير ريلز جديد (8 ثوانٍ بالكاميرا)' : 'Record New 8s Reel (Camera)',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                isAr ? 'يتوقف التصوير تلقائياً عند 8 ثوانٍ كملاحظة فيديو سريعة' : 'Auto-capped at 8 seconds as a fast video note',
              ),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.video_library_outlined)),
              title: Text(
                isAr ? 'استيراد فيديو من المعرض (يُعرض كـ 8 ثوانٍ)' : 'Import Video from Gallery (8s Reel loop)',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
    if (choice != null && mounted) {
      await _captureOrPickReel(choice);
    }
  }

  Future<void> _handleLike(int index) async {
    if (index < 0 || index >= _reels.length) return;
    final reel = _reels[index];
    final res = await _repo.recordReelLike(reel.id);
    if (!mounted) return;
    final isAr = widget.i18n.isAr;
    setState(() {
      _reels[index] = VideoReelModel(
        id: reel.id,
        syncUuid: reel.syncUuid,
        noteId: reel.noteId,
        filename: reel.filename,
        caption: reel.caption,
        category: reel.category,
        durationMs: reel.durationMs,
        people: reel.people,
        objects: reel.objects,
        actions: reel.actions,
        objectProperties: reel.objectProperties,
        properties: reel.properties,
        contactIds: reel.contactIds,
        totalLikes: res.totalLikes,
        totalViews: reel.totalViews,
        likedToday: res.likedToday,
        viewsToday: reel.viewsToday,
        createdAt: reel.createdAt,
        updatedAt: reel.updatedAt,
      );
    });
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(
          res.added
              ? (isAr
                  ? '❤️ تم تسجيل إعجاب اليوم! الإجمالي: ${res.totalLikes}'
                  : '❤️ Today\'s like recorded! Total: ${res.totalLikes}')
              : (isAr
                  ? '❤️ لقد سجلت إعجاباً لهذا المقطع اليوم بالفعل — يمكنك الإعجاب مجدداً غداً'
                  : '❤️ Already liked today — you can like again tomorrow (max 1/day)'),
        ),
      ),
    );
  }

  Future<void> _handleViewCounted(int reelId) async {
    final res = await _repo.recordReelView(reelId);
    if (!mounted) return;
    final idx = _reels.indexWhere((r) => r.id == reelId);
    if (idx < 0) return;
    final reel = _reels[idx];
    if (reel.totalViews == res.totalViews && reel.viewsToday == res.viewsToday) return;
    setState(() {
      _reels[idx] = VideoReelModel(
        id: reel.id,
        syncUuid: reel.syncUuid,
        noteId: reel.noteId,
        filename: reel.filename,
        caption: reel.caption,
        category: reel.category,
        durationMs: reel.durationMs,
        people: reel.people,
        objects: reel.objects,
        actions: reel.actions,
        objectProperties: reel.objectProperties,
        properties: reel.properties,
        contactIds: reel.contactIds,
        totalLikes: reel.totalLikes,
        totalViews: res.totalViews,
        likedToday: reel.likedToday,
        viewsToday: res.viewsToday,
        createdAt: reel.createdAt,
        updatedAt: reel.updatedAt,
      );
    });
  }

  Future<void> _editReel(VideoReelModel reel) async {
    final meta = await showMediaMetadataSheet(
      context,
      i18n: widget.i18n,
      isVideo: true,
      initialCaption: reel.caption,
      initialCategory: reel.category,
      initialProperties: reel.properties,
      initialObjects: reel.objects,
      initialActions: reel.actions,
      initialContactIds: reel.contactIds,
    );
    if (meta == null || !mounted) return;
    await _repo.updateReelMetadata(
      reelId: reel.id,
      caption: meta.caption,
      category: meta.category,
      properties: meta.properties,
      objects: meta.objects,
      actions: meta.actions,
      contactNoteIds: meta.contactNoteIds,
      extraPeople: meta.extraPeople,
    );
    widget.onDataChanged?.call();
    await _load(keepPage: true);
  }

  Future<void> _deleteReel(VideoReelModel reel) async {
    final isAr = widget.i18n.isAr;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(widget.i18n.t('confirm_delete')),
        content: Text(isAr ? 'هل تريد حذف مقطع الريلز هذا نهائياً؟' : 'Delete this video reel permanently?'),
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
      await _repo.deleteReel(reel.id);
      widget.onDataChanged?.call();
      await _load();
    }
  }

  Future<void> _showStatsSheet(VideoReelModel reel) async {
    final isAr = widget.i18n.isAr;
    final hist = await _repo.getReelEngagementHistory(reel.id);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isAr ? 'إحصائيات الإعجاب والمشاهدة اليومية' : 'Daily Likes & Views Analytics',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Chip(
                    avatar: const Icon(Icons.favorite, color: Colors.red, size: 18),
                    label: Text(
                      isAr
                          ? 'الإعجابات: ${reel.totalLikes} (${reel.likedToday ? "تم اليوم ✓" : "متاح اليوم"})'
                          : 'Likes: ${reel.totalLikes} (${reel.likedToday ? "Liked today ✓" : "Available today"})',
                    ),
                  ),
                  Chip(
                    avatar: const Icon(Icons.visibility, size: 18),
                    label: Text(
                      isAr
                          ? 'المشاهدات: ${reel.totalViews} (اليوم ${reel.viewsToday}/${ReelRules.maxDailyCountedViewsPerReel})'
                          : 'Views: ${reel.totalViews} (Today ${reel.viewsToday}/${ReelRules.maxDailyCountedViewsPerReel})',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                isAr
                    ? '• يمكنك تسجيل إعجاب جديد كل يوم (إعجاب واحد كحد أقصى في اليوم الواحد).\n• يمكنك مشاهدة المقطع بأي عدد من المرات، ويُحتسب حد أقصى 5 مشاهدات في اليوم الواحد.'
                    : '• You may like a reel again on future days (max 1 like per day).\n• You can replay unlimited times; up to 5 views are counted per day.',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              if (hist.dailyViews.isNotEmpty) ...[
                const Divider(height: 20),
                Text(
                  isAr ? 'سجل المشاهدات اليومي:' : 'Daily view history:',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                for (final row in hist.dailyViews.take(7))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Text('${row['view_date']}'),
                        const Spacer(),
                        Text(
                          '${row['view_count']} / ${ReelRules.maxDailyCountedViewsPerReel}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openNote(int noteId) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => NoteDetailScreen(i18n: widget.i18n, noteId: noteId),
      ),
    );
    await _load(keepPage: true);
  }

  @override
  Widget build(BuildContext context) {
    final isAr = widget.i18n.isAr;
    final cs = Theme.of(context).colorScheme;

    return Container(
      color: Colors.black,
      child: Stack(
        children: [
          // Main TikTok-style Vertical Reel Pager
          if (_loading)
            const Center(child: CircularProgressIndicator(color: Colors.white))
          else if (_reels.isEmpty)
            _buildEmptyState(context, isAr, cs)
          else
            PageView.builder(
              controller: _pageCtrl,
              scrollDirection: Axis.vertical,
              itemCount: _reels.length,
              onPageChanged: (idx) => setState(() => _currentPage = idx),
              itemBuilder: (ctx, idx) {
                final reel = _reels[idx];
                final videoFile = _dataDir != null
                    ? File(p.join(_dataDir!.path, 'videos', reel.filename))
                    : null;
                return _ReelPlayerCard(
                  key: ValueKey('reel_${reel.id}_${reel.filename}'),
                  i18n: widget.i18n,
                  reel: reel,
                  videoFile: videoFile,
                  contacts: _contacts,
                  isActive: widget.isActiveTab && idx == _currentPage,
                  onLike: () => _handleLike(idx),
                  onViewCycle: () => _handleViewCounted(reel.id),
                  onEditProperties: () => _editReel(reel),
                  onOpenStats: () => _showStatsSheet(reel),
                  onOpenNote: reel.noteId != null ? () => _openNote(reel.noteId!) : null,
                  onOpenContact: (cid) => _openNote(cid),
                  onDelete: () => _deleteReel(reel),
                );
              },
            ),

          // Top Floating Overlay Bar (Reels Title, Search/Filter by property/contact, +Record 8s)
          Positioned(
            top: 8,
            left: 12,
            right: 12,
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.play_circle_fill, color: Colors.white, size: 18),
                            const SizedBox(width: 6),
                            Text(
                              isAr ? 'ريلز 8 ثوانٍ' : '8s Video Reels',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                            if (_reels.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Text(
                                '${_currentPage + 1}/${_reels.length}',
                                style: const TextStyle(color: Colors.white70, fontSize: 12),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const Spacer(),
                      // Search by visual properties (carpet color, wall color, contact)
                      IconButton.filledTonal(
                        style: IconButton.styleFrom(
                          backgroundColor: (_showSearchBar || _filterQuery.isNotEmpty || _filterContactId != null)
                              ? cs.primary
                              : Colors.black.withValues(alpha: 0.55),
                          foregroundColor: Colors.white,
                        ),
                        tooltip: isAr ? 'بحث بالخصائص أو الأشخاص' : 'Search by properties or people',
                        onPressed: () => setState(() => _showSearchBar = !_showSearchBar),
                        icon: const Icon(Icons.search),
                      ),
                      const SizedBox(width: 8),
                      // Record 8s Reel CTA
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        ),
                        onPressed: _showCaptureChooser,
                        icon: const Icon(Icons.videocam, size: 20),
                        label: Text(
                          isAr ? 'تصوير 8ث' : 'Record 8s',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  if (_showSearchBar) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.82),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: _searchCtrl,
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: isAr
                                  ? 'ابحث بلون السجادة، الحائط، الزهرة، الوصف...'
                                  : 'Search carpet color, wall color, caption...',
                              hintStyle: const TextStyle(color: Colors.white60),
                              prefixIcon: const Icon(Icons.search, color: Colors.white70),
                              suffixIcon: _filterQuery.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear, color: Colors.white70),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        _filterQuery = '';
                                        _load();
                                      },
                                    )
                                  : null,
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Colors.white30),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: cs.primary),
                              ),
                            ),
                            onChanged: (v) {
                              _filterQuery = v;
                              _load();
                            },
                          ),
                          if (_contacts.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 34,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                children: [
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(end: 6),
                                    child: ChoiceChip(
                                      label: Text(isAr ? 'كل الأشخاص' : 'All People'),
                                      selected: _filterContactId == null,
                                      onSelected: (_) {
                                        _filterContactId = null;
                                        _load();
                                      },
                                    ),
                                  ),
                                  for (final c in _contacts)
                                    Padding(
                                      padding: const EdgeInsetsDirectional.only(end: 6),
                                      child: ChoiceChip(
                                        label: Text('👤 ${c.fullName}'),
                                        selected: _filterContactId == c.noteId,
                                        onSelected: (_) {
                                          _filterContactId =
                                              _filterContactId == c.noteId ? null : c.noteId;
                                          _load();
                                        },
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, bool isAr, ColorScheme cs) {
    final hasFilter = _filterQuery.isNotEmpty || _filterContactId != null;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [cs.primary, Colors.redAccent],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(28),
              ),
              child: const Icon(Icons.video_camera_back_rounded, size: 52, color: Colors.white),
            ),
            const SizedBox(height: 20),
            Text(
              hasFilter
                  ? (isAr ? 'لا توجد مقاطع ريلز مطابقة للبحث' : 'No matching reels found')
                  : (isAr ? 'ملاحظاتك المرئية في 8 ثوانٍ 🎬' : 'Your 8-Second Video Note Reels 🎬'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              hasFilter
                  ? (isAr ? 'جرّب مسح الفلتر أو البحث بخاصية أخرى' : 'Try clearing the filter or searching another property')
                  : (isAr
                      ? 'صوّر لحظاتك وملاحظاتك السريعة في 8 ثوانٍ، تصفّحها بأسلوب الريلز، أضف خصائص مثل لون السجادة أو الحائط واربط جهات الاتصال كذكريات.'
                      : 'Record quick 8-second video notes, swipe vertically like TikTok, tag visual properties like carpet/wall colors, and link contacts as memories.'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, height: 1.5),
            ),
            const SizedBox(height: 24),
            if (hasFilter)
              FilledButton.icon(
                onPressed: () {
                  _searchCtrl.clear();
                  _filterQuery = '';
                  _filterContactId = null;
                  _load();
                },
                icon: const Icon(Icons.refresh),
                label: Text(isAr ? 'عرض جميع الريلز' : 'Show All Reels'),
              )
            else
              Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.redAccent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    ),
                    onPressed: () => _captureOrPickReel(ImageSource.camera),
                    icon: const Icon(Icons.videocam),
                    label: Text(
                      isAr ? 'صوّر ريلز (8 ثوانٍ)' : 'Record 8s Reel',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white54),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    ),
                    onPressed: () => _captureOrPickReel(ImageSource.gallery),
                    icon: const Icon(Icons.video_library_outlined),
                    label: Text(isAr ? 'استيراد من المعرض' : 'Import Video'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _ReelPlayerCard extends StatefulWidget {
  final AppI18n i18n;
  final VideoReelModel reel;
  final File? videoFile;
  final List<ContactRefModel> contacts;
  final bool isActive;
  final VoidCallback onLike;
  final VoidCallback onViewCycle;
  final VoidCallback onEditProperties;
  final VoidCallback onOpenStats;
  final VoidCallback? onOpenNote;
  final ValueChanged<int> onOpenContact;
  final VoidCallback onDelete;

  const _ReelPlayerCard({
    super.key,
    required this.i18n,
    required this.reel,
    required this.videoFile,
    required this.contacts,
    required this.isActive,
    required this.onLike,
    required this.onViewCycle,
    required this.onEditProperties,
    required this.onOpenStats,
    this.onOpenNote,
    required this.onOpenContact,
    required this.onDelete,
  });

  @override
  State<_ReelPlayerCard> createState() => _ReelPlayerCardState();
}

class _ReelPlayerCardState extends State<_ReelPlayerCard> {
  VideoPlayerController? _controller;
  bool _initialized = false;
  bool _missingFile = false;
  bool _pausedByUser = false;
  bool _showHeartBurst = false;
  double _progress = 0.0;
  bool _countedInitialViewForActivation = false;
  bool _loopHandling = false;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  @override
  void didUpdateWidget(covariant _ReelPlayerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) {
      if (widget.isActive) {
        _pausedByUser = false;
        _countedInitialViewForActivation = false;
        _playAndCountInitial();
      } else {
        _controller?.pause();
      }
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_onVideoTick);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _initController() async {
    final file = widget.videoFile;
    if (file == null || !await file.exists()) {
      if (mounted) setState(() => _missingFile = true);
      return;
    }
    final ctrl = VideoPlayerController.file(file);
    _controller = ctrl;
    try {
      await ctrl.initialize();
      await ctrl.setLooping(false); // Manual 8-second loop so we count each loop cleanly
      ctrl.addListener(_onVideoTick);
      if (!mounted) return;
      setState(() => _initialized = true);
      if (widget.isActive) {
        _playAndCountInitial();
      }
    } catch (_) {
      if (mounted) setState(() => _missingFile = true);
    }
  }

  void _playAndCountInitial() {
    final ctrl = _controller;
    if (ctrl == null || !_initialized) return;
    ctrl.play();
    if (!_countedInitialViewForActivation) {
      _countedInitialViewForActivation = true;
      widget.onViewCycle();
    }
  }

  void _onVideoTick() {
    final ctrl = _controller;
    if (ctrl == null || !mounted || !_initialized) return;
    final val = ctrl.value;
    final naturalMs = val.duration.inMilliseconds;
    final capMs = naturalMs > 0 && naturalMs < ReelRules.maxReelDurationMs
        ? naturalMs
        : ReelRules.maxReelDurationMs;
    final posMs = val.position.inMilliseconds;
    final nextProg = (posMs / capMs).clamp(0.0, 1.0);
    if ((nextProg - _progress).abs() >= 0.015) {
      setState(() => _progress = nextProg);
    }

    // Strict 8-second reel loop: restart at 8s (or natural end) and trigger view check (capped at 5/day)
    if (widget.isActive && !_pausedByUser && !_loopHandling && posMs >= capMs - 80) {
      _loopHandling = true;
      ctrl.seekTo(Duration.zero).then((_) {
        if (!mounted) return;
        if (widget.isActive && !_pausedByUser) {
          ctrl.play();
          widget.onViewCycle();
        }
        Future.delayed(const Duration(milliseconds: 250), () {
          _loopHandling = false;
        });
      });
    }
  }

  void _togglePlayPause() {
    final ctrl = _controller;
    if (ctrl == null || !_initialized) return;
    if (ctrl.value.isPlaying) {
      ctrl.pause();
      setState(() => _pausedByUser = true);
    } else {
      ctrl.play();
      setState(() => _pausedByUser = false);
    }
  }

  void _triggerDoubleTapLike() {
    widget.onLike();
    setState(() => _showHeartBurst = true);
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _showHeartBurst = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isAr = widget.i18n.isAr;
    final reel = widget.reel;
    final linkedContacts = widget.contacts
        .where((c) => reel.contactIds.contains(c.noteId))
        .toList();

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _togglePlayPause,
      onDoubleTap: _triggerDoubleTapLike,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Full-bleed Video Surface
          if (_missingFile)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.videocam_off_outlined, color: Colors.white54, size: 64),
                  const SizedBox(height: 12),
                  Text(
                    isAr ? 'ملف الفيديو غير موجود محلياً' : 'Video file not found locally',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            )
          else if (!_initialized)
            const Center(child: CircularProgressIndicator(color: Colors.white))
          else
            FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: _controller!.value.size.width > 0 ? _controller!.value.size.width : 720,
                height: _controller!.value.size.height > 0 ? _controller!.value.size.height : 1280,
                child: VideoPlayer(_controller!),
              ),
            ),

          // Subtle top & bottom gradient scrims for crisp legibility
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.45),
                      Colors.transparent,
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.78),
                    ],
                    stops: const [0.0, 0.22, 0.58, 1.0],
                  ),
                ),
              ),
            ),
          ),

          // Pause indicator
          if (_pausedByUser && _initialized)
            const Center(
              child: CircleAvatar(
                radius: 34,
                backgroundColor: Colors.black54,
                child: Icon(Icons.play_arrow_rounded, size: 46, color: Colors.white),
              ),
            ),

          // Double-tap Heart Burst Animation
          if (_showHeartBurst)
            const Center(
              child: Icon(
                Icons.favorite,
                size: 110,
                color: Colors.redAccent,
              ),
            ),

          // TikTok-style Right/End Vertical Action Column
          PositionedDirectional(
            end: 12,
            bottom: 34,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Daily Like Button (max 1 like/day, cumulative across days)
                _ReelSideAction(
                  icon: reel.likedToday ? Icons.favorite : Icons.favorite_border,
                  iconColor: reel.likedToday ? Colors.redAccent : Colors.white,
                  label: '${reel.totalLikes}',
                  subLabel: reel.likedToday
                      ? (isAr ? 'اليوم ✓' : 'Today ✓')
                      : (isAr ? '+1 يومي' : '+1 daily'),
                  onTap: widget.onLike,
                ),
                const SizedBox(height: 16),

                // Daily Views Counter (max 5 counted/day)
                _ReelSideAction(
                  icon: Icons.visibility_rounded,
                  iconColor: Colors.white,
                  label: '${reel.totalViews}',
                  subLabel: '${reel.viewsToday}/${ReelRules.maxDailyCountedViewsPerReel}',
                  onTap: widget.onOpenStats,
                ),
                const SizedBox(height: 16),

                // Visual Properties & Contact Memories Editor
                _ReelSideAction(
                  icon: Icons.palette_outlined,
                  iconColor: Colors.amberAccent,
                  label: isAr ? 'الخصائص' : 'Props',
                  subLabel: reel.properties.isNotEmpty ? '${reel.properties.length}' : null,
                  onTap: widget.onEditProperties,
                ),
                const SizedBox(height: 16),

                // Open Linked Written Note
                if (widget.onOpenNote != null) ...[
                  _ReelSideAction(
                    icon: Icons.description_outlined,
                    iconColor: Colors.white,
                    label: isAr ? 'الملاحظة' : 'Note',
                    onTap: widget.onOpenNote!,
                  ),
                  const SizedBox(height: 16),
                ],

                // Delete Reel
                _ReelSideAction(
                  icon: Icons.delete_outline,
                  iconColor: Colors.white70,
                  label: isAr ? 'حذف' : 'Delete',
                  onTap: widget.onDelete,
                ),
              ],
            ),
          ),

          // Bottom-Start Caption, Properties & Contact Memory Chips
          PositionedDirectional(
            start: 14,
            end: 82,
            bottom: 24,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Category + 8s duration badge
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _OverlayTag(
                      icon: Icons.timer_outlined,
                      text: '8s',
                      bgColor: Colors.redAccent.withValues(alpha: 0.85),
                    ),
                    if (reel.category.isNotEmpty)
                      _OverlayTag(
                        icon: Icons.folder_outlined,
                        text: reel.category,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  reel.caption.isEmpty
                      ? (isAr ? 'ملاحظة فيديو (8 ثوانٍ)' : '8-Second Video Note')
                      : reel.caption,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    shadows: [Shadow(color: Colors.black87, blurRadius: 6)],
                  ),
                ),
                // Visual Properties Pills (carpet color, wall color, flower color...)
                if (reel.properties.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final prop in reel.properties.take(5))
                        _OverlayTag(
                          icon: Icons.palette_outlined,
                          text: prop.key.isEmpty ? prop.value : '${prop.key}: ${prop.value}',
                          bgColor: Colors.amber.withValues(alpha: 0.28),
                        ),
                    ],
                  ),
                ],
                // Linked Contacts (People in this video as memories)
                if (linkedContacts.isNotEmpty || reel.people.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final c in linkedContacts)
                        InkWell(
                          onTap: () => widget.onOpenContact(c.noteId),
                          borderRadius: BorderRadius.circular(14),
                          child: _OverlayTag(
                            icon: Icons.person,
                            text: c.fullName,
                            bgColor: Colors.teal.withValues(alpha: 0.55),
                          ),
                        ),
                      if (linkedContacts.isEmpty && reel.people.isNotEmpty)
                        _OverlayTag(
                          icon: Icons.group_outlined,
                          text: reel.people,
                          bgColor: Colors.teal.withValues(alpha: 0.45),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          // Crisp 8-second playback progress indicator along very bottom edge
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: LinearProgressIndicator(
              value: _progress,
              minHeight: 3.5,
              backgroundColor: Colors.white24,
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.redAccent),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReelSideAction extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String? subLabel;
  final VoidCallback onTap;

  const _ReelSideAction({
    required this.icon,
    required this.iconColor,
    required this.label,
    this.subLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.45),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white24),
            ),
            child: Icon(icon, color: iconColor, size: 26),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              shadows: [Shadow(color: Colors.black, blurRadius: 4)],
            ),
          ),
          if (subLabel != null)
            Text(
              subLabel!,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }
}

class _OverlayTag extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? bgColor;

  const _OverlayTag({
    required this.icon,
    required this.text,
    this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor ?? Colors.black.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 13),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
