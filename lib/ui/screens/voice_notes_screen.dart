import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/database_helper.dart';
import '../../core/i18n.dart';
import '../../core/voice_icons.dart';
import '../../models/notebook_models.dart';
import '../../services/audio_recorder_service.dart';
import '../../services/notebook_repository.dart';
import '../widgets/wireless_send_sheet.dart';
import 'note_detail_screen.dart';

/// Pillar 4: Radio & Voice Notes with Second-by-Second Timestamp Markers & Comments.
/// - One-tap recording with bold random picture icon (accessible for all users)
/// - Live marker drop during recording OR while listening on the interactive Radio Deck
/// - Visual marker pins on the audio timeline + tap any marker to jump directly to that second
/// - Sequential Radio mode (auto-plays next clip) + Grid/Playlist view toggle + marker search
class VoiceNotesScreen extends StatefulWidget {
  final AppI18n i18n;
  final int refreshToken;
  final VoidCallback? onDataChanged;

  const VoiceNotesScreen({
    super.key,
    required this.i18n,
    this.refreshToken = 0,
    this.onDataChanged,
  });

  @override
  State<VoiceNotesScreen> createState() => _VoiceNotesScreenState();
}

class _VoiceNotesScreenState extends State<VoiceNotesScreen> {
  final _repo = NotebookRepository();
  final _recorder = VoiceRecorderService();
  final _player = AudioPlayer();
  final _searchCtrl = TextEditingController();
  Timer? _searchDebounce;

  List<Map<String, Object?>> _clips = [];
  Directory? _dataDir;
  bool _loading = true;
  bool _recording = false;
  bool _gridMode = true;
  bool _autoAdvanceRadio = true;

  int _elapsedSec = 0;
  Timer? _recTimer;
  final List<int> _pendingRecMarkerMs = [];
  String _nextIcon = pickRandomVoiceIcon();

  // Active Radio Player state
  int _activeIndex = -1;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  List<AudioMarkerModel> _activeMarkers = [];

  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<void>? _compSub;

  @override
  void initState() {
    super.initState();
    _posSub = _player.onPositionChanged.listen((pos) {
      if (mounted) setState(() => _position = pos);
    });
    _durSub = _player.onDurationChanged.listen((dur) {
      if (mounted) setState(() => _duration = dur);
    });
    _compSub = _player.onPlayerComplete.listen((_) {
      if (!mounted) return;
      if (_autoAdvanceRadio && _activeIndex >= 0 && _activeIndex + 1 < _clips.length) {
        _playAtIndex(_activeIndex + 1);
      } else {
        setState(() {
          _isPlaying = false;
          _position = Duration.zero;
        });
      }
    });
    _load();
  }

  @override
  void didUpdateWidget(covariant VoiceNotesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _load();
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _recTimer?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _compSub?.cancel();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final dir = await DatabaseHelper.instance.dataDir;
    final clips = await _repo.listAllRadioClips(limit: 200, query: _searchCtrl.text);
    final fresh = await _repo.pickFreshVoiceIcon();
    if (!mounted) return;
    setState(() {
      _dataDir = dir;
      _clips = clips;
      _nextIcon = fresh;
      if (_activeIndex >= clips.length) {
        _activeIndex = -1;
        _activeMarkers = [];
      }
      _loading = false;
    });
    if (_activeIndex >= 0 && _activeIndex < clips.length) {
      await _loadActiveMarkers((clips[_activeIndex]['id'] as num).toInt());
    }
  }

  Future<void> _loadActiveMarkers(int audioId) async {
    final markers = await _repo.listAudioMarkers(audioId);
    if (!mounted) return;
    setState(() => _activeMarkers = markers);
  }

  void _shuffleNextIcon() {
    setState(() {
      _nextIcon = pickRandomVoiceIcon(avoid: [_nextIcon]);
    });
  }

  Future<void> _toggleRecord() async {
    final isAr = widget.i18n.isAr;
    if (_recording) {
      _recTimer?.cancel();
      _recTimer = null;
      final capturedMarkers = List<int>.from(_pendingRecMarkerMs);
      _pendingRecMarkerMs.clear();
      final res = await _recorder.stopRecording();
      if (!mounted) return;
      setState(() {
        _recording = false;
        _elapsedSec = 0;
      });
      if (res != null) {
        final created = await _repo.createQuickVoiceNote(
          filename: res.filename,
          durationMs: res.durationMs,
          title: widget.i18n.t('voice_default_title'),
          icon: _nextIcon,
        );
        // Save any live timestamp markers dropped during recording
        for (int i = 0; i < capturedMarkers.length; i++) {
          final sec = (capturedMarkers[i] / 1000).floor();
          await _repo.addAudioMarker(
            audioId: created.audio.id,
            positionMs: capturedMarkers[i],
            comment: isAr ? 'علامة عند الثانية ${_fmtSec(sec)}' : 'Marker at ${_fmtSec(sec)}',
          );
        }
        widget.onDataChanged?.call();
        await _load();
        // Auto-select the newly recorded clip in Radio Deck so user can annotate markers right away
        if (mounted && _clips.isNotEmpty) {
          setState(() {
            _activeIndex = 0;
            _duration = Duration(milliseconds: res.durationMs);
            _position = Duration.zero;
          });
          await _loadActiveMarkers(created.audio.id);
        }
      }
      return;
    }

    await _player.stop();
    setState(() => _isPlaying = false);

    final started = await _recorder.startRecording();
    if (!mounted) return;
    if (started == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAr ? 'يرجى منح إذن الميكروفون' : 'Microphone permission required',
          ),
        ),
      );
      return;
    }
    _pendingRecMarkerMs.clear();
    setState(() {
      _recording = true;
      _elapsedSec = 0;
    });
    _recTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _recording) {
        setState(() => _elapsedSec++);
      }
    });
  }

  void _dropLiveRecordingMarker() {
    if (!_recording) return;
    final ms = _elapsedSec * 1000;
    setState(() => _pendingRecMarkerMs.add(ms));
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(milliseconds: 1200),
        content: Text(
          widget.i18n.isAr
              ? '📌 تم حفظ علامة عند ${_fmtSec(_elapsedSec)}'
              : '📌 Dropped marker at ${_fmtSec(_elapsedSec)}',
        ),
      ),
    );
  }

  Future<void> _playAtIndex(int idx, {Duration? seekTo}) async {
    if (idx < 0 || idx >= _clips.length || _dataDir == null) return;
    final clip = _clips[idx];
    final audioId = (clip['id'] as num).toInt();
    final filename = (clip['filename'] as String?) ?? '';
    final file = File(p.join(_dataDir!.path, 'audio', filename));
    if (!await file.exists()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.i18n.isAr
                  ? 'ملف الصوت غير موجود محلياً بعد (زامن عبر USB)'
                  : 'Audio file missing locally — run USB sync',
            ),
          ),
        );
      }
      return;
    }

    final knownDurMs = (clip['duration_ms'] as num?)?.toInt() ?? 0;
    await _player.stop();
    await _player.play(DeviceFileSource(file.path));
    if (seekTo != null && seekTo > Duration.zero) {
      await _player.seek(seekTo);
    }
    if (!mounted) return;
    setState(() {
      _activeIndex = idx;
      _isPlaying = true;
      _position = seekTo ?? Duration.zero;
      if (knownDurMs > 0) _duration = Duration(milliseconds: knownDurMs);
    });
    await _loadActiveMarkers(audioId);
  }

  Future<void> _togglePlayPauseActive() async {
    if (_activeIndex < 0 || _activeIndex >= _clips.length) {
      if (_clips.isNotEmpty) {
        await _playAtIndex(0);
      }
      return;
    }
    if (_isPlaying) {
      await _player.pause();
      if (mounted) setState(() => _isPlaying = false);
    } else {
      if (_position == Duration.zero) {
        await _playAtIndex(_activeIndex);
      } else {
        await _player.resume();
        if (mounted) setState(() => _isPlaying = true);
      }
    }
  }

  Future<void> _seekToMs(int ms) async {
    final maxMs = _effectiveTotalMs;
    final targetMs = ms.clamp(0, maxMs > 0 ? maxMs : ms);
    if (_activeIndex < 0 || _activeIndex >= _clips.length) return;
    if (!_isPlaying && _position == Duration.zero) {
      await _playAtIndex(_activeIndex, seekTo: Duration(milliseconds: targetMs));
    } else {
      await _player.seek(Duration(milliseconds: targetMs));
      if (!_isPlaying) {
        await _player.resume();
        setState(() => _isPlaying = true);
      }
      setState(() => _position = Duration(milliseconds: targetMs));
    }
  }

  int get _effectiveTotalMs {
    if (_duration.inMilliseconds > 0) return _duration.inMilliseconds;
    if (_activeIndex >= 0 && _activeIndex < _clips.length) {
      return (_clips[_activeIndex]['duration_ms'] as num?)?.toInt() ?? 0;
    }
    return 0;
  }

  Future<void> _addOrEditMarkerDialog({
    required int audioId,
    AudioMarkerModel? existing,
    int? initialMs,
  }) async {
    final isAr = widget.i18n.isAr;
    int sec = existing != null
        ? existing.positionSeconds
        : ((initialMs ?? _position.inMilliseconds) / 1000).floor();
    final maxSec = (_effectiveTotalMs / 1000).ceil();
    final commentCtrl = TextEditingController(text: existing?.comment ?? '');

    final saved = await showDialog<({int positionMs, String comment})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(
            existing == null
                ? (isAr ? '📌 إضافة علامة صوتية بالثانية' : '📌 Add Timestamp Marker')
                : (isAr ? 'تعديل العلامة الصوتية' : 'Edit Timestamp Marker'),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Second stepper control
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.primaryContainer.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      onPressed: sec > 0 ? () => setDlgState(() => sec--) : null,
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Column(
                        children: [
                          Text(
                            _fmtSec(sec),
                            style: Theme.of(ctx).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            isAr ? 'الثانية $sec' : 'Second $sec',
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: (maxSec <= 0 || sec < maxSec) ? () => setDlgState(() => sec++) : null,
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: commentCtrl,
                autofocus: true,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: isAr ? 'التعليق على هذه الثانية' : 'Comment at this second',
                  hintText: isAr
                      ? 'مثال: هنا ذكر النقطة المهمة أو الرقم...'
                      : 'e.g. Key formula mentioned here...',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(widget.i18n.t('cancel'))),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx, (positionMs: sec * 1000, comment: commentCtrl.text.trim()));
              },
              icon: const Icon(Icons.push_pin, size: 18),
              label: Text(widget.i18n.t('save')),
            ),
          ],
        ),
      ),
    );
    commentCtrl.dispose();

    if (saved == null || !mounted) return;
    final cleanComment = saved.comment.isEmpty
        ? (isAr ? 'علامة عند ${_fmtSec(saved.positionMs ~/ 1000)}' : 'Marker at ${_fmtSec(saved.positionMs ~/ 1000)}')
        : saved.comment;

    if (existing == null) {
      await _repo.addAudioMarker(
        audioId: audioId,
        positionMs: saved.positionMs,
        comment: cleanComment,
      );
    } else {
      await _repo.updateAudioMarker(
        existing.id,
        positionMs: saved.positionMs,
        comment: cleanComment,
      );
    }
    widget.onDataChanged?.call();
    await _loadActiveMarkers(audioId);
    // Refresh marker badge counts on list without resetting active playback
    final updatedClips = await _repo.listAllRadioClips(limit: 200, query: _searchCtrl.text);
    if (mounted) {
      setState(() => _clips = updatedClips);
    }
  }

  Future<void> _deleteMarker(AudioMarkerModel marker) async {
    await _repo.deleteAudioMarker(marker.id);
    widget.onDataChanged?.call();
    await _loadActiveMarkers(marker.audioId);
    final updatedClips = await _repo.listAllRadioClips(limit: 200, query: _searchCtrl.text);
    if (mounted) {
      setState(() => _clips = updatedClips);
    }
  }

  Future<void> _openMarkersSheet(int clipIdx) async {
    if (clipIdx < 0 || clipIdx >= _clips.length) return;
    final clip = _clips[clipIdx];
    final audioId = (clip['id'] as num).toInt();
    if (_activeIndex != clipIdx) {
      setState(() {
        _activeIndex = clipIdx;
        _position = Duration.zero;
        _duration = Duration(milliseconds: (clip['duration_ms'] as num?)?.toInt() ?? 0);
      });
    }
    await _loadActiveMarkers(audioId);
    if (!mounted) return;
    final isAr = widget.i18n.isAr;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SafeArea(
            child: DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.65,
              minChildSize: 0.4,
              maxChildSize: 0.9,
              builder: (_, scrollCtrl) => Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Row(
                      children: [
                        Text(
                          '${((clip['icon'] as String?) ?? '').trim().isNotEmpty ? clip['icon'] : fallbackVoiceIcon(audioId)}',
                          style: const TextStyle(fontSize: 28),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isAr ? 'علامات وتعليقات الملاحظة الصوتية' : 'Voice Note Timestamp Markers',
                                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              Text(
                                '${clip['title'] ?? clip['filename']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(ctx).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: () async {
                            await _addOrEditMarkerDialog(audioId: audioId);
                            setSheetState(() {});
                          },
                          icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                          label: Text(isAr ? 'علامة' : 'Mark'),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: _activeMarkers.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                isAr
                                    ? 'لا توجد علامات بعد.\nاضغط "علامة" لوضع تعليق على أي ثانية داخل المقطع الصوتي!'
                                    : 'No markers yet.\nTap "Mark" to annotate any second of this voice note!',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        : ListView.separated(
                            controller: scrollCtrl,
                            padding: const EdgeInsets.all(12),
                            itemCount: _activeMarkers.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 6),
                            itemBuilder: (_, idx) {
                              final m = _activeMarkers[idx];
                              return Card(
                                margin: EdgeInsets.zero,
                                child: ListTile(
                                  leading: CircleAvatar(
                                    child: Text(
                                      m.formattedTimestamp,
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                  title: Text(m.comment, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  subtitle: Text(
                                    isAr ? 'اضغط للتشغيل من الثانية ${m.positionSeconds}' : 'Tap to jump to ${m.positionSeconds}s',
                                  ),
                                  onTap: () async {
                                    Navigator.pop(ctx);
                                    await _playAtIndex(clipIdx, seekTo: Duration(milliseconds: m.positionMs));
                                  },
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.edit_outlined, size: 20),
                                        onPressed: () async {
                                          await _addOrEditMarkerDialog(audioId: audioId, existing: m);
                                          setSheetState(() {});
                                        },
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.delete_outline, size: 20),
                                        onPressed: () async {
                                          await _deleteMarker(m);
                                          setSheetState(() {});
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _rerollClipIcon(int audioId) async {
    await _repo.updateAudioIcon(audioId);
    widget.onDataChanged?.call();
    await _load();
  }

  Future<void> _openNote(int noteId) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => NoteDetailScreen(i18n: widget.i18n, noteId: noteId),
      ),
    );
    if (changed == true) {
      widget.onDataChanged?.call();
      await _load();
    }
  }

  String _fmtSec(int sec) {
    final safe = sec < 0 ? 0 : sec;
    final m = (safe ~/ 60).toString().padLeft(2, '0');
    final s = (safe % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String _fmtMs(int ms) {
    final total = (ms / 1000).round();
    final m = total ~/ 60;
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final isAr = i18n.isAr;
    final cs = Theme.of(context).colorScheme;
    final width = MediaQuery.of(context).size.width;
    final cols = width >= 900 ? 4 : (width >= 600 ? 3 : 2);
    final activeClip = (_activeIndex >= 0 && _activeIndex < _clips.length) ? _clips[_activeIndex] : null;

    return Scaffold(
      body: Column(
        children: [
          // 1. Voice-First Hero Recorder Card (+ Live Second Marker button while recording!)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Card(
              elevation: 2,
              color: _recording ? cs.errorContainer : cs.primaryContainer.withValues(alpha: 0.72),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: _recording ? null : _shuffleNextIcon,
                          child: Container(
                            width: 60,
                            height: 60,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: cs.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: cs.primary.withValues(alpha: 0.45), width: 2),
                            ),
                            child: Text(_nextIcon, style: const TextStyle(fontSize: 34)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SizedBox(
                            height: 62,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: _recording ? cs.error : cs.primary,
                                foregroundColor: _recording ? cs.onError : cs.onPrimary,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                                textStyle: Theme.of(context)
                                    .textTheme
                                    .labelLarge
                                    ?.copyWith(fontSize: 16, fontWeight: FontWeight.w800),
                              ),
                              onPressed: _toggleRecord,
                              icon: Icon(_recording ? Icons.stop_circle : Icons.mic, size: 30),
                              label: Text(
                                _recording
                                    ? '${_fmtSec(_elapsedSec)} • ${i18n.t('voice_tap_stop')}'
                                    : i18n.t('voice_tap_start'),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_recording) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _dropLiveRecordingMarker,
                              icon: const Icon(Icons.push_pin_outlined),
                              label: Text(
                                isAr
                                    ? '📌 وضع علامة عند الثانية ${_fmtSec(_elapsedSec)} (${_pendingRecMarkerMs.length})'
                                    : '📌 Drop Marker at ${_fmtSec(_elapsedSec)} (${_pendingRecMarkerMs.length})',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

          // 2. Interactive Radio Deck with Second-by-Second Timeline & Marker Pins
          if (activeClip != null) _buildRadioDeck(context, activeClip, isAr, cs),

          // 3. Search & View Toggle Bar (searches voice titles + timestamp marker comments!)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) {
                      setState(() {});
                      _searchDebounce?.cancel();
                      _searchDebounce = Timer(const Duration(milliseconds: 220), _load);
                    },
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.search, size: 20),
                      hintText: isAr
                          ? 'ابحث في الراديو أو تعليقات العلامات الصوتية...'
                          : 'Search voice notes & timestamp marker comments...',
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                _searchCtrl.clear();
                                _load();
                              },
                            )
                          : null,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  tooltip: isAr ? 'التشغيل المتسلسل التلقائي' : 'Sequential Radio Auto-Next',
                  onPressed: () => setState(() => _autoAdvanceRadio = !_autoAdvanceRadio),
                  icon: Icon(
                    _autoAdvanceRadio ? Icons.radio : Icons.radio_button_off,
                    color: _autoAdvanceRadio ? cs.primary : cs.onSurfaceVariant,
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: _gridMode
                      ? (isAr ? 'عرض قائمة الراديو' : 'Switch to Radio List')
                      : (isAr ? 'عرض شبكة الأيقونات' : 'Switch to Picture Grid'),
                  onPressed: () => setState(() => _gridMode = !_gridMode),
                  icon: Icon(_gridMode ? Icons.view_list_rounded : Icons.grid_view_rounded),
                ),
              ],
            ),
          ),

          // 4. Voice Clips Grid or Sequential Radio List
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _clips.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('📻', style: TextStyle(fontSize: 64)),
                              const SizedBox(height: 12),
                              Text(
                                i18n.t('voice_empty'),
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: _gridMode
                            ? _buildGridView(cols, isAr, cs)
                            : _buildPlaylistView(isAr, cs),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildRadioDeck(
    BuildContext context,
    Map<String, Object?> clip,
    bool isAr,
    ColorScheme cs,
  ) {
    final audioId = (clip['id'] as num).toInt();
    final rawIcon = ((clip['icon'] as String?) ?? '').trim();
    final icon = rawIcon.isNotEmpty ? rawIcon : fallbackVoiceIcon(audioId);
    final totalMs = _effectiveTotalMs;
    final posMs = _position.inMilliseconds.clamp(0, totalMs > 0 ? totalMs : 1);

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      elevation: 3,
      color: cs.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: cs.primary.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row: active icon + title + "+ Marker at current second" CTA
            Row(
              children: [
                Text(icon, style: const TextStyle(fontSize: 28)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${clip['title'] ?? clip['filename']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                      ),
                      Text(
                        '${_fmtSec(posMs ~/ 1000)} / ${_fmtSec(totalMs ~/ 1000)} • ${_activeMarkers.length} ${isAr ? "علامة" : "markers"}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.primary),
                      ),
                    ],
                  ),
                ),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  onPressed: () => _addOrEditMarkerDialog(audioId: audioId, initialMs: posMs),
                  icon: const Icon(Icons.push_pin, size: 17),
                  label: Text(
                    isAr ? 'علامة (${_fmtSec(posMs ~/ 1000)})' : 'Mark ${_fmtSec(posMs ~/ 1000)}',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                ),
              ],
            ),

            // Interactive Timeline Slider with Marker Pins visually positioned along the track!
            SizedBox(
              height: 36,
              child: LayoutBuilder(
                builder: (ctx, constraints) {
                  final trackWidth = constraints.maxWidth - 24;
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      Slider(
                        value: totalMs > 0 ? posMs.toDouble() : 0.0,
                        min: 0.0,
                        max: totalMs > 0 ? totalMs.toDouble() : 1.0,
                        onChanged: (v) => setState(() => _position = Duration(milliseconds: v.round())),
                        onChangeEnd: (v) => _seekToMs(v.round()),
                      ),
                      if (totalMs > 0 && trackWidth > 0)
                        for (final m in _activeMarkers)
                          Positioned(
                            left: 12 + ((m.positionMs / totalMs).clamp(0.0, 1.0) * trackWidth) - 5,
                            top: 2,
                            child: Tooltip(
                              message: '${m.formattedTimestamp} — ${m.comment}',
                              child: GestureDetector(
                                onTap: () => _seekToMs(m.positionMs),
                                child: Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: Colors.amber.shade700,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 1.5),
                                  ),
                                ),
                              ),
                            ),
                          ),
                    ],
                  );
                },
              ),
            ),

            // Playback Transport Controls
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  tooltip: isAr ? 'المقطع السابق' : 'Previous Clip',
                  onPressed: _activeIndex > 0 ? () => _playAtIndex(_activeIndex - 1) : null,
                  icon: const Icon(Icons.skip_previous_rounded),
                ),
                IconButton(
                  tooltip: '-5s',
                  onPressed: () => _seekToMs((posMs - 5000).clamp(0, totalMs)),
                  icon: const Icon(Icons.replay_5_rounded),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    shape: const CircleBorder(),
                    padding: const EdgeInsets.all(10),
                  ),
                  onPressed: _togglePlayPauseActive,
                  child: Icon(_isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 28),
                ),
                IconButton(
                  tooltip: '+5s',
                  onPressed: () => _seekToMs((posMs + 5000).clamp(0, totalMs)),
                  icon: const Icon(Icons.forward_5_rounded),
                ),
                IconButton(
                  tooltip: isAr ? 'المقطع التالي' : 'Next Clip',
                  onPressed: _activeIndex + 1 < _clips.length ? () => _playAtIndex(_activeIndex + 1) : null,
                  icon: const Icon(Icons.skip_next_rounded),
                ),
                IconButton(
                  tooltip: isAr ? 'كل العلامات والتعليقات' : 'All Markers',
                  onPressed: () => _openMarkersSheet(_activeIndex),
                  icon: const Icon(Icons.bookmarks_outlined),
                ),
              ],
            ),

            // Quick horizontal marker chips (tap to jump straight to that second!)
            if (_activeMarkers.isNotEmpty) ...[
              const SizedBox(height: 6),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _activeMarkers.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (_, idx) {
                    final m = _activeMarkers[idx];
                    return InputChip(
                      avatar: const Icon(Icons.push_pin, size: 15, color: Colors.amber),
                      label: Text(
                        '${m.formattedTimestamp} • ${m.comment}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: () => _seekToMs(m.positionMs),
                      onDeleted: () => _deleteMarker(m),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildGridView(int cols, bool isAr, ColorScheme cs) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.92,
      ),
      itemCount: _clips.length,
      itemBuilder: (_, idx) {
        final clip = _clips[idx];
        final id = (clip['id'] as num).toInt();
        final noteId = (clip['note_id'] as num).toInt();
        final rawIcon = ((clip['icon'] as String?) ?? '').trim();
        final icon = rawIcon.isNotEmpty ? rawIcon : fallbackVoiceIcon(id);
        final durMs = (clip['duration_ms'] as num?)?.toInt() ?? 0;
        final markerCount = (clip['marker_count'] as num?)?.toInt() ?? 0;
        final isActive = _activeIndex == idx;
        final isPlayingThis = isActive && _isPlaying;

        return Card(
          elevation: isActive ? 4 : 1,
          color: isActive ? cs.primaryContainer : cs.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: isActive ? cs.primary : cs.outlineVariant.withValues(alpha: 0.5),
              width: isActive ? 2.2 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              if (isPlayingThis) {
                _togglePlayPauseActive();
              } else {
                _playAtIndex(idx);
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => _rerollClipIcon(id),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Text('🎲', style: TextStyle(fontSize: 16)),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => _openMarkersSheet(idx),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              decoration: BoxDecoration(
                                color: markerCount > 0 ? Colors.amber.withValues(alpha: 0.25) : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.push_pin_outlined,
                                    size: 16,
                                    color: markerCount > 0 ? Colors.amber.shade800 : cs.onSurfaceVariant,
                                  ),
                                  if (markerCount > 0) ...[
                                    const SizedBox(width: 2),
                                    Text(
                                      '$markerCount',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.amber.shade900,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => showWirelessSendSheet(
                              context,
                              i18n: widget.i18n,
                              noteIds: [noteId],
                            ),
                            child: const Padding(
                              padding: EdgeInsets.all(4),
                              child: Text('📡', style: TextStyle(fontSize: 15)),
                            ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => _openNote(noteId),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(Icons.open_in_new, size: 17, color: cs.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Text(icon, style: const TextStyle(fontSize: 50)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: isPlayingThis ? cs.primary : cs.secondaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isPlayingThis ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          size: 20,
                          color: isPlayingThis ? cs.onPrimary : cs.onSecondaryContainer,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _fmtMs(durMs),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: isPlayingThis ? cs.onPrimary : cs.onSecondaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPlaylistView(bool isAr, ColorScheme cs) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
      itemCount: _clips.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (_, idx) {
        final clip = _clips[idx];
        final id = (clip['id'] as num).toInt();
        final noteId = (clip['note_id'] as num).toInt();
        final rawIcon = ((clip['icon'] as String?) ?? '').trim();
        final icon = rawIcon.isNotEmpty ? rawIcon : fallbackVoiceIcon(id);
        final durMs = (clip['duration_ms'] as num?)?.toInt() ?? 0;
        final markerCount = (clip['marker_count'] as num?)?.toInt() ?? 0;
        final isActive = _activeIndex == idx;

        return Card(
          margin: EdgeInsets.zero,
          color: isActive ? cs.primaryContainer : null,
          child: ListTile(
            leading: Text(icon, style: const TextStyle(fontSize: 30)),
            title: Text(
              '${clip['title'] ?? clip['filename']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              '${_fmtMs(durMs)} • ${markerCount > 0 ? "📌 $markerCount ${isAr ? "علامة" : "markers"} • " : ""}${clip['note_body'] ?? ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => isActive ? _togglePlayPauseActive() : _playAtIndex(idx),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: isAr ? 'علامات الثواني' : 'Timestamp Markers',
                  icon: Icon(
                    Icons.push_pin_outlined,
                    color: markerCount > 0 ? Colors.amber.shade800 : null,
                  ),
                  onPressed: () => _openMarkersSheet(idx),
                ),
                IconButton(
                  tooltip: isAr ? 'فتح الملاحظة' : 'Open Note',
                  icon: const Icon(Icons.open_in_new, size: 20),
                  onPressed: () => _openNote(noteId),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
