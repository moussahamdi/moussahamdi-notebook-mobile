import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/i18n.dart';
import '../../models/notebook_models.dart';
import '../../services/audio_recorder_service.dart';
import '../../services/domain_services.dart';
import '../../services/notebook_repository.dart';
import '../widgets/profile_editor_section.dart';

class NoteEditorScreen extends StatefulWidget {
  final AppI18n i18n;
  final NoteModel? existing;
  final int? initialSectionId;
  final String? initialNoteType;
  final Map<String, dynamic>? initialProfileData;

  const NoteEditorScreen({
    super.key,
    required this.i18n,
    this.existing,
    this.initialSectionId,
    this.initialNoteType,
    this.initialProfileData,
  });

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  final _repo = NotebookRepository();
  final _recorder = VoiceRecorderService();
  final _picker = ImagePicker();

  late final TextEditingController _bodyCtrl;
  late final TextEditingController _tagsCtrl;
  List<SectionModel> _sections = [];
  int? _sectionId;
  String _noteType = 'simple';
  bool _isPinned = false;
  bool _saving = false;
  bool _recording = false;
  Map<String, dynamic> _profileData = {};

  final List<File> _pendingImages = [];
  final List<({String filename, int durationMs})> _pendingAudio = [];

  @override
  void initState() {
    super.initState();
    _bodyCtrl = TextEditingController(text: widget.existing?.body ?? '');
    _tagsCtrl = TextEditingController(text: widget.existing?.tags ?? '');
    _sectionId = widget.existing?.sectionId ?? widget.initialSectionId;
    _noteType = widget.existing?.noteType ?? widget.initialNoteType ?? 'simple';
    _isPinned = widget.existing?.isPinned ?? false;
    if (widget.existing == null && widget.initialProfileData != null) {
      _profileData = Map<String, dynamic>.from(widget.initialProfileData!);
    }
    _loadInitial();
  }

  Future<void> _loadInitial() async {
    final secs = await _repo.listSections();
    Map<String, dynamic>? prof;
    if (widget.existing != null && _noteType != 'simple') {
      prof = await _repo.getNoteProfile(widget.existing!.id, _noteType);
    }
    if (!mounted) return;
    setState(() {
      _sections = secs;
      if (prof != null) _profileData = prof;
    });
  }

  @override
  void dispose() {
    _bodyCtrl.dispose();
    _tagsCtrl.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final picked = await _picker.pickImage(source: source, imageQuality: 85);
    if (picked == null || !mounted) return;
    setState(() => _pendingImages.add(File(picked.path)));
  }

  Future<void> _toggleRecord() async {
    if (_recording) {
      final res = await _recorder.stopRecording();
      if (!mounted) return;
      setState(() {
        _recording = false;
        if (res != null) _pendingAudio.add(res);
      });
    } else {
      final started = await _recorder.startRecording();
      if (!mounted) return;
      if (started == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.i18n.isAr ? 'يرجى منح إذن الميكروفون' : 'Microphone permission required')),
        );
        return;
      }
      setState(() => _recording = true);
    }
  }

  Future<void> _save() async {
    if (_recording) {
      await _toggleRecord();
      if (!mounted) return;
    }
    var body = _bodyCtrl.text.trim();
    if (body.isEmpty && _pendingAudio.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.i18n.isAr ? 'اكتب نص الملاحظة أو سجّل صوتاً أولاً' : 'Enter note content or record a voice note first')),
      );
      return;
    }
    String? voiceIcon;
    if (body.isEmpty && _pendingAudio.isNotEmpty) {
      voiceIcon = await _repo.pickFreshVoiceIcon();
      body = '$voiceIcon ${widget.i18n.t('voice_default_title')}';
    }
    setState(() => _saving = true);
    int noteId;
    if (widget.existing == null) {
      noteId = await _repo.createNote(
        body: body,
        sectionId: _sectionId,
        noteType: _noteType,
        icon: voiceIcon,
        tags: _tagsCtrl.text,
        isPinned: _isPinned,
        profileData: _noteType != 'simple' ? _profileData : null,
      );
    } else {
      noteId = widget.existing!.id;
      await _repo.updateNote(
        id: noteId,
        body: body,
        sectionId: _sectionId,
        noteType: _noteType,
        tags: _tagsCtrl.text,
        isPinned: _isPinned,
        profileData: _profileData,
      );
    }

    for (final imgFile in _pendingImages) {
      await _repo.attachImage(noteId, imgFile);
    }
    for (final aud in _pendingAudio) {
      await _repo.attachAudio(
        noteId: noteId,
        filename: aud.filename,
        title: widget.i18n.t('voice_default_title'),
        icon: voiceIcon,
        durationMs: aud.durationMs,
      );
    }

    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? i18n.t('new_note') : i18n.t('edit_note')),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FilledButton.tonalIcon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check),
              label: Text(i18n.t('save')),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Voice Recording FIRST Option at top of editor
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: _recording ? cs.error : cs.primary,
              foregroundColor: _recording ? cs.onError : cs.onPrimary,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _toggleRecord,
            icon: Icon(_recording ? Icons.stop_circle : Icons.mic, size: 26),
            label: Text(
              _recording ? i18n.t('stop_recording') : '🎙️ ${i18n.t('record_voice')}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final sectionDropdown = DropdownButtonFormField<int?>(
                isExpanded: true,
                initialValue: _sections.any((s) => s.id == _sectionId) ? _sectionId : null,
                decoration: InputDecoration(labelText: i18n.t('sections')),
                items: [
                  DropdownMenuItem<int?>(
                    value: null,
                    child: Text(i18n.t('none'), overflow: TextOverflow.ellipsis),
                  ),
                  for (final s in _sections)
                    DropdownMenuItem<int?>(
                      value: s.id,
                      child: Text('${s.icon} ${s.name}', overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _sectionId = v),
              );

              final typeDropdown = DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: AppI18n.noteTypes.contains(_noteType) ? _noteType : 'simple',
                decoration: InputDecoration(labelText: i18n.isAr ? 'نوع الملاحظة' : 'Note Type'),
                items: [
                  for (final t in AppI18n.noteTypes)
                    DropdownMenuItem(
                      value: t,
                      child: Text(
                        '${AppI18n.noteTypeIcons[t]} ${i18n.noteTypeLabel(t)}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v != null && v != _noteType) {
                    setState(() {
                      _noteType = v;
                      _profileData = {};
                    });
                  }
                },
              );

              if (constraints.maxWidth < 500) {
                return Column(
                  children: [
                    typeDropdown,
                    const SizedBox(height: 10),
                    sectionDropdown,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: sectionDropdown),
                  const SizedBox(width: 12),
                  Expanded(child: typeDropdown),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _bodyCtrl,
            minLines: _noteType == 'simple' ? 6 : 2,
            maxLines: _noteType == 'simple' ? 16 : 5,
            decoration: InputDecoration(
              labelText: i18n.t('body'),
              hintText: i18n.t('body_hint'),
              alignLabelWithHint: true,
            ),
          ),
          ProfileEditorSection(
            i18n: i18n,
            noteType: _noteType,
            data: _profileData,
            onChanged: () {},
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _tagsCtrl,
            decoration: InputDecoration(
              labelText: i18n.t('tags'),
              hintText: i18n.t('tags_hint'),
              prefixIcon: const Icon(Icons.tag),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final st in DomainCalculators.suggestedTags(i18n.lang).take(12))
                ActionChip(
                  label: Text('#$st', style: const TextStyle(fontSize: 12)),
                  onPressed: () {
                    final cur = _tagsCtrl.text.trim();
                    if (!cur.contains(st)) {
                      _tagsCtrl.text = cur.isEmpty ? st : '$cur, $st';
                    }
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(i18n.t('pin_note')),
            value: _isPinned,
            onChanged: (v) => setState(() => _isPinned = v),
          ),
          const Divider(height: 24),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: () => _pickImage(ImageSource.camera),
                icon: const Icon(Icons.camera_alt_outlined),
                label: Text(i18n.t('add_photo_camera')),
              ),
              OutlinedButton.icon(
                onPressed: () => _pickImage(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(i18n.t('add_photo_gallery')),
              ),
              FilledButton.tonalIcon(
                style: _recording
                    ? FilledButton.styleFrom(backgroundColor: cs.errorContainer, foregroundColor: cs.onErrorContainer)
                    : null,
                onPressed: _toggleRecord,
                icon: Icon(_recording ? Icons.stop_circle : Icons.mic),
                label: Text(_recording ? i18n.t('stop_recording') : i18n.t('record_voice')),
              ),
            ],
          ),
          if (_pendingImages.isNotEmpty) ...[
            const SizedBox(height: 14),
            SizedBox(
              height: 92,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _pendingImages.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, idx) => Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.file(_pendingImages[idx], width: 92, height: 92, fit: BoxFit.cover),
                    ),
                    Positioned(
                      top: 2,
                      right: 2,
                      child: InkWell(
                        onTap: () => setState(() => _pendingImages.removeAt(idx)),
                        child: const CircleAvatar(
                          radius: 12,
                          backgroundColor: Colors.black54,
                          child: Icon(Icons.close, size: 14, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (_pendingAudio.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final aud in _pendingAudio)
              ListTile(
                dense: true,
                leading: const Icon(Icons.graphic_eq),
                title: Text(aud.filename),
                subtitle: Text('${(aud.durationMs / 1000).toStringAsFixed(1)}s'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() => _pendingAudio.remove(aud)),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
