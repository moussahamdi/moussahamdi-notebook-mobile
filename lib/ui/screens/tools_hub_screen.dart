import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/database_helper.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/voice_icons.dart';
import '../../models/notebook_models.dart';
import '../../services/domain_services.dart';
import '../../services/notebook_repository.dart';
import 'about_guide_screen.dart';
import 'note_detail_screen.dart';
import 'usb_sync_screen.dart';

/// Complete Desktop Tools Hub: Audio Radio Player, Currency Engine, Universal Unit Converter,
/// Statistics Dashboard, Image Visual Search, JSON/CSV Export, 12 Themes & 6 Languages.
class ToolsHubScreen extends StatefulWidget {
  final AppI18n i18n;
  final String currentScheme;
  final bool isDark;
  final ValueChanged<String> onSelectScheme;
  final VoidCallback onToggleDark;
  final ValueChanged<String> onSelectLanguage;
  final VoidCallback? onDataChanged;

  const ToolsHubScreen({
    super.key,
    required this.i18n,
    required this.currentScheme,
    required this.isDark,
    required this.onSelectScheme,
    required this.onToggleDark,
    required this.onSelectLanguage,
    this.onDataChanged,
  });

  @override
  State<ToolsHubScreen> createState() => _ToolsHubScreenState();
}

class _ToolsHubScreenState extends State<ToolsHubScreen> {
  final _repo = NotebookRepository();

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final cs = Theme.of(context).colorScheme;

    final tools = <(IconData, String, String, VoidCallback)>[
      (
        Icons.usb_rounded,
        i18n.t('usb_sync'),
        i18n.isAr
            ? 'مزامنة USB المباشرة والتبادل اللاسلكي عبر Wi-Fi بين الجوالات والكمبيوتر'
            : 'Bidirectional USB Sync & Wireless Wi-Fi note exchange',
        () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: Text('📡 ${i18n.t('usb_sync')}')),
                  body: UsbSyncScreen(
                    i18n: i18n,
                    onDataChanged: widget.onDataChanged ?? () {},
                  ),
                ),
              ),
            ),
      ),
      (
        Icons.image_search,
        i18n.isAr ? 'البحث بالخصائص البصرية (صور وفيديو)' : 'Visual Property Search (Photos & Reels)',
        i18n.isAr
            ? 'ابحث بلون الزهرة أو السجادة أو الحائط أو الأشخاص في الصور والريلز معاً'
            : 'Search flower/carpet/wall colors & linked contacts across Photos & Reels',
        () => Navigator.push(context, MaterialPageRoute(builder: (_) => _ImageSearchScreen(i18n: i18n))),
      ),
      (
        Icons.radio,
        i18n.t('radio_player'),
        i18n.isAr ? 'تشغيل متسلسل لجميع الملاحظات الصوتية' : 'Play all voice notes sequentially',
        () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AudioRadioScreen(i18n: i18n))),
      ),
      (
        Icons.currency_exchange,
        i18n.t('currency_engine'),
        i18n.isAr ? 'تحويل العملات (المرجع USD) وتحديث الأسعار' : 'Exchange rates & USD reference converter',
        () => Navigator.push(context, MaterialPageRoute(builder: (_) => _CurrencyScreen(i18n: i18n))),
      ),
      (
        Icons.straighten,
        i18n.t('unit_converter'),
        i18n.isAr ? '7 فئات: الطول، المساحة (فدان/دونم)، الحجم، الكتلة، الزمن، الحرارة، التركيز' : '7 physical categories offline',
        () => Navigator.push(context, MaterialPageRoute(builder: (_) => _UnitConverterScreen(i18n: i18n))),
      ),
      (
        Icons.bar_chart,
        i18n.t('statistics'),
        i18n.isAr
            ? 'إحصائيات الريلز والمستندات والملاحظات الصوتية والأنواع الـ 13'
            : 'Breakdown across Reels, Documents, Markers & 13 note types',
        () => Navigator.push(context, MaterialPageRoute(builder: (_) => _StatisticsScreen(i18n: i18n))),
      ),
      (
        Icons.file_download_outlined,
        i18n.t('export_data'),
        i18n.isAr ? 'تصدير متدفق سريع إلى ملف JSON أو CSV' : 'Streaming export to JSON or CSV',
        () => _showExportSheet(context),
      ),
      (
        Icons.info_outline,
        i18n.t('about_and_guide'),
        i18n.isAr ? 'معلومات البرنامج، دليل الاستخدام، والموقع الرسمي www.moussahamdi.com' : 'Program info, user guide & www.moussahamdi.com',
        () => Navigator.push(context, MaterialPageRoute(builder: (_) => AboutGuideScreen(i18n: i18n))),
      ),
    ];

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // 4 Themes selector card (White | Warm Red | Antique Paper Brown | Black)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.palette_outlined, color: cs.primary),
                    const SizedBox(width: 8),
                    Text(
                      i18n.isAr ? 'التنسيقات الأربعة' : '4 Themes',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final s in AppThemePalette.supportedSchemes)
                      ChoiceChip(
                        avatar: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: AppThemePalette.swatchColor(s),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.grey),
                          ),
                        ),
                        label: Text(AppThemePalette.labelFor(s, i18n.lang)),
                        selected: widget.currentScheme == s,
                        onSelected: (_) => widget.onSelectScheme(s),
                      ),
                  ],
                ),
                const Divider(height: 22),
                Row(
                  children: [
                    Icon(Icons.translate, color: cs.primary),
                    const SizedBox(width: 8),
                    Text(i18n.t('lang_toggle'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final l in AppI18n.supportedLanguages)
                      ChoiceChip(
                        label: Text(AppI18n.languageLabels[l] ?? l),
                        selected: i18n.lang == l,
                        onSelected: (_) => widget.onSelectLanguage(l),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Built-in Tools Grid/List
        for (final item in tools)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: cs.primaryContainer,
                child: Icon(item.$1, color: cs.onPrimaryContainer),
              ),
              title: Text(item.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(item.$3),
              trailing: const Icon(Icons.navigate_next),
              onTap: item.$4,
            ),
          ),
      ],
    );
  }

  Future<void> _showExportSheet(BuildContext context) async {
    final i18n = widget.i18n;
    final fmt = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(i18n.t('export_data')),
        children: [
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'json'), child: const Text('📄 JSON')),
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'csv'), child: const Text('📊 CSV (Excel)')),
        ],
      ),
    );
    if (fmt == null || !context.mounted) return;
    // ignore: deprecated_member_use
    final chosenDir = await FilePicker.getDirectoryPath() ?? (await DatabaseHelper.instance.dataDir).path;
    final file = await _repo.exportToFile(format: fmt, outputDir: chosenDir);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${i18n.isAr ? 'تم التصدير إلى:' : 'Exported to:'} ${file.path}')),
    );
  }
}

// ---------------- 1. Sequential Audio Radio Screen ----------------

class _AudioRadioScreen extends StatefulWidget {
  final AppI18n i18n;
  const _AudioRadioScreen({required this.i18n});

  @override
  State<_AudioRadioScreen> createState() => _AudioRadioScreenState();
}

class _AudioRadioScreenState extends State<_AudioRadioScreen> {
  final _repo = NotebookRepository();
  final _player = AudioPlayer();
  List<Map<String, Object?>> _clips = [];
  Directory? _dataDir;
  int _index = -1;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _player.onPlayerComplete.listen((_) {
      if (_index + 1 < _clips.length) {
        _playAt(_index + 1);
      } else if (mounted) {
        setState(() => _playing = false);
      }
    });
    _load();
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final d = await DatabaseHelper.instance.dataDir;
    final c = await _repo.listAllRadioClips();
    if (!mounted) return;
    setState(() {
      _dataDir = d;
      _clips = c;
    });
  }

  Future<void> _playAt(int idx) async {
    if (idx < 0 || idx >= _clips.length || _dataDir == null) return;
    final fn = (_clips[idx]['filename'] ?? '').toString();
    final file = File(p.join(_dataDir!.path, 'audio', fn));
    if (!await file.exists()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Missing audio file: $fn')));
      }
      return;
    }
    await _player.stop();
    await _player.play(DeviceFileSource(file.path));
    if (mounted) {
      setState(() {
        _index = idx;
        _playing = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('📻 ${widget.i18n.t('radio_player')}')),
      body: Column(
        children: [
          if (_clips.isNotEmpty)
            Card(
              margin: const EdgeInsets.all(12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.skip_previous, size: 32),
                      onPressed: _index > 0 ? () => _playAt(_index - 1) : null,
                    ),
                    IconButton(
                      icon: Icon(_playing ? Icons.pause_circle : Icons.play_circle_fill, size: 48),
                      onPressed: () async {
                        if (_playing) {
                          await _player.pause();
                          setState(() => _playing = false);
                        } else if (_index >= 0) {
                          await _player.resume();
                          setState(() => _playing = true);
                        } else {
                          await _playAt(0);
                        }
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.skip_next, size: 32),
                      onPressed: _index + 1 < _clips.length ? () => _playAt(_index + 1) : null,
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: _clips.isEmpty
                ? Center(child: Text(widget.i18n.isAr ? 'لا توجد تسجيلات صوتية بعد' : 'No voice clips yet'))
                : ListView.builder(
                    itemCount: _clips.length,
                    itemBuilder: (_, idx) {
                      final c = _clips[idx];
                      final active = idx == _index;
                      final rawIc = ((c['icon'] as String?) ?? '').trim();
                      final ic = rawIc.isNotEmpty ? rawIc : fallbackVoiceIcon(c['id']);
                      return ListTile(
                        selected: active,
                        leading: Text(ic, style: const TextStyle(fontSize: 28)),
                        title: Text('${c['title'] ?? c['filename']}'),
                        subtitle: Text('${c['note_body'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: Icon(active && _playing ? Icons.graphic_eq : Icons.play_arrow_rounded),
                        onTap: () => _playAt(idx),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// ---------------- 2. Currency Engine Screen ----------------

class _CurrencyScreen extends StatefulWidget {
  final AppI18n i18n;
  const _CurrencyScreen({required this.i18n});

  @override
  State<_CurrencyScreen> createState() => _CurrencyScreenState();
}

class _CurrencyScreenState extends State<_CurrencyScreen> {
  final _svc = CurrencyService();
  final _amtCtrl = TextEditingController(text: '100');
  Map<String, double> _rates = CurrencyService.defaultRates;
  String _from = 'USD';
  String _to = 'EGP';
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amtCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final r = await _svc.getRates();
    if (mounted) setState(() => _rates = r);
  }

  @override
  Widget build(BuildContext context) {
    final amt = double.tryParse(_amtCtrl.text.trim()) ?? 0.0;
    final res = _svc.convertWithRates(amt, _from, _to, _rates);
    final codes = _rates.keys.toList()..sort();

    return Scaffold(
      appBar: AppBar(
        title: Text('💱 ${widget.i18n.t('currency_engine')}'),
        actions: [
          IconButton(
            tooltip: 'Refresh Online',
            onPressed: _refreshing
                ? null
                : () async {
                    setState(() => _refreshing = true);
                    try {
                      final n = await _svc.refreshOnline();
                      await _load();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Updated $n currencies')));
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                      }
                    } finally {
                      if (mounted) setState(() => _refreshing = false);
                    }
                  },
            icon: const Icon(Icons.cloud_sync),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _amtCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: widget.i18n.isAr ? 'المبلغ' : 'Amount'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: codes.contains(_from) ? _from : 'USD',
                  items: [for (final c in codes) DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis))],
                  onChanged: (v) => setState(() => _from = v ?? 'USD'),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.swap_horiz),
                onPressed: () => setState(() {
                  final tmp = _from;
                  _from = _to;
                  _to = tmp;
                }),
              ),
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: codes.contains(_to) ? _to : 'EGP',
                  items: [for (final c in codes) DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis))],
                  onChanged: (v) => setState(() => _to = v ?? 'EGP'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Text(
                '$amt $_from  =  $res $_to',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 14),
          for (final c in codes.take(20))
            ListTile(
              dense: true,
              title: Text(c, style: const TextStyle(fontWeight: FontWeight.w700)),
              trailing: Text('1 USD = ${_rates[c]!.toStringAsFixed(4)} $c'),
            ),
        ],
      ),
    );
  }
}

// ---------------- 3. Universal Unit Converter Screen ----------------

class _UnitConverterScreen extends StatefulWidget {
  final AppI18n i18n;
  const _UnitConverterScreen({required this.i18n});

  @override
  State<_UnitConverterScreen> createState() => _UnitConverterScreenState();
}

class _UnitConverterScreenState extends State<_UnitConverterScreen> {
  final _valCtrl = TextEditingController(text: '1');
  String _cat = 'area';
  String _from = 'feddan';
  String _to = 'm2';

  @override
  void dispose() {
    _valCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final units = UnitService.listUnits(_cat);
    if (!units.contains(_from)) _from = units.first;
    if (!units.contains(_to)) _to = units.length > 1 ? units[1] : units.first;
    final val = double.tryParse(_valCtrl.text.trim()) ?? 0.0;
    final result = UnitService.convert(val, _from, _to, category: _cat);

    return Scaffold(
      appBar: AppBar(title: Text('📏 ${widget.i18n.t('unit_converter')}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _cat,
            items: [
              for (final c in UnitService.listCategories())
                DropdownMenuItem(value: c, child: Text(c.toUpperCase(), overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) {
              if (v == null) return;
              final u = UnitService.listUnits(v);
              setState(() {
                _cat = v;
                _from = u.first;
                _to = u.length > 1 ? u[1] : u.first;
              });
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _valCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
            decoration: InputDecoration(labelText: widget.i18n.isAr ? 'القيمة' : 'Value'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _from,
                  items: [for (final u in units) DropdownMenuItem(value: u, child: Text(u, overflow: TextOverflow.ellipsis))],
                  onChanged: (v) => setState(() => _from = v ?? _from),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.swap_horiz),
                onPressed: () => setState(() {
                  final tmp = _from;
                  _from = _to;
                  _to = tmp;
                }),
              ),
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _to,
                  items: [for (final u in units) DropdownMenuItem(value: u, child: Text(u, overflow: TextOverflow.ellipsis))],
                  onChanged: (v) => setState(() => _to = v ?? _to),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Text(
                '$val $_from  =  $result $_to',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final u in units)
            ListTile(
              dense: true,
              title: Text(u),
              trailing: Text('${UnitService.convert(val, _from, u, category: _cat)} $u'),
            ),
        ],
      ),
    );
  }
}

// ---------------- 4. Statistics Dashboard ----------------

class _StatisticsScreen extends StatefulWidget {
  final AppI18n i18n;
  const _StatisticsScreen({required this.i18n});

  @override
  State<_StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<_StatisticsScreen> {
  final _repo = NotebookRepository();
  Map<String, int> _stats = {};
  Map<String, int> _byType = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await _repo.getStats();
    final bt = await _repo.getNoteTypeCounts();
    if (mounted) {
      setState(() {
        _stats = s;
        _byType = bt;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalNotes = (_stats['notes'] ?? 0).clamp(1, 1 << 30);
    return Scaffold(
      appBar: AppBar(title: Text('📊 ${widget.i18n.t('statistics')}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              Chip(label: Text('🎬 ${widget.i18n.t('reels_tab')}: ${_stats['reels'] ?? 0}')),
              Chip(label: Text('❤️ ${widget.i18n.isAr ? 'إعجابات الريلز' : 'Reel Likes'}: ${_stats['reel_likes'] ?? 0}')),
              Chip(label: Text('👁️ ${widget.i18n.isAr ? 'مشاهدات الريلز' : 'Reel Views'}: ${_stats['reel_views'] ?? 0}')),
              Chip(label: Text('📄 ${widget.i18n.isAr ? 'مستندات' : 'Documents'}: ${_stats['documents'] ?? 0}')),
              Chip(label: Text('✍️ ${widget.i18n.isAr ? 'ملاحظات يدوية' : 'Handwritten'}: ${_stats['handwritten'] ?? 0}')),
              Chip(label: Text('📌 ${widget.i18n.isAr ? 'علامات الراديو' : 'Audio Markers'}: ${_stats['audio_markers'] ?? 0}')),
              Chip(label: Text('📝 ${widget.i18n.t('notes')}: ${_stats['notes'] ?? 0}')),
              Chip(label: Text('📁 ${widget.i18n.t('sections')}: ${_stats['sections'] ?? 0}')),
              Chip(label: Text('💬 ${widget.i18n.t('comments')}: ${_stats['comments'] ?? 0}')),
              Chip(label: Text('🖼️ ${widget.i18n.t('images')}: ${_stats['images'] ?? 0}')),
              Chip(label: Text('🎙️ ${widget.i18n.t('voice_notes')}: ${_stats['audio'] ?? 0}')),
              Chip(label: Text('⭐ ${widget.i18n.t('favorites')}: ${_stats['favorites'] ?? 0}')),
            ],
          ),
          const Divider(height: 26),
          for (final t in AppI18n.noteTypes) ...[
            Builder(builder: (_) {
              final c = _byType[t] ?? 0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('${AppI18n.noteTypeIcons[t]} ${widget.i18n.noteTypeLabel(t)}'),
                        const Spacer(),
                        Text('$c', style: const TextStyle(fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(value: c / totalNotes),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}

// ---------------- 5. Image Visual Search Screen ----------------

class _ImageSearchScreen extends StatefulWidget {
  final AppI18n i18n;
  const _ImageSearchScreen({required this.i18n});

  @override
  State<_ImageSearchScreen> createState() => _ImageSearchScreenState();
}

class _ImageSearchScreenState extends State<_ImageSearchScreen> {
  final _repo = NotebookRepository();
  final _ctrl = TextEditingController();
  List<NoteImageModel> _images = [];
  List<VideoReelModel> _reels = [];
  Directory? _dataDir;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final d = await DatabaseHelper.instance.dataDir;
    final imgs = await _repo.listAlbumImages(query: _ctrl.text, limit: 100);
    final reels = await _repo.listReels(query: _ctrl.text, limit: 100);
    if (mounted) {
      setState(() {
        _dataDir = d;
        _images = imgs;
        _reels = reels;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAr = widget.i18n.isAr;
    return Scaffold(
      appBar: AppBar(
        title: Text(isAr ? '🎨 البحث بالخصائص (صور وفيديو)' : '🎨 Visual Search (Photos & Reels)'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _ctrl,
              onChanged: (_) => _search(),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: isAr
                    ? 'مثال: لون الزهرة، لون السجادة، لون الحائط، اسم شخص...'
                    : 'e.g. flower color, carpet color, wall color, person...',
              ),
            ),
          ),
          Expanded(
            child: (_images.isEmpty && _reels.isEmpty)
                ? Center(child: Text(isAr ? 'لا توجد صور أو فيديوهات مطابقة' : 'No matching photos or reels'))
                : ListView(
                    children: [
                      if (_reels.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                          child: Text(
                            isAr ? '🎬 مقاطع الريلز (${_reels.length})' : '🎬 Video Reels (${_reels.length})',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        for (final r in _reels)
                          ListTile(
                            leading: const CircleAvatar(child: Icon(Icons.videocam)),
                            title: Text(r.caption.isEmpty ? r.filename : r.caption),
                            subtitle: Text(
                              [
                                if (r.objectProperties.isNotEmpty) '🎨 ${r.objectProperties}',
                                if (r.people.isNotEmpty) '👤 ${r.people}',
                              ].join(' • '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: r.noteId == null
                                ? null
                                : () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => NoteDetailScreen(
                                          i18n: widget.i18n,
                                          noteId: r.noteId!,
                                        ),
                                      ),
                                    ),
                          ),
                      ],
                      if (_images.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                          child: Text(
                            isAr ? '🖼️ الصور والمستندات (${_images.length})' : '🖼️ Photos & Documents (${_images.length})',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        for (final img in _images)
                          Builder(builder: (_) {
                            final file = _dataDir != null
                                ? File(p.join(_dataDir!.path, 'images', img.filename))
                                : null;
                            return ListTile(
                              leading: file != null && file.existsSync()
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.file(file, width: 52, height: 52, fit: BoxFit.cover),
                                    )
                                  : const Icon(Icons.image_outlined, size: 42),
                              title: Text(img.caption.isEmpty ? img.filename : img.caption),
                              subtitle: Text(
                                [
                                  if (img.category.isNotEmpty) '📂 ${img.category}',
                                  if (img.objectProperties.isNotEmpty) '🎨 ${img.objectProperties}',
                                  if (img.people.isNotEmpty) '👤 ${img.people}',
                                ].join(' • '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => NoteDetailScreen(
                                    i18n: widget.i18n,
                                    noteId: img.noteId,
                                  ),
                                ),
                              ),
                            );
                          }),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
