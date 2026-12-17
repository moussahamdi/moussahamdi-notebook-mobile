import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../../core/database_helper.dart';
import '../../core/i18n.dart';
import '../../core/voice_icons.dart';
import '../../models/notebook_models.dart';
import '../../services/audio_recorder_service.dart';
import '../../services/notebook_repository.dart';
import '../widgets/profile_viewer_card.dart';
import '../widgets/wireless_send_sheet.dart';
import 'note_editor_screen.dart';

class NoteDetailScreen extends StatefulWidget {
  final AppI18n i18n;
  final int noteId;

  const NoteDetailScreen({
    super.key,
    required this.i18n,
    required this.noteId,
  });

  @override
  State<NoteDetailScreen> createState() => _NoteDetailScreenState();
}

class _NoteDetailScreenState extends State<NoteDetailScreen> {
  final _repo = NotebookRepository();
  final _recorder = VoiceRecorderService();
  final _player = AudioPlayer();
  final _picker = ImagePicker();
  final _commentCtrl = TextEditingController();

  NoteModel? _note;
  Map<String, dynamic>? _profile;
  List<CommentModel> _comments = [];
  List<NoteImageModel> _images = [];
  List<AudioAttachmentModel> _audio = [];
  Directory? _dataDir;

  bool _loading = true;
  bool _changed = false;
  bool _recording = false;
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
  void dispose() {
    _commentCtrl.dispose();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final dir = await DatabaseHelper.instance.dataDir;
    final note = await _repo.getNoteById(widget.noteId);
    if (note == null) {
      if (mounted) Navigator.of(context).pop(true);
      return;
    }
    final profile = await _repo.getNoteProfile(note.id, note.noteType);
    final comments = await _repo.listComments(note.id);
    final images = await _repo.listImages(note.id);
    final audio = await _repo.listAudio(note.id);
    if (!mounted) return;
    setState(() {
      _dataDir = dir;
      _note = note;
      _profile = profile;
      _comments = comments;
      _images = images;
      _audio = audio;
      _loading = false;
    });
  }

  Future<void> _edit() async {
    if (_note == null) return;
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => NoteEditorScreen(i18n: widget.i18n, existing: _note),
      ),
    );
    if (ok == true) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _delete() async {
    final i18n = widget.i18n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(i18n.t('confirm_delete')),
        content: Text(i18n.t('confirm_delete_note')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(i18n.t('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(i18n.t('delete')),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _repo.deleteNote(widget.noteId);
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  Future<void> _addComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    await _repo.addComment(widget.noteId, text);
    _commentCtrl.clear();
    _changed = true;
    await _load();
  }

  Future<void> _attachPhoto(ImageSource src) async {
    final picked = await _picker.pickImage(source: src, imageQuality: 85);
    if (picked == null) return;
    await _repo.attachImage(widget.noteId, File(picked.path));
    _changed = true;
    await _load();
  }

  Future<void> _toggleRecordVoice() async {
    if (_recording) {
      final res = await _recorder.stopRecording();
      setState(() => _recording = false);
      if (res != null) {
        await _repo.attachAudio(
          noteId: widget.noteId,
          filename: res.filename,
          title: widget.i18n.isAr ? 'تسجيل ميداني' : 'Field Voice Note',
          durationMs: res.durationMs,
        );
        _changed = true;
        await _load();
      }
    } else {
      final started = await _recorder.startRecording();
      if (started == null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.i18n.isAr ? 'يرجى منح إذن الميكروفون' : 'Microphone permission required')),
        );
        return;
      }
      setState(() => _recording = true);
    }
  }

  Future<void> _togglePlay(AudioAttachmentModel aud) async {
    if (_playingFilename == aud.filename) {
      await _player.stop();
      setState(() => _playingFilename = null);
      return;
    }
    final file = File(p.join(_dataDir!.path, 'audio', aud.filename));
    if (!await file.exists()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.i18n.isAr ? 'ملف الصوت غير موجود محلياً بعد (زامن عبر USB)' : 'Audio file missing locally — run USB sync')),
        );
      }
      return;
    }
    await _player.stop();
    await _player.play(DeviceFileSource(file.path));
    setState(() => _playingFilename = aud.filename);
  }

  Widget _buildProfileCard(BuildContext context) {
    final pMap = _profile;
    if (pMap == null || pMap.isEmpty || _note == null) return const SizedBox.shrink();
    return ProfileViewerCard(
      i18n: widget.i18n,
      noteType: _note!.noteType,
      profile: pMap,
    );
  }

  Future<void> _addToFavoriteDialog() async {
    final lists = await _repo.listFavoriteLists();
    if (!mounted) return;
    if (lists.isEmpty) {
      final newId = await _repo.createFavoriteList(name: widget.i18n.isAr ? 'مفضلتي' : 'My Favorites');
      await _repo.addNoteToFavorite(newId, widget.noteId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.i18n.isAr ? 'تمت الإضافة إلى المفضلة ⭐' : 'Added to Favorites ⭐')),
        );
      }
      return;
    }
    final chosen = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(widget.i18n.t('favorites')),
        children: [
          for (final l in lists)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, l.id),
              child: Text('${l.icon} ${l.name} (${l.itemCount})'),
            ),
        ],
      ),
    );
    if (chosen != null) {
      await _repo.addNoteToFavorite(chosen, widget.noteId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.i18n.isAr ? 'تمت الإضافة إلى المفضلة ⭐' : 'Added to Favorites ⭐')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final cs = Theme.of(context).colorScheme;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_note != null ? '${_note!.icon} ${i18n.noteTypeLabel(_note!.noteType)}' : ''),
          actions: [
            IconButton(
              tooltip: i18n.t('send_wirelessly'),
              onPressed: _note == null
                  ? null
                  : () => showWirelessSendSheet(context, i18n: i18n, noteIds: [widget.noteId]),
              icon: const Icon(Icons.wifi_tethering),
            ),
            IconButton(
              tooltip: i18n.t('favorites'),
              onPressed: _addToFavoriteDialog,
              icon: const Icon(Icons.star_border),
            ),
            IconButton(onPressed: _edit, icon: const Icon(Icons.edit_outlined)),
            IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline)),
          ],
        ),
        body: _loading || _note == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Header metadata card
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (_note!.sectionName != null)
                                Chip(label: Text('📁 ${_note!.sectionName}')),
                              if (_note!.isPinned)
                                Chip(
                                  avatar: const Icon(Icons.push_pin, size: 16),
                                  label: Text(i18n.t('pinned')),
                                ),
                              for (final tag in _note!.tagList)
                                Chip(label: Text('#$tag')),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SelectableText(
                            _note!.body,
                            style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.6),
                          ),
                        ],
                      ),
                    ),
                  ),

                  _buildProfileCard(context),

                  // Voice Notes Section
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '🎙️ ${i18n.t('voice_notes')} (${_audio.length})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        style: _recording
                            ? FilledButton.styleFrom(backgroundColor: cs.errorContainer, foregroundColor: cs.onErrorContainer)
                            : null,
                        onPressed: _toggleRecordVoice,
                        icon: Icon(_recording ? Icons.stop : Icons.mic),
                        label: Text(_recording ? i18n.t('stop_recording') : i18n.t('record_voice')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final aud in _audio)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              aud.icon.trim().isNotEmpty ? aud.icon : fallbackVoiceIcon(aud.id),
                              style: const TextStyle(fontSize: 28),
                            ),
                            IconButton(
                              icon: Icon(
                                _playingFilename == aud.filename ? Icons.stop_circle : Icons.play_circle_fill,
                                size: 32,
                                color: cs.primary,
                              ),
                              onPressed: () => _togglePlay(aud),
                            ),
                          ],
                        ),
                        title: Text(aud.title.isNotEmpty ? aud.title : aud.filename),
                        subtitle: Text('${(aud.durationMs / 1000).toStringAsFixed(1)}s • ${aud.filename}'),
                        trailing: IconButton(
                          tooltip: i18n.t('voice_shuffle_icon'),
                          onPressed: () async {
                            await _repo.updateAudioIcon(aud.id);
                            _changed = true;
                            await _load();
                          },
                          icon: const Text('🎲', style: TextStyle(fontSize: 18)),
                        ),
                      ),
                    ),

                  // Images Section
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '🖼️ ${i18n.t('images')} (${_images.length})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        tooltip: i18n.t('add_photo_camera'),
                        onPressed: () => _attachPhoto(ImageSource.camera),
                        icon: const Icon(Icons.camera_alt_outlined),
                      ),
                      IconButton(
                        tooltip: i18n.t('add_photo_gallery'),
                        onPressed: () => _attachPhoto(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                      ),
                    ],
                  ),
                  if (_images.isNotEmpty && _dataDir != null) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 130,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _images.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (_, idx) {
                          final img = _images[idx];
                          final file = File(p.join(_dataDir!.path, 'images', img.filename));
                          return GestureDetector(
                            onTap: () {
                              if (!file.existsSync()) return;
                              showDialog(
                                context: context,
                                builder: (_) => Dialog(
                                  child: InteractiveViewer(child: Image.file(file)),
                                ),
                              );
                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: file.existsSync()
                                  ? Image.file(file, width: 130, height: 130, fit: BoxFit.cover)
                                  : Container(
                                      width: 130,
                                      height: 130,
                                      color: cs.surfaceContainerHighest,
                                      alignment: Alignment.center,
                                      child: const Icon(Icons.broken_image_outlined),
                                    ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],

                  // Comments Section
                  const SizedBox(height: 18),
                  Text('💬 ${i18n.t('comments')} (${_comments.length})',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  for (final c in _comments)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: Text(c.icon, style: const TextStyle(fontSize: 18)),
                        title: SelectableText(c.body),
                        subtitle: Text(
                          c.updatedAt.length >= 16 ? c.updatedAt.substring(0, 16).replaceFirst('T', ' ') : c.updatedAt,
                          style: const TextStyle(fontSize: 11),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, size: 18),
                          onPressed: () async {
                            await _repo.deleteComment(c.id);
                            _changed = true;
                            await _load();
                          },
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _commentCtrl,
                          decoration: InputDecoration(hintText: i18n.t('add_comment')),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: _addComment,
                        icon: const Icon(Icons.send),
                      ),
                    ],
                  ),
                  const SizedBox(height: 36),
                ],
              ),
      ),
    );
  }
}
