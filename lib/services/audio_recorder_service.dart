import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';

import '../core/database_helper.dart';

/// Records pure WAV/PCM voice notes compatible directly with MOUSSAHAMDI Notebook Desktop.
class VoiceRecorderService {
  final AudioRecorder _recorder = AudioRecorder();
  static const _uuid = Uuid();

  String? _activeFilename;
  DateTime? _startedAt;

  bool get isRecording => _activeFilename != null;

  Future<bool> hasPermission() => _recorder.hasPermission();

  Future<String?> startRecording() async {
    if (!await _recorder.hasPermission()) {
      return null;
    }
    final audioDir = await DatabaseHelper.instance.mediaDir('audio');
    final filename = 'voice_${_uuid.v4().replaceAll('-', '').substring(0, 10)}.wav';
    final fullPath = p.join(audioDir.path, filename);

    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: fullPath,
    );
    _activeFilename = filename;
    _startedAt = DateTime.now();
    return filename;
  }

  Future<({String filename, int durationMs})?> stopRecording() async {
    final filename = _activeFilename;
    final started = _startedAt;
    _activeFilename = null;
    _startedAt = null;

    final recordedPath = await _recorder.stop();
    if (filename == null || recordedPath == null || !File(recordedPath).existsSync()) {
      return null;
    }
    final durationMs = started != null
        ? DateTime.now().difference(started).inMilliseconds
        : 0;
    return (filename: filename, durationMs: durationMs);
  }

  Future<void> dispose() async {
    await _recorder.dispose();
  }
}
