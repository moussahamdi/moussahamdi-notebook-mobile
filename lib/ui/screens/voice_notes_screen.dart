import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/database_helper.dart';
import '../../core/i18n.dart';
import '../../core/voice_icons.dart';
import '../../services/audio_recorder_service.dart';
import '../../services/notebook_repository.dart';
import '../widgets/wireless_send_sheet.dart';
import 'note_detail_screen.dart';

/// Voice-First Landing Screen designed for everyone — especially workers who
/// cannot read or write. One big tap starts/stops recording with zero typing,
/// and each voice note automatically receives a bold random picture icon so it
/// can be recognized and replayed at a glance.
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

  List<Map<String, Object?>> _clips = [];
  Directory? _dataDir;
  bool _loading = true;
  bool _recording = false;
  int _elapsedSec = 0;
  Timer? _recTimer;
  String _nextIcon = pickRandomVoiceIcon();
  String? _playingFilename;

  @override
  void initState() {
    super.initState();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingFilename = null);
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
    _recTimer?.cancel();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final dir = await DatabaseHelper.instance.dataDir;
    final clips = await _repo.listAllRadioClips(limit: 200);
    final fresh = await _repo.pickFreshVoiceIcon();
    if (!mounted) return;
    setState(() {
      _dataDir = dir;
      _clips = clips;
      _nextIcon = fresh;
      _loading = false;
    });
  }

  void _shuffleNextIcon() {
    setState(() {
      _nextIcon = pickRandomVoiceIcon(avoid: [_nextIcon]);
    });
  }

  Future<void> _toggleRecord() async {
    if (_recording) {
      _recTimer?.cancel();
      _recTimer = null;
      final res = await _recorder.stopRecording();
      if (!mounted) return;
      setState(() {
        _recording = false;
        _elapsedSec = 0;
      });
      if (res != null) {
        await _repo.createQuickVoiceNote(
          filename: res.filename,
          durationMs: res.durationMs,
          title: widget.i18n.t('voice_default_title'),
          icon: _nextIcon,
        );
        widget.onDataChanged?.call();
        await _load();
      }
      return;
    }

    await _player.stop();
    setState(() => _playingFilename = null);

    final started = await _recorder.startRecording();
    if (!mounted) return;
    if (started == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.i18n.isAr ? 'يرجى منح إذن الميكروفون' : 'Microphone permission required',
          ),
        ),
      );
      return;
    }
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

  Future<void> _togglePlay(Map<String, Object?> clip) async {
    final filename = (clip['filename'] as String?) ?? '';
    if (filename.isEmpty || _dataDir == null) return;
    if (_playingFilename == filename) {
      await _player.stop();
      setState(() => _playingFilename = null);
      return;
    }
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
    await _player.stop();
    await _player.play(DeviceFileSource(file.path));
    setState(() => _playingFilename = filename);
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
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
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
    final cs = Theme.of(context).colorScheme;
    final width = MediaQuery.of(context).size.width;
    final cols = width >= 900 ? 4 : (width >= 600 ? 3 : 2);

    return Scaffold(
      body: Column(
        children: [
          // Big Voice-First Hero Recorder Card (Zero typing required!)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Card(
              elevation: 2,
              color: _recording ? cs.errorContainer : cs.primaryContainer.withValues(alpha: 0.7),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        // Random visual icon preview badge + dice shuffle
                        Column(
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: _recording ? null : _shuffleNextIcon,
                              child: Container(
                                width: 68,
                                height: 68,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: cs.surface,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: cs.primary.withValues(alpha: 0.45), width: 2),
                                ),
                                child: Text(_nextIcon, style: const TextStyle(fontSize: 40)),
                              ),
                            ),
                            const SizedBox(height: 4),
                            InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: _recording ? null : _shuffleNextIcon,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                child: Text(
                                  '🎲',
                                  style: TextStyle(fontSize: 18, color: cs.onSurface),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 14),
                        // Huge 1-Tap Record / Stop Button
                        Expanded(
                          child: SizedBox(
                            height: 76,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: _recording ? cs.error : cs.primary,
                                foregroundColor: _recording ? cs.onError : cs.onPrimary,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                              ),
                              onPressed: _toggleRecord,
                              icon: Icon(_recording ? Icons.stop_circle : Icons.mic, size: 34),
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
                    const SizedBox(height: 8),
                    Text(
                      i18n.t('voice_hero_hint'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: _recording ? cs.onErrorContainer : cs.onPrimaryContainer,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Visual Picture-Icon Voice Notes Grid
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
                              const Text('🎙️', style: TextStyle(fontSize: 64)),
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
                        child: GridView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: 0.96,
                          ),
                          itemCount: _clips.length,
                          itemBuilder: (_, idx) {
                            final clip = _clips[idx];
                            final id = (clip['id'] as num).toInt();
                            final noteId = (clip['note_id'] as num).toInt();
                            final filename = (clip['filename'] as String?) ?? '';
                            final rawIcon = ((clip['icon'] as String?) ?? '').trim();
                            final icon = rawIcon.isNotEmpty ? rawIcon : fallbackVoiceIcon(id);
                            final durMs = (clip['duration_ms'] as num?)?.toInt() ?? 0;
                            final isPlaying = _playingFilename == filename;

                            return Card(
                              elevation: isPlaying ? 4 : 1,
                              color: isPlaying ? cs.primaryContainer : cs.surfaceContainerLow,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                                side: BorderSide(
                                  color: isPlaying ? cs.primary : cs.outlineVariant.withValues(alpha: 0.5),
                                  width: isPlaying ? 2.2 : 1,
                                ),
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () => _togglePlay(clip),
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
                                            child: Tooltip(
                                              message: i18n.t('voice_shuffle_icon'),
                                              child: const Padding(
                                                padding: EdgeInsets.all(4),
                                                child: Text('🎲', style: TextStyle(fontSize: 16)),
                                              ),
                                            ),
                                          ),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              InkWell(
                                                borderRadius: BorderRadius.circular(10),
                                                onTap: () => showWirelessSendSheet(
                                                  context,
                                                  i18n: i18n,
                                                  noteIds: [noteId],
                                                ),
                                                child: Tooltip(
                                                  message: i18n.t('send_wirelessly'),
                                                  child: const Padding(
                                                    padding: EdgeInsets.all(4),
                                                    child: Text('📡', style: TextStyle(fontSize: 16)),
                                                  ),
                                                ),
                                              ),
                                              InkWell(
                                                borderRadius: BorderRadius.circular(10),
                                                onTap: () => _openNote(noteId),
                                                child: Padding(
                                                  padding: const EdgeInsets.all(4),
                                                  child: Icon(Icons.open_in_new, size: 18, color: cs.onSurfaceVariant),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                      // HUGE distinctive picture icon for illiterate workers
                                      Text(icon, style: const TextStyle(fontSize: 54)),
                                      // Big Play/Stop pill + duration
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: isPlaying ? cs.primary : cs.secondaryContainer,
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
                                              size: 22,
                                              color: isPlaying ? cs.onPrimary : cs.onSecondaryContainer,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              _fmtMs(durMs),
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13,
                                                color: isPlaying ? cs.onPrimary : cs.onSecondaryContainer,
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
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
