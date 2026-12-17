import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/database_helper.dart';
import '../models/notebook_models.dart';

/// Bidirectional USB Sync Service (Protocol v1) matching Python Desktop's `usb_sync_service.py`.
class UsbSyncService {
  UsbSyncService._();
  static final UsbSyncService instance = UsbSyncService._();

  static const int protocolVersion = 1;
  static const int defaultPort = 18765;

  HttpServer? _server;
  bool get isServerRunning => _server != null;

  // Per-session v2 chunked sync state
  Map<String, int> _v2SecUuidToId = {};
  Map<String, String> _v2Tombstones = {};
  int _v2SecAdded = 0;
  int _v2SecUpdated = 0;
  int _v2NotesAdded = 0;
  int _v2NotesUpdated = 0;
  int _v2CommentsAdded = 0;
  int _v2ImagesAdded = 0;
  int _v2AudioAdded = 0;

  final StreamController<String> _logController = StreamController<String>.broadcast();
  Stream<String> get logStream => _logController.stream;

  final StreamController<SyncReportModel> _syncCompletedController =
      StreamController<SyncReportModel>.broadcast();
  Stream<SyncReportModel> get onSyncCompleted => _syncCompletedController.stream;

  void _log(String msg) {
    final ts = DateTime.now().toIso8601String().substring(11, 19);
    _logController.add('[$ts] $msg');
  }

  String _utcNowIso() => DateTime.now().toUtc().toIso8601String();

  String _normalizeTs(Object? val) {
    if (val == null) return '';
    var s = val.toString().trim();
    if (s.isEmpty) return '';
    if (s.contains(' ') && !s.contains('T')) {
      s = s.replaceFirst(' ', 'T');
    }
    if (s.endsWith('Z')) {
      s = '${s.substring(0, s.length - 1)}+00:00';
    }
    final dt = DateTime.tryParse(s);
    return dt != null ? dt.toUtc().toIso8601String() : s;
  }

  DateTime _parseTs(Object? val) {
    final norm = _normalizeTs(val);
    if (norm.isEmpty) return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return DateTime.tryParse(norm)?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }

  bool _tsIsNewer(Object? candidate, Object? current) =>
      _parseTs(candidate).isAfter(_parseTs(current));

  Future<Map<String, Map<String, dynamic>>> buildMediaManifest(Directory rootDir) async {
    final manifest = <String, Map<String, dynamic>>{};
    for (final folder in DatabaseHelper.mediaFolders) {
      final sub = Directory(p.join(rootDir.path, folder));
      if (!await sub.exists()) continue;
      await for (final entity in sub.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        final rel = p.relative(entity.path, from: rootDir.path).replaceAll('\\', '/');
        final bytes = await entity.readAsBytes();
        manifest[rel] = {
          'size': bytes.length,
          'sha256': sha256.convert(bytes).toString(),
        };
      }
    }
    return manifest;
  }

  File _safeMediaFile(Directory rootDir, String relPath) {
    final normalized = relPath.replaceAll('\\', '/');
    final parts = normalized.split('/').where((s) => s.isNotEmpty).toList();
    if (normalized.startsWith('/') ||
        parts.isEmpty ||
        parts.contains('..') ||
        !DatabaseHelper.mediaFolders.contains(parts.first)) {
      throw ArgumentError('Invalid media path: $relPath');
    }
    return File(p.joinAll([rootDir.path, ...parts]));
  }

  Future<Map<String, dynamic>?> _exportNoteProfile(
    Database db,
    int noteId,
    String noteType,
    Map<int, String> noteIdToUuid,
  ) async {
    Future<Map<String, Object?>?> one(String tbl) async {
      final r = await db.query(tbl, where: 'note_id = ?', whereArgs: [noteId], limit: 1);
      return r.isEmpty ? null : r.first;
    }

    switch (noteType) {
      case 'contact':
        final pr = await one('contact_profiles');
        if (pr == null) return null;
        final pid = (pr['id'] as num).toInt();
        return {
          'full_name': pr['full_name'] ?? '',
          'email': pr['email'] ?? '',
          'home_address': pr['home_address'] ?? '',
          'work_address': pr['work_address'] ?? '',
          'latitude': pr['latitude'],
          'longitude': pr['longitude'],
          'notes': pr['notes'] ?? '',
          'phones': await db.rawQuery(
              'SELECT label, phone_number, sort_order FROM contact_phones WHERE contact_id = ? ORDER BY sort_order, id',
              [pid]),
          'websites': await db.rawQuery(
              'SELECT label, url, sort_order FROM contact_websites WHERE contact_id = ? ORDER BY sort_order, id',
              [pid]),
        };
      case 'location':
        final pr = await one('location_profiles');
        if (pr == null) return null;
        final pid = (pr['id'] as num).toInt();
        final cnid = (pr['contact_note_id'] as num?)?.toInt();
        return {
          'geometry_type': pr['geometry_type'] ?? 'point',
          'address_text': pr['address_text'] ?? '',
          'contact_note_sync_uuid': cnid != null ? noteIdToUuid[cnid] : null,
          'address_slot': pr['address_slot'] ?? 'none',
          'notes': pr['notes'] ?? '',
          'points': await db.rawQuery(
              'SELECT latitude, longitude, label, sort_order FROM location_points WHERE location_id = ? ORDER BY sort_order, id',
              [pid]),
        };
      case 'bookmark':
        final pr = await one('bookmark_profiles');
        if (pr == null) return null;
        return {
          'url': pr['url'] ?? '',
          'site_name': pr['site_name'] ?? '',
          'notes_summary': pr['notes_summary'] ?? '',
        };
      case 'citation':
        final pr = await one('citation_profiles');
        if (pr == null) return null;
        final pid = (pr['id'] as num).toInt();
        return {
          'quote_text': pr['quote_text'] ?? '',
          'source_kind': pr['source_kind'] ?? 'printed',
          'reference_name': pr['reference_name'] ?? '',
          'author': pr['author'] ?? '',
          'publication_year': pr['publication_year'] ?? '',
          'source_url': pr['source_url'] ?? '',
          'page_or_location': pr['page_or_location'] ?? '',
          'custom_details': await db.rawQuery(
              'SELECT field_name, field_value, sort_order FROM citation_custom_details WHERE citation_id = ? ORDER BY sort_order, id',
              [pid]),
        };
      case 'procedure':
        final pr = await one('procedure_profiles');
        if (pr == null) return null;
        final pid = (pr['id'] as num).toInt();
        return {
          'domain': pr['domain'] ?? 'general',
          'default_splits': pr['default_splits'] ?? 1,
          'summary_notes': pr['summary_notes'] ?? '',
          'ingredients': await db.rawQuery(
              'SELECT name, quantity, unit, split_parts, notes, sort_order FROM procedure_ingredients WHERE procedure_id = ? ORDER BY sort_order, id',
              [pid]),
          'steps': await db.rawQuery(
              'SELECT instruction, duration_value, duration_unit, sort_order FROM procedure_steps WHERE procedure_id = ? ORDER BY sort_order, id',
              [pid]),
        };
      case 'appointment':
        final pr = await one('appointment_profiles');
        if (pr == null) return null;
        final lnid = (pr['linked_note_id'] as num?)?.toInt();
        return {
          'linked_note_sync_uuid': lnid != null ? noteIdToUuid[lnid] : null,
          'start_at': _normalizeTs(pr['start_at']),
          'end_at': _normalizeTs(pr['end_at']),
          'is_all_day': ((pr['is_all_day'] as num?)?.toInt() ?? 0) != 0,
          'location_text': pr['location_text'] ?? '',
          'status': pr['status'] ?? 'scheduled',
        };
      case 'meter':
        final pr = await one('meter_profiles');
        if (pr == null) return null;
        final pid = (pr['id'] as num).toInt();
        return {
          'meter_type': pr['meter_type'] ?? 'electricity',
          'meter_number': pr['meter_number'] ?? '',
          'unit': pr['unit'] ?? 'kWh',
          'unit_price': pr['unit_price'] ?? 0.0,
          'currency': pr['currency'] ?? 'EGP',
          'notes': pr['notes'] ?? '',
          'readings': await db.rawQuery(
              'SELECT reading_date, value, note, sort_order FROM meter_readings WHERE meter_id = ? ORDER BY sort_order, id',
              [pid]),
        };
      case 'product':
        final pr = await one('product_profiles');
        if (pr == null) return null;
        final pid = (pr['id'] as num).toInt();
        return {
          'category': pr['category'] ?? '',
          'brand': pr['brand'] ?? '',
          'currency': pr['currency'] ?? 'EGP',
          'notes': pr['notes'] ?? '',
          'prices': await db.rawQuery(
              'SELECT store_name, price, currency, price_date, note, sort_order FROM product_prices WHERE product_id = ? ORDER BY sort_order, id',
              [pid]),
          'specs': await db.rawQuery(
              'SELECT spec_name, spec_value, unit, sort_order FROM product_specs WHERE product_id = ? ORDER BY sort_order, id',
              [pid]),
        };
      case 'comparison':
        final pr = await one('comparison_profiles');
        if (pr == null) return null;
        final pid = (pr['id'] as num).toInt();
        final rawItems = await db.rawQuery(
            'SELECT product_note_id, name, price, currency, rating, is_recommended, sort_order FROM comparison_items WHERE comparison_id = ? ORDER BY sort_order, id',
            [pid]);
        return {
          'display_currency': pr['display_currency'] ?? 'USD',
          'summary_notes': pr['summary_notes'] ?? '',
          'items': rawItems.map((r) {
            final pnid = (r['product_note_id'] as num?)?.toInt();
            return {
              'product_note_sync_uuid': pnid != null ? noteIdToUuid[pnid] : null,
              'name': r['name'] ?? '',
              'price': r['price'] ?? 0.0,
              'currency': r['currency'] ?? 'USD',
              'rating': r['rating'] ?? 0.0,
              'is_recommended': ((r['is_recommended'] as num?)?.toInt() ?? 0) != 0,
              'sort_order': r['sort_order'] ?? 0,
            };
          }).toList(),
          'rows': await db.rawQuery(
              'SELECT criterion, values_json, sort_order FROM comparison_rows WHERE comparison_id = ? ORDER BY sort_order, id',
              [pid]),
        };
      case 'environment':
        final pr = await one('environment_profiles');
        if (pr == null) return null;
        final lnid = (pr['location_note_id'] as num?)?.toInt();
        return {
          'env_kind': pr['env_kind'] ?? 'combined',
          'measured_at': pr['measured_at'] ?? '',
          'station_or_lab': pr['station_or_lab'] ?? '',
          'location_note_sync_uuid': lnid != null ? noteIdToUuid[lnid] : null,
          'weather_json': pr['weather_json'] ?? '{}',
          'water_json': pr['water_json'] ?? '{}',
          'soil_json': pr['soil_json'] ?? '{}',
          'custom_metrics_json': pr['custom_metrics_json'] ?? '[]',
          'notes': pr['notes'] ?? '',
        };
      case 'bio':
        final pr = await one('bio_profiles');
        if (pr == null) return null;
        final lnid = (pr['location_note_id'] as num?)?.toInt();
        final enid = (pr['env_note_id'] as num?)?.toInt();
        final pnid = (pr['procedure_note_id'] as num?)?.toInt();
        return {
          'experiment_code': pr['experiment_code'] ?? '',
          'replicate': pr['replicate'] ?? '',
          'species': pr['species'] ?? '',
          'stage': pr['stage'] ?? '',
          'measured_at': pr['measured_at'] ?? '',
          'template_name': pr['template_name'] ?? '',
          'location_note_sync_uuid': lnid != null ? noteIdToUuid[lnid] : null,
          'env_note_sync_uuid': enid != null ? noteIdToUuid[enid] : null,
          'procedure_note_sync_uuid': pnid != null ? noteIdToUuid[pnid] : null,
          'measurements_json': pr['measurements_json'] ?? '[]',
          'notes': pr['notes'] ?? '',
        };
      case 'engineering':
        final pr = await one('engineering_profiles');
        if (pr == null) return null;
        return {
          'scale_unit': pr['scale_unit'] ?? 'm',
          'pixels_per_unit': pr['pixels_per_unit'] ?? 40.0,
          'depth_or_height': pr['depth_or_height'] ?? 0.0,
          'shape_3d': pr['shape_3d'] ?? 'prism',
          'sketch_json': pr['sketch_json'] ?? '{}',
          'perimeter': pr['perimeter'] ?? 0.0,
          'area': pr['area'] ?? 0.0,
          'volume': pr['volume'] ?? 0.0,
          'notes': pr['notes'] ?? '',
        };
      default:
        return null;
    }
  }

  Future<Map<String, dynamic>> exportSnapshot() async {
    final db = await DatabaseHelper.instance.database;
    final dataDir = await DatabaseHelper.instance.dataDir;
    final devId = await DatabaseHelper.instance.getOrCreateDeviceId();

    final secRows = await db.query('forum_sections', orderBy: 'id ASC');
    final secIdToUuid = <int, String>{
      for (final r in secRows) (r['id'] as num).toInt(): (r['sync_uuid'] as String?) ?? '',
    };
    final sections = secRows.map((r) {
      final pid = (r['parent_id'] as num?)?.toInt();
      return {
        'sync_uuid': r['sync_uuid'],
        'parent_sync_uuid': pid != null ? secIdToUuid[pid] : null,
        'name': r['name'],
        'description': r['description'] ?? '',
        'accepts_notes': ((r['accepts_notes'] as num?)?.toInt() ?? 1) != 0,
        'icon': r['icon'] ?? '📁',
        'sort_order': (r['sort_order'] as num?)?.toInt() ?? 0,
        'is_mandatory': ((r['is_mandatory'] as num?)?.toInt() ?? 0) != 0,
        'created_at': _normalizeTs(r['created_at']),
        'updated_at': _normalizeTs(r['updated_at']),
      };
    }).toList();

    final noteRows = await db.query('notes', orderBy: 'id ASC');
    final noteIdToUuid = <int, String>{
      for (final r in noteRows) (r['id'] as num).toInt(): (r['sync_uuid'] as String?) ?? '',
    };
    final notes = <Map<String, dynamic>>[];
    for (final r in noteRows) {
      final nid = (r['id'] as num).toInt();
      final ntype = ((r['note_type'] as String?) ?? 'simple').trim().toLowerCase();
      final sid = (r['section_id'] as num?)?.toInt();
      notes.add({
        'sync_uuid': r['sync_uuid'],
        'section_sync_uuid': sid != null ? secIdToUuid[sid] : null,
        'note_type': ntype,
        'icon': r['icon'] ?? '📝',
        'body': r['body'] ?? '',
        'tags': r['tags'] ?? '',
        'is_pinned': ((r['is_pinned'] as num?)?.toInt() ?? 0) != 0,
        'created_at': _normalizeTs(r['created_at']),
        'updated_at': _normalizeTs(r['updated_at']),
        'profile': await _exportNoteProfile(db, nid, ntype, noteIdToUuid),
      });
    }

    final commentRows = await db.query('note_comments', orderBy: 'id ASC');
    final commentIdToUuid = <int, String>{
      for (final r in commentRows) (r['id'] as num).toInt(): (r['sync_uuid'] as String?) ?? '',
    };
    final comments = commentRows
        .where((r) => noteIdToUuid.containsKey((r['note_id'] as num).toInt()))
        .map((r) => {
              'sync_uuid': r['sync_uuid'],
              'note_sync_uuid': noteIdToUuid[(r['note_id'] as num).toInt()],
              'icon': r['icon'] ?? '💬',
              'body': r['body'] ?? '',
              'created_at': _normalizeTs(r['created_at']),
              'updated_at': _normalizeTs(r['updated_at']),
            })
        .toList();

    final imageRows = await db.query('note_images', orderBy: 'id ASC');
    final images = imageRows
        .where((r) => noteIdToUuid.containsKey((r['note_id'] as num).toInt()))
        .map((r) => {
              'sync_uuid': r['sync_uuid'],
              'note_sync_uuid': noteIdToUuid[(r['note_id'] as num).toInt()],
              'filename': r['filename'],
              'caption': r['caption'] ?? '',
              'people': r['people'] ?? '',
              'objects': r['objects'] ?? '',
              'actions': r['actions'] ?? '',
              'object_properties': r['object_properties'] ?? '',
              'sort_order': (r['sort_order'] as num?)?.toInt() ?? 0,
              'created_at': _normalizeTs(r['created_at']),
            })
        .toList();

    final audioRows = await db.query('audio_attachments', orderBy: 'id ASC');
    final audio = audioRows
        .where((r) => noteIdToUuid.containsKey((r['note_id'] as num).toInt()))
        .map((r) {
          final cid = (r['comment_id'] as num?)?.toInt();
          return {
            'sync_uuid': r['sync_uuid'],
            'note_sync_uuid': noteIdToUuid[(r['note_id'] as num).toInt()],
            'comment_sync_uuid': cid != null ? commentIdToUuid[cid] : null,
            'filename': r['filename'],
            'title': r['title'] ?? '',
            'icon': r['icon'] ?? '',
            'duration_ms': (r['duration_ms'] as num?)?.toInt() ?? 0,
            'created_at': _normalizeTs(r['created_at']),
          };
        })
        .toList();

    final linkRows = await db.query('compound_note_links', orderBy: 'id ASC');
    final links = linkRows
        .where((r) =>
            noteIdToUuid.containsKey((r['source_note_id'] as num).toInt()) &&
            noteIdToUuid.containsKey((r['target_note_id'] as num).toInt()))
        .map((r) => {
              'source_note_sync_uuid': noteIdToUuid[(r['source_note_id'] as num).toInt()],
              'target_note_sync_uuid': noteIdToUuid[(r['target_note_id'] as num).toInt()],
              'relation_label': r['relation_label'] ?? 'related',
              'created_at': _normalizeTs(r['created_at']),
            })
        .toList();

    final favRows = await db.query('favorite_lists', orderBy: 'id ASC');
    final favIdToUuid = <int, String>{
      for (final r in favRows) (r['id'] as num).toInt(): (r['sync_uuid'] as String?) ?? '',
    };
    final favLists = <Map<String, dynamic>>[];
    for (final r in favRows) {
      final lid = (r['id'] as num).toInt();
      final pid = (r['parent_id'] as num?)?.toInt();
      final itemRows = await db.query('favorite_list_items', where: 'list_id = ?', whereArgs: [lid]);
      favLists.add({
        'sync_uuid': r['sync_uuid'],
        'parent_sync_uuid': pid != null ? favIdToUuid[pid] : null,
        'node_kind': r['node_kind'] ?? 'page',
        'name': r['name'],
        'icon': r['icon'] ?? '📄',
        'description': r['description'] ?? '',
        'sort_order': (r['sort_order'] as num?)?.toInt() ?? 0,
        'created_at': _normalizeTs(r['created_at']),
        'updated_at': _normalizeTs(r['updated_at']),
        'items': itemRows
            .where((it) => noteIdToUuid.containsKey((it['note_id'] as num).toInt()))
            .map((it) => {
                  'note_sync_uuid': noteIdToUuid[(it['note_id'] as num).toInt()],
                  'sort_order': (it['sort_order'] as num?)?.toInt() ?? 0,
                  'created_at': _normalizeTs(it['created_at']),
                })
            .toList(),
      });
    }

    final currencyRates = (await db.query('currency_rates'))
        .map((r) => {
              'code': r['code'],
              'rate_to_usd': (r['rate_to_usd'] as num).toDouble(),
              'is_manual': ((r['is_manual'] as num?)?.toInt() ?? 0) != 0,
              'updated_at': _normalizeTs(r['updated_at']),
            })
        .toList();

    final bioTemplates = (await db.query('bio_templates'))
        .map((r) => {
              'sync_uuid': r['sync_uuid'],
              'name': r['name'],
              'domain': r['domain'] ?? 'research',
              'fields_json': r['fields_json'] ?? '[]',
              'created_at': _normalizeTs(r['created_at']),
            })
        .toList();

    final tombstones = (await db.query('sync_tombstones'))
        .map((r) => {
              'entity_table': r['entity_table'],
              'sync_uuid': r['sync_uuid'],
              'deleted_at': _normalizeTs(r['deleted_at']),
            })
        .toList();

    return {
      'protocol_version': protocolVersion,
      'device_id': devId,
      'device_name': 'Mobile (${Platform.operatingSystem})',
      'exported_at': _utcNowIso(),
      'forum_sections': sections,
      'notes': notes,
      'note_comments': comments,
      'note_images': images,
      'audio_attachments': audio,
      'compound_note_links': links,
      'favorite_lists': favLists,
      'currency_rates': currencyRates,
      'bio_templates': bioTemplates,
      'tombstones': tombstones,
      'media_manifest': await buildMediaManifest(dataDir),
    };
  }

  /// Export a self-contained JSON bundle for specific [noteIds] + referenced relative media paths.
  /// Used by WirelessShareService for selective Phone⇄Phone and Phone⇄Desktop sharing.
  Future<({Map<String, dynamic> bundle, List<String> mediaPaths})> exportSelectedNotesBundle(
    List<int> noteIds,
  ) async {
    final cleanIds = noteIds.where((e) => e > 0).toSet().toList()..sort();
    if (cleanIds.isEmpty) {
      throw ArgumentError('No notes selected to send.');
    }

    final db = await DatabaseHelper.instance.database;
    final dataDir = await DatabaseHelper.instance.dataDir;
    final devId = await DatabaseHelper.instance.getOrCreateDeviceId();

    final placeholders = List.filled(cleanIds.length, '?').join(',');
    final noteRows = await db.rawQuery(
      'SELECT * FROM notes WHERE id IN ($placeholders) ORDER BY id ASC',
      cleanIds,
    );
    if (noteRows.isEmpty) {
      throw StateError('Selected notes not found.');
    }

    final allSecRows = await db.query('forum_sections', orderBy: 'id ASC');
    final allSecs = <int, Map<String, Object?>>{
      for (final r in allSecRows) (r['id'] as num).toInt(): r,
    };
    final secIdToUuid = <int, String>{
      for (final e in allSecs.entries) e.key: (e.value['sync_uuid'] ?? '').toString(),
    };
    final neededSecIds = <int>{};
    for (final r in noteRows) {
      var sid = (r['section_id'] as num?)?.toInt();
      final seen = <int>{};
      while (sid != null && allSecs.containsKey(sid) && !seen.contains(sid)) {
        seen.add(sid);
        neededSecIds.add(sid);
        sid = (allSecs[sid]!['parent_id'] as num?)?.toInt();
      }
    }

    final sortedSecIds = neededSecIds.toList()..sort();
    final sections = sortedSecIds.map((sid) {
      final r = allSecs[sid]!;
      final pid = (r['parent_id'] as num?)?.toInt();
      return {
        'sync_uuid': r['sync_uuid'],
        'name': r['name'],
        'description': r['description'] ?? '',
        'parent_sync_uuid': pid != null ? secIdToUuid[pid] : null,
        'accepts_notes': ((r['accepts_notes'] as num?)?.toInt() ?? 1) != 0,
        'icon': r['icon'] ?? '📁',
        'sort_order': (r['sort_order'] as num?)?.toInt() ?? 0,
        'is_mandatory': ((r['is_mandatory'] as num?)?.toInt() ?? 0) != 0,
        'created_at': _normalizeTs(r['created_at']),
        'updated_at': _normalizeTs(r['updated_at']),
      };
    }).toList();

    final allNoteRows = await db.query('notes', columns: ['id', 'sync_uuid']);
    final noteIdToUuid = <int, String>{
      for (final r in allNoteRows) (r['id'] as num).toInt(): (r['sync_uuid'] ?? '').toString(),
    };

    final notes = <Map<String, dynamic>>[];
    for (final r in noteRows) {
      final nid = (r['id'] as num).toInt();
      final sid = (r['section_id'] as num?)?.toInt();
      final ntype = ((r['note_type'] as String?) ?? 'simple').trim().toLowerCase();
      notes.add({
        'sync_uuid': r['sync_uuid'],
        'section_sync_uuid': sid != null ? secIdToUuid[sid] : null,
        'note_type': ntype,
        'icon': r['icon'] ?? '📝',
        'body': r['body'] ?? '',
        'tags': r['tags'] ?? '',
        'is_pinned': ((r['is_pinned'] as num?)?.toInt() ?? 0) != 0,
        'created_at': _normalizeTs(r['created_at']),
        'updated_at': _normalizeTs(r['updated_at']),
        'profile': await _exportNoteProfile(db, nid, ntype, noteIdToUuid),
      });
    }

    final commentRows = await db.rawQuery(
      'SELECT * FROM note_comments WHERE note_id IN ($placeholders) ORDER BY id ASC',
      cleanIds,
    );
    final commentIdToUuid = <int, String>{
      for (final r in commentRows) (r['id'] as num).toInt(): (r['sync_uuid'] ?? '').toString(),
    };
    final comments = commentRows.map((r) => {
          'sync_uuid': r['sync_uuid'],
          'note_sync_uuid': noteIdToUuid[(r['note_id'] as num).toInt()],
          'icon': r['icon'] ?? '💬',
          'body': r['body'] ?? '',
          'created_at': _normalizeTs(r['created_at']),
          'updated_at': _normalizeTs(r['updated_at']),
        }).toList();

    final mediaPaths = <String>[];

    final imageRows = await db.rawQuery(
      'SELECT * FROM note_images WHERE note_id IN ($placeholders) ORDER BY id ASC',
      cleanIds,
    );
    final images = <Map<String, dynamic>>[];
    for (final r in imageRows) {
      final fn = ((r['filename'] as String?) ?? '').trim();
      if (fn.isNotEmpty && await File(p.join(dataDir.path, 'images', fn)).exists()) {
        final rel = 'images/$fn';
        if (!mediaPaths.contains(rel)) mediaPaths.add(rel);
      }
      images.add({
        'sync_uuid': r['sync_uuid'],
        'note_sync_uuid': noteIdToUuid[(r['note_id'] as num).toInt()],
        'filename': fn,
        'caption': r['caption'] ?? '',
        'people': r['people'] ?? '',
        'objects': r['objects'] ?? '',
        'actions': r['actions'] ?? '',
        'object_properties': r['object_properties'] ?? '',
        'sort_order': (r['sort_order'] as num?)?.toInt() ?? 0,
        'created_at': _normalizeTs(r['created_at']),
      });
    }

    final audioRows = await db.rawQuery(
      'SELECT * FROM audio_attachments WHERE note_id IN ($placeholders) ORDER BY id ASC',
      cleanIds,
    );
    final audio = <Map<String, dynamic>>[];
    for (final r in audioRows) {
      final fn = ((r['filename'] as String?) ?? '').trim();
      if (fn.isNotEmpty && await File(p.join(dataDir.path, 'audio', fn)).exists()) {
        final rel = 'audio/$fn';
        if (!mediaPaths.contains(rel)) mediaPaths.add(rel);
      }
      final cid = (r['comment_id'] as num?)?.toInt();
      audio.add({
        'sync_uuid': r['sync_uuid'],
        'note_sync_uuid': noteIdToUuid[(r['note_id'] as num).toInt()],
        'comment_sync_uuid': cid != null ? commentIdToUuid[cid] : null,
        'filename': fn,
        'title': r['title'] ?? '',
        'icon': r['icon'] ?? '',
        'duration_ms': (r['duration_ms'] as num?)?.toInt() ?? 0,
        'created_at': _normalizeTs(r['created_at']),
      });
    }

    final bundle = <String, dynamic>{
      'protocol_version': protocolVersion,
      'mode': 'selective_share',
      'device_id': devId,
      'device_name': 'Mobile (${Platform.operatingSystem})',
      'exported_at': _utcNowIso(),
      'forum_sections': sections,
      'notes': notes,
      'note_comments': comments,
      'note_images': images,
      'audio_attachments': audio,
      'compound_note_links': const [],
      'favorite_lists': const [],
      'currency_rates': const [],
      'bio_templates': const [],
      'tombstones': const [],
      'media_manifest': const <String, dynamic>{},
    };
    return (bundle: bundle, mediaPaths: mediaPaths);
  }

  Future<void> _replaceNoteProfile(
    Transaction txn,
    int noteId,
    String noteType,
    Map<String, dynamic>? profile,
    Map<String, int> noteUuidToId,
    String createdAt,
    String updatedAt,
  ) async {
    for (final tbl in const [
      'contact_profiles',
      'location_profiles',
      'bookmark_profiles',
      'citation_profiles',
      'procedure_profiles',
      'appointment_profiles',
      'meter_profiles',
      'product_profiles',
      'comparison_profiles',
      'environment_profiles',
      'bio_profiles',
      'engineering_profiles',
    ]) {
      await txn.delete(tbl, where: 'note_id = ?', whereArgs: [noteId]);
    }
    if (profile == null) return;

    switch (noteType) {
      case 'contact':
        final cid = await txn.insert('contact_profiles', {
          'note_id': noteId,
          'full_name': profile['full_name'] ?? '',
          'email': profile['email'] ?? '',
          'home_address': profile['home_address'] ?? '',
          'work_address': profile['work_address'] ?? '',
          'latitude': profile['latitude'],
          'longitude': profile['longitude'],
          'notes': profile['notes'] ?? '',
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        for (final ph in (profile['phones'] as List? ?? const [])) {
          await txn.insert('contact_phones', {
            'contact_id': cid,
            'label': ph['label'] ?? 'Mobile',
            'phone_number': ph['phone_number'] ?? '',
            'sort_order': (ph['sort_order'] as num?)?.toInt() ?? 0,
          });
        }
        for (final ws in (profile['websites'] as List? ?? const [])) {
          await txn.insert('contact_websites', {
            'contact_id': cid,
            'label': ws['label'] ?? 'Website',
            'url': ws['url'] ?? '',
            'sort_order': (ws['sort_order'] as num?)?.toInt() ?? 0,
          });
        }
        break;
      case 'location':
        final lid = await txn.insert('location_profiles', {
          'note_id': noteId,
          'geometry_type': profile['geometry_type'] ?? 'point',
          'address_text': profile['address_text'] ?? '',
          'contact_note_id': noteUuidToId[profile['contact_note_sync_uuid'] ?? ''],
          'address_slot': profile['address_slot'] ?? 'none',
          'notes': profile['notes'] ?? '',
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        for (final pt in (profile['points'] as List? ?? const [])) {
          await txn.insert('location_points', {
            'location_id': lid,
            'latitude': (pt['latitude'] as num).toDouble(),
            'longitude': (pt['longitude'] as num).toDouble(),
            'label': pt['label'] ?? '',
            'sort_order': (pt['sort_order'] as num?)?.toInt() ?? 0,
          });
        }
        break;
      case 'bookmark':
        await txn.insert('bookmark_profiles', {
          'note_id': noteId,
          'url': profile['url'] ?? '',
          'site_name': profile['site_name'] ?? '',
          'notes_summary': profile['notes_summary'] ?? '',
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        break;
      case 'citation':
        final cid = await txn.insert('citation_profiles', {
          'note_id': noteId,
          'quote_text': profile['quote_text'] ?? '',
          'source_kind': profile['source_kind'] ?? 'printed',
          'reference_name': profile['reference_name'] ?? '',
          'author': profile['author'] ?? '',
          'publication_year': profile['publication_year'] ?? '',
          'source_url': profile['source_url'] ?? '',
          'page_or_location': profile['page_or_location'] ?? '',
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        for (final d in (profile['custom_details'] as List? ?? const [])) {
          await txn.insert('citation_custom_details', {
            'citation_id': cid,
            'field_name': d['field_name'] ?? '',
            'field_value': d['field_value'] ?? '',
            'sort_order': (d['sort_order'] as num?)?.toInt() ?? 0,
          });
        }
        break;
      case 'procedure':
        final pid = await txn.insert('procedure_profiles', {
          'note_id': noteId,
          'domain': profile['domain'] ?? 'general',
          'default_splits': (profile['default_splits'] as num?)?.toInt() ?? 1,
          'summary_notes': profile['summary_notes'] ?? '',
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        for (final ing in (profile['ingredients'] as List? ?? const [])) {
          await txn.insert('procedure_ingredients', {
            'procedure_id': pid,
            'name': ing['name'] ?? '',
            'quantity': (ing['quantity'] as num?)?.toDouble() ?? 0.0,
            'unit': ing['unit'] ?? '',
            'split_parts': (ing['split_parts'] as num?)?.toInt() ?? 1,
            'notes': ing['notes'] ?? '',
            'sort_order': (ing['sort_order'] as num?)?.toInt() ?? 0,
          });
        }
        for (final st in (profile['steps'] as List? ?? const [])) {
          await txn.insert('procedure_steps', {
            'procedure_id': pid,
            'instruction': st['instruction'] ?? '',
            'duration_value': (st['duration_value'] as num?)?.toDouble() ?? 0.0,
            'duration_unit': st['duration_unit'] ?? 'minutes',
            'sort_order': (st['sort_order'] as num?)?.toInt() ?? 0,
          });
        }
        break;
      case 'appointment':
        await txn.insert('appointment_profiles', {
          'note_id': noteId,
          'linked_note_id': noteUuidToId[profile['linked_note_sync_uuid'] ?? ''],
          'start_at': profile['start_at'] ?? createdAt,
          'end_at': profile['end_at'] ?? createdAt,
          'is_all_day': (profile['is_all_day'] == true) ? 1 : 0,
          'location_text': profile['location_text'] ?? '',
          'status': profile['status'] ?? 'scheduled',
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        break;
      case 'meter':
        final mid = await txn.insert('meter_profiles', {
          'note_id': noteId,
          'meter_type': profile['meter_type'] ?? 'electricity',
          'meter_number': profile['meter_number'] ?? '',
          'unit': profile['unit'] ?? 'kWh',
          'unit_price': (profile['unit_price'] as num?)?.toDouble() ?? 0.0,
          'currency': profile['currency'] ?? 'EGP',
          'notes': profile['notes'] ?? '',
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        for (final rd in (profile['readings'] as List? ?? const [])) {
          await txn.insert('meter_readings', {
            'meter_id': mid,
            'reading_date': rd['reading_date'] ?? '',
            'value': (rd['value'] as num?)?.toDouble() ?? 0.0,
            'note': rd['note'] ?? '',
            'sort_order': (rd['sort_order'] as num?)?.toInt() ?? 0,
          });
        }
        break;
      case 'product':
        final pid = await txn.insert('product_profiles', {
          'note_id': noteId,
          'category': profile['category'] ?? '',
          'brand': profile['brand'] ?? '',
          'currency': profile['currency'] ?? 'EGP',
          'notes': profile['notes'] ?? '',
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        for (final pr in (profile['prices'] as List? ?? const [])) {
          await txn.insert('product_prices', {
            'product_id': pid,
            'store_name': pr['store_name'] ?? '',
            'price': (pr['price'] as num?)?.toDouble() ?? 0.0,
            'currency': pr['currency'] ?? 'EGP',
            'price_date': pr['price_date'] ?? '',
            'note': pr['note'] ?? '',
            'sort_order': (pr['sort_order'] as num?)?.toInt() ?? 0,
          });
        }
        for (final sp in (profile['specs'] as List? ?? const [])) {
          await txn.insert('product_specs', {
            'product_id': pid,
            'spec_name': sp['spec_name'] ?? '',
            'spec_value': sp['spec_value'] ?? '',
            'unit': sp['unit'] ?? '',
            'sort_order': (sp['sort_order'] as num?)?.toInt() ?? 0,
          });
        }
        break;
      case 'comparison':
        final cid = await txn.insert('comparison_profiles', {
          'note_id': noteId,
          'display_currency': profile['display_currency'] ?? 'USD',
          'summary_notes': profile['summary_notes'] ?? '',
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        for (final it in (profile['items'] as List? ?? const [])) {
          await txn.insert('comparison_items', {
            'comparison_id': cid,
            'product_note_id': noteUuidToId[it['product_note_sync_uuid'] ?? ''],
            'name': it['name'] ?? '',
            'price': (it['price'] as num?)?.toDouble() ?? 0.0,
            'currency': it['currency'] ?? 'USD',
            'rating': (it['rating'] as num?)?.toDouble() ?? 0.0,
            'is_recommended': (it['is_recommended'] == true) ? 1 : 0,
            'sort_order': (it['sort_order'] as num?)?.toInt() ?? 0,
          });
        }
        for (final rw in (profile['rows'] as List? ?? const [])) {
          await txn.insert('comparison_rows', {
            'comparison_id': cid,
            'criterion': rw['criterion'] ?? '',
            'values_json': rw['values_json'] ?? '[]',
            'sort_order': (rw['sort_order'] as num?)?.toInt() ?? 0,
          });
        }
        break;
      case 'environment':
        await txn.insert('environment_profiles', {
          'note_id': noteId,
          'env_kind': profile['env_kind'] ?? 'combined',
          'measured_at': profile['measured_at'] ?? '',
          'station_or_lab': profile['station_or_lab'] ?? '',
          'location_note_id': noteUuidToId[profile['location_note_sync_uuid'] ?? ''],
          'weather_json': profile['weather_json'] ?? '{}',
          'water_json': profile['water_json'] ?? '{}',
          'soil_json': profile['soil_json'] ?? '{}',
          'custom_metrics_json': profile['custom_metrics_json'] ?? '[]',
          'notes': profile['notes'] ?? '',
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        break;
      case 'bio':
        await txn.insert('bio_profiles', {
          'note_id': noteId,
          'experiment_code': profile['experiment_code'] ?? '',
          'replicate': profile['replicate'] ?? '',
          'species': profile['species'] ?? '',
          'stage': profile['stage'] ?? '',
          'measured_at': profile['measured_at'] ?? '',
          'template_name': profile['template_name'] ?? '',
          'location_note_id': noteUuidToId[profile['location_note_sync_uuid'] ?? ''],
          'env_note_id': noteUuidToId[profile['env_note_sync_uuid'] ?? ''],
          'procedure_note_id': noteUuidToId[profile['procedure_note_sync_uuid'] ?? ''],
          'measurements_json': profile['measurements_json'] ?? '[]',
          'notes': profile['notes'] ?? '',
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        break;
      case 'engineering':
        await txn.insert('engineering_profiles', {
          'note_id': noteId,
          'scale_unit': profile['scale_unit'] ?? 'm',
          'pixels_per_unit': (profile['pixels_per_unit'] as num?)?.toDouble() ?? 40.0,
          'depth_or_height': (profile['depth_or_height'] as num?)?.toDouble() ?? 0.0,
          'shape_3d': profile['shape_3d'] ?? 'prism',
          'sketch_json': profile['sketch_json'] ?? '{}',
          'perimeter': (profile['perimeter'] as num?)?.toDouble() ?? 0.0,
          'area': (profile['area'] as num?)?.toDouble() ?? 0.0,
          'volume': (profile['volume'] as num?)?.toDouble() ?? 0.0,
          'notes': profile['notes'] ?? '',
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        break;
    }
  }

  Future<SyncReportModel> mergeSnapshot(Map<String, dynamic> remote) async {
    if ((remote['protocol_version'] as num?)?.toInt() != protocolVersion) {
      throw FormatException('Unsupported sync protocol version: ${remote['protocol_version']}');
    }

    await DatabaseHelper.instance.createPreSyncBackup();
    final db = await DatabaseHelper.instance.database;

    int secAdded = 0, secUpdated = 0, notesAdded = 0, notesUpdated = 0, notesDeleted = 0;
    int commentsAdded = 0, imagesAdded = 0, audioAdded = 0;

    final peerId = (remote['device_id'] ?? '').toString();
    final peerName = (remote['device_name'] ?? '').toString();

    await db.transaction((txn) async {
      // 1. Tombstones
      final tombstones = <String, String>{};
      for (final r in await txn.query('sync_tombstones')) {
        tombstones['${r['entity_table']}:${r['sync_uuid']}'] = _normalizeTs(r['deleted_at']);
      }
      for (final tb in (remote['tombstones'] as List? ?? const [])) {
        final tbl = tb['entity_table'].toString();
        final suuid = tb['sync_uuid'].toString();
        final delAt = _normalizeTs(tb['deleted_at']);
        final key = '$tbl:$suuid';
        if (!tombstones.containsKey(key) || _tsIsNewer(delAt, tombstones[key])) {
          tombstones[key] = delAt;
          await txn.insert(
            'sync_tombstones',
            {'entity_table': tbl, 'sync_uuid': suuid, 'deleted_at': delAt},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      bool isTombstoned(String tbl, String suuid, String itemUpdatedAt) {
        final delAt = tombstones['$tbl:$suuid'];
        return delAt != null && !_tsIsNewer(itemUpdatedAt, delAt);
      }

      // 2. Forum sections
      final localSecs = <String, Map<String, Object?>>{};
      final secUuidToId = <String, int>{};
      for (final r in await txn.query('forum_sections', where: 'sync_uuid IS NOT NULL')) {
        final u = r['sync_uuid'] as String;
        localSecs[u] = r;
        secUuidToId[u] = (r['id'] as num).toInt();
      }
      final remoteSecs = (remote['forum_sections'] as List? ?? const []).cast<Map<String, dynamic>>();
      for (final sec in remoteSecs) {
        final suuid = sec['sync_uuid'].toString();
        final remUpd = _normalizeTs(sec['updated_at'] ?? sec['created_at']);
        if (isTombstoned('forum_sections', suuid, remUpd)) continue;
        final existing = localSecs[suuid];
        if (existing == null) {
          final id = await txn.insert('forum_sections', {
            'name': sec['name'] ?? '',
            'description': sec['description'] ?? '',
            'parent_id': null,
            'accepts_notes': (sec['accepts_notes'] == false) ? 0 : 1,
            'icon': sec['icon'] ?? '📁',
            'sort_order': (sec['sort_order'] as num?)?.toInt() ?? 0,
            'is_mandatory': (sec['is_mandatory'] == true) ? 1 : 0,
            'created_at': _normalizeTs(sec['created_at']).isNotEmpty ? _normalizeTs(sec['created_at']) : _utcNowIso(),
            'updated_at': remUpd.isNotEmpty ? remUpd : _utcNowIso(),
            'sync_uuid': suuid,
          });
          secUuidToId[suuid] = id;
          secAdded++;
        } else if (_tsIsNewer(remUpd, existing['updated_at'])) {
          await txn.update(
            'forum_sections',
            {
              'name': sec['name'] ?? '',
              'description': sec['description'] ?? '',
              'accepts_notes': (sec['accepts_notes'] == false) ? 0 : 1,
              'icon': sec['icon'] ?? '📁',
              'sort_order': (sec['sort_order'] as num?)?.toInt() ?? 0,
              'is_mandatory': (sec['is_mandatory'] == true) ? 1 : 0,
              'updated_at': remUpd,
            },
            where: 'id = ?',
            whereArgs: [existing['id']],
          );
          secUpdated++;
        }
      }
      for (final sec in remoteSecs) {
        final suuid = sec['sync_uuid'].toString();
        final id = secUuidToId[suuid];
        if (id == null) continue;
        final existing = localSecs[suuid];
        final remUpd = _normalizeTs(sec['updated_at'] ?? sec['created_at']);
        if (existing == null || _tsIsNewer(remUpd, existing['updated_at'])) {
          final pid = sec['parent_sync_uuid'] != null ? secUuidToId[sec['parent_sync_uuid']] : null;
          await txn.update('forum_sections', {'parent_id': pid}, where: 'id = ?', whereArgs: [id]);
        }
      }

      // 3. Notes (Pass 1: core rows)
      final localNotes = <String, Map<String, Object?>>{};
      final noteUuidToId = <String, int>{};
      for (final r in await txn.query('notes', where: 'sync_uuid IS NOT NULL')) {
        final u = r['sync_uuid'] as String;
        localNotes[u] = r;
        noteUuidToId[u] = (r['id'] as num).toInt();
      }
      final notesNeedingProfile = <(int, Map<String, dynamic>)>[];
      for (final n in (remote['notes'] as List? ?? const []).cast<Map<String, dynamic>>()) {
        final nuuid = n['sync_uuid'].toString();
        final remUpd = _normalizeTs(n['updated_at'] ?? n['created_at']);
        final remCre = _normalizeTs(n['created_at']).isNotEmpty
            ? _normalizeTs(n['created_at'])
            : (remUpd.isNotEmpty ? remUpd : _utcNowIso());
        if (isTombstoned('notes', nuuid, remUpd)) continue;
        final sid = n['section_sync_uuid'] != null ? secUuidToId[n['section_sync_uuid']] : null;
        final ntype = (n['note_type'] ?? 'simple').toString().trim().toLowerCase();
        final existing = localNotes[nuuid];
        if (existing == null) {
          final nid = await txn.insert('notes', {
            'section_id': sid,
            'note_type': ntype,
            'icon': n['icon'] ?? '📝',
            'body': n['body'] ?? '',
            'tags': n['tags'] ?? '',
            'is_pinned': (n['is_pinned'] == true) ? 1 : 0,
            'created_at': remCre,
            'updated_at': remUpd.isNotEmpty ? remUpd : remCre,
            'sync_uuid': nuuid,
          });
          noteUuidToId[nuuid] = nid;
          notesNeedingProfile.add((nid, n));
          notesAdded++;
        } else if (_tsIsNewer(remUpd, existing['updated_at'])) {
          final nid = (existing['id'] as num).toInt();
          await txn.update(
            'notes',
            {
              'section_id': sid,
              'note_type': ntype,
              'icon': n['icon'] ?? '📝',
              'body': n['body'] ?? '',
              'tags': n['tags'] ?? '',
              'is_pinned': (n['is_pinned'] == true) ? 1 : 0,
              'updated_at': remUpd,
            },
            where: 'id = ?',
            whereArgs: [nid],
          );
          notesNeedingProfile.add((nid, n));
          notesUpdated++;
        }
      }

      // Pass 2: specialized profiles
      for (final item in notesNeedingProfile) {
        final nid = item.$1;
        final n = item.$2;
        final ntype = (n['note_type'] ?? 'simple').toString().trim().toLowerCase();
        final remCre = _normalizeTs(n['created_at']).isNotEmpty ? _normalizeTs(n['created_at']) : _utcNowIso();
        final remUpd = _normalizeTs(n['updated_at']).isNotEmpty ? _normalizeTs(n['updated_at']) : remCre;
        final profile = n['profile'] is Map ? Map<String, dynamic>.from(n['profile'] as Map) : null;
        await _replaceNoteProfile(txn, nid, ntype, profile, noteUuidToId, remCre, remUpd);
      }

      // 4. Comments
      final localComments = <String, Map<String, Object?>>{};
      final commentUuidToId = <String, int>{};
      for (final r in await txn.query('note_comments', where: 'sync_uuid IS NOT NULL')) {
        final u = r['sync_uuid'] as String;
        localComments[u] = r;
        commentUuidToId[u] = (r['id'] as num).toInt();
      }
      for (final c in (remote['note_comments'] as List? ?? const []).cast<Map<String, dynamic>>()) {
        final cuuid = c['sync_uuid'].toString();
        final remUpd = _normalizeTs(c['updated_at'] ?? c['created_at']);
        if (isTombstoned('note_comments', cuuid, remUpd)) continue;
        final nid = noteUuidToId[c['note_sync_uuid'] ?? ''];
        if (nid == null) continue;
        final existing = localComments[cuuid];
        if (existing == null) {
          final id = await txn.insert('note_comments', {
            'note_id': nid,
            'icon': c['icon'] ?? '💬',
            'body': c['body'] ?? '',
            'created_at': _normalizeTs(c['created_at']).isNotEmpty ? _normalizeTs(c['created_at']) : _utcNowIso(),
            'updated_at': remUpd.isNotEmpty ? remUpd : _utcNowIso(),
            'sync_uuid': cuuid,
          });
          commentUuidToId[cuuid] = id;
          commentsAdded++;
        } else if (_tsIsNewer(remUpd, existing['updated_at'])) {
          await txn.update(
            'note_comments',
            {'icon': c['icon'] ?? '💬', 'body': c['body'] ?? '', 'updated_at': remUpd},
            where: 'id = ?',
            whereArgs: [existing['id']],
          );
        }
      }

      // 5. Images
      final localImgUuids = (await txn.query('note_images', columns: ['sync_uuid']))
          .map((r) => r['sync_uuid'] as String?)
          .whereType<String>()
          .toSet();
      for (final img in (remote['note_images'] as List? ?? const []).cast<Map<String, dynamic>>()) {
        final iuuid = img['sync_uuid'].toString();
        final remCre = _normalizeTs(img['created_at']);
        if (isTombstoned('note_images', iuuid, remCre) || localImgUuids.contains(iuuid)) continue;
        final nid = noteUuidToId[img['note_sync_uuid'] ?? ''];
        if (nid == null) continue;
        await txn.insert('note_images', {
          'note_id': nid,
          'filename': img['filename'] ?? '',
          'caption': img['caption'] ?? '',
          'people': img['people'] ?? '',
          'objects': img['objects'] ?? '',
          'actions': img['actions'] ?? '',
          'object_properties': img['object_properties'] ?? '',
          'sort_order': (img['sort_order'] as num?)?.toInt() ?? 0,
          'created_at': remCre.isNotEmpty ? remCre : _utcNowIso(),
          'sync_uuid': iuuid,
        });
        localImgUuids.add(iuuid);
        imagesAdded++;
      }

      // 6. Audio attachments
      final localAudUuids = (await txn.query('audio_attachments', columns: ['sync_uuid']))
          .map((r) => r['sync_uuid'] as String?)
          .whereType<String>()
          .toSet();
      for (final aud in (remote['audio_attachments'] as List? ?? const []).cast<Map<String, dynamic>>()) {
        final auuid = aud['sync_uuid'].toString();
        final remCre = _normalizeTs(aud['created_at']);
        if (isTombstoned('audio_attachments', auuid, remCre) || localAudUuids.contains(auuid)) continue;
        final nid = noteUuidToId[aud['note_sync_uuid'] ?? ''];
        if (nid == null) continue;
        final cid = aud['comment_sync_uuid'] != null ? commentUuidToId[aud['comment_sync_uuid']] : null;
        await txn.insert('audio_attachments', {
          'note_id': nid,
          'comment_id': cid,
          'filename': aud['filename'] ?? '',
          'title': aud['title'] ?? '',
          'icon': (aud['icon'] ?? '').toString(),
          'duration_ms': (aud['duration_ms'] as num?)?.toInt() ?? 0,
          'created_at': remCre.isNotEmpty ? remCre : _utcNowIso(),
          'sync_uuid': auuid,
        });
        localAudUuids.add(auuid);
        audioAdded++;
      }

      // 7. Favorite lists + items
      final localFavs = <String, Map<String, Object?>>{};
      final favUuidToId = <String, int>{};
      for (final r in await txn.query('favorite_lists', where: 'sync_uuid IS NOT NULL')) {
        final u = r['sync_uuid'] as String;
        localFavs[u] = r;
        favUuidToId[u] = (r['id'] as num).toInt();
      }
      final remoteFavs = (remote['favorite_lists'] as List? ?? const []).cast<Map<String, dynamic>>();
      for (final fl in remoteFavs) {
        final fuuid = fl['sync_uuid'].toString();
        final remUpd = _normalizeTs(fl['updated_at'] ?? fl['created_at']);
        if (isTombstoned('favorite_lists', fuuid, remUpd)) continue;
        final existing = localFavs[fuuid];
        if (existing == null) {
          final id = await txn.insert('favorite_lists', {
            'parent_id': null,
            'node_kind': fl['node_kind'] ?? 'page',
            'name': fl['name'] ?? '',
            'icon': fl['icon'] ?? '📄',
            'description': fl['description'] ?? '',
            'sort_order': (fl['sort_order'] as num?)?.toInt() ?? 0,
            'created_at': _normalizeTs(fl['created_at']).isNotEmpty ? _normalizeTs(fl['created_at']) : _utcNowIso(),
            'updated_at': remUpd.isNotEmpty ? remUpd : _utcNowIso(),
            'sync_uuid': fuuid,
          });
          favUuidToId[fuuid] = id;
        } else if (_tsIsNewer(remUpd, existing['updated_at'])) {
          await txn.update(
            'favorite_lists',
            {
              'node_kind': fl['node_kind'] ?? 'page',
              'name': fl['name'] ?? '',
              'icon': fl['icon'] ?? '📄',
              'description': fl['description'] ?? '',
              'sort_order': (fl['sort_order'] as num?)?.toInt() ?? 0,
              'updated_at': remUpd,
            },
            where: 'id = ?',
            whereArgs: [existing['id']],
          );
        }
      }
      for (final fl in remoteFavs) {
        final fuuid = fl['sync_uuid'].toString();
        final lid = favUuidToId[fuuid];
        if (lid == null) continue;
        final pid = fl['parent_sync_uuid'] != null ? favUuidToId[fl['parent_sync_uuid']] : null;
        await txn.update('favorite_lists', {'parent_id': pid}, where: 'id = ?', whereArgs: [lid]);
        for (final it in (fl['items'] as List? ?? const [])) {
          final nid = noteUuidToId[it['note_sync_uuid'] ?? ''];
          if (nid != null) {
            await txn.insert(
              'favorite_list_items',
              {
                'list_id': lid,
                'note_id': nid,
                'sort_order': (it['sort_order'] as num?)?.toInt() ?? 0,
                'created_at': _normalizeTs(it['created_at']).isNotEmpty ? _normalizeTs(it['created_at']) : _utcNowIso(),
              },
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
          }
        }
      }

      // 8. Currency rates & bio templates
      for (final cr in (remote['currency_rates'] as List? ?? const [])) {
        final code = cr['code'].toString();
        final remUpd = _normalizeTs(cr['updated_at']);
        final existing = await txn.query('currency_rates', where: 'code = ?', whereArgs: [code], limit: 1);
        if (existing.isEmpty || _tsIsNewer(remUpd, existing.first['updated_at'])) {
          await txn.insert(
            'currency_rates',
            {
              'code': code,
              'rate_to_usd': (cr['rate_to_usd'] as num).toDouble(),
              'is_manual': (cr['is_manual'] == true) ? 1 : 0,
              'updated_at': remUpd.isNotEmpty ? remUpd : _utcNowIso(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      // 9. Apply tombstones
      for (final entry in tombstones.entries) {
        final idx = entry.key.indexOf(':');
        final tbl = entry.key.substring(0, idx);
        final suuid = entry.key.substring(idx + 1);
        final delAt = entry.value;
        if (!DatabaseHelper.uuidTables.contains(tbl)) continue;
        final tsCol = (tbl == 'forum_sections' || tbl == 'notes' || tbl == 'note_comments' || tbl == 'favorite_lists')
            ? 'updated_at'
            : 'created_at';
        final rows = await txn.query(tbl, columns: ['id', tsCol], where: 'sync_uuid = ?', whereArgs: [suuid], limit: 1);
        if (rows.isNotEmpty && !_tsIsNewer(rows.first[tsCol], delAt)) {
          await txn.delete(tbl, where: 'id = ?', whereArgs: [rows.first['id']]);
          await txn.insert(
            'sync_tombstones',
            {'entity_table': tbl, 'sync_uuid': suuid, 'deleted_at': delAt},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          if (tbl == 'notes') notesDeleted++;
        }
      }

      // 10. Save sync_state
      final summaryReport = SyncReportModel(
        peerId: peerId,
        peerName: peerName,
        sectionsAdded: secAdded,
        sectionsUpdated: secUpdated,
        notesAdded: notesAdded,
        notesUpdated: notesUpdated,
        notesDeleted: notesDeleted,
        commentsAdded: commentsAdded,
        imagesAdded: imagesAdded,
        audioAdded: audioAdded,
      );
      if (peerId.isNotEmpty) {
        await txn.insert(
          'sync_state',
          {
            'peer_id': peerId,
            'peer_name': peerName,
            'last_sync_at': _utcNowIso(),
            'last_summary': jsonEncode(summaryReport.toJson()),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });

    final report = SyncReportModel(
      peerId: peerId,
      peerName: peerName,
      sectionsAdded: secAdded,
      sectionsUpdated: secUpdated,
      notesAdded: notesAdded,
      notesUpdated: notesUpdated,
      notesDeleted: notesDeleted,
      commentsAdded: commentsAdded,
      imagesAdded: imagesAdded,
      audioAdded: audioAdded,
    );
    _syncCompletedController.add(report);
    return report;
  }

  // ---------------------------------------------------------------------------
  // Transport 1: Loopback HTTP Server for Direct USB ADB Sync (`127.0.0.1:18765`)
  // ---------------------------------------------------------------------------

  Future<void> startUsbServer({int port = defaultPort}) async {
    if (_server != null) return;
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, port, shared: true);
    _log('USB Sync server listening on 127.0.0.1:$port');
    _server!.listen(_handleRequest, onError: (e) => _log('Server error: $e'));
  }

  Future<void> stopUsbServer() async {
    final s = _server;
    _server = null;
    if (s != null) {
      await s.close(force: true);
      _log('USB Sync server stopped');
    }
  }

  Future<void> _handleRequest(HttpRequest req) async {
    try {
      final path = req.uri.path;
      final dataDir = await DatabaseHelper.instance.dataDir;

      if (req.method == 'GET' && path == '/api/v1/info') {
        final devId = await DatabaseHelper.instance.getOrCreateDeviceId();
        final db = await DatabaseHelper.instance.database;
        final notesCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM notes')) ?? 0;
        _writeJson(req, {
          'protocol_version': protocolVersion,
          'sync_v2': true,
          'device_id': devId,
          'device_name': 'MOUSSAHAMDI Mobile (${Platform.operatingSystem})',
          'notes_count': notesCount,
        });
        return;
      }

      // ---------------- Protocol v2: Chunked Batch + Delta Sync ----------------

      if (req.method == 'GET' && path == '/api/v2/meta') {
        final peerId = req.uri.queryParameters['peer_id'] ?? '';
        _log('Desktop connected (Protocol v2)...');
        final meta = await _exportV2Meta(peerId);
        _writeJson(req, meta);
        return;
      }

      if (req.method == 'GET' && path == '/api/v2/chunk') {
        final tbl = req.uri.queryParameters['table'] ?? 'notes';
        final since = req.uri.queryParameters['since'] ?? '';
        final afterId = int.tryParse(req.uri.queryParameters['after_id'] ?? '0') ?? 0;
        final limit = int.tryParse(req.uri.queryParameters['limit'] ?? '2500') ?? 2500;
        final chunk = await _exportV2Chunk(tbl, since: since, afterId: afterId, limit: limit);
        _writeJson(req, chunk);
        return;
      }

      if (req.method == 'POST' && path == '/api/v2/merge-meta') {
        final body = await utf8.decoder.bind(req).join();
        final payload = jsonDecode(body) as Map<String, dynamic>;
        await _mergeV2Meta(payload);
        _writeJson(req, {'ok': true});
        return;
      }

      if (req.method == 'POST' && path == '/api/v2/merge-chunk') {
        final body = await utf8.decoder.bind(req).join();
        final payload = jsonDecode(body) as Map<String, dynamic>;
        final tbl = (payload['table'] ?? '').toString();
        final items = (payload['items'] as List? ?? const []).cast<Map<String, dynamic>>();
        final count = await _mergeV2Chunk(tbl, items);
        _writeJson(req, {'ok': true, 'processed': count});
        return;
      }

      if (req.method == 'POST' && path == '/api/v2/commit-sync') {
        final body = await utf8.decoder.bind(req).join();
        final payload = jsonDecode(body) as Map<String, dynamic>;
        final report = await _commitV2Sync(payload);
        _writeJson(req, {'ok': true, 'report': report.toJson()});
        return;
      }

      if (req.method == 'POST' && path == '/api/v2/replace-db') {
        final peerId = req.uri.queryParameters['peer_id'] ?? '';
        final peerName = req.uri.queryParameters['peer_name'] ?? 'Desktop';
        final syncAt = _normalizeTs(req.uri.queryParameters['sync_at']);
        final ownDeviceId = await DatabaseHelper.instance.getOrCreateDeviceId();
        await DatabaseHelper.instance.createPreSyncBackup();

        final incoming = File(p.join(dataDir.path, 'notebook.db.incoming'));
        final sink = incoming.openWrite();
        int totalBytes = 0;
        await for (final chunk in req) {
          sink.add(chunk);
          totalBytes += chunk.length;
        }
        await sink.close();

        await DatabaseHelper.instance.replaceDatabaseFile(incoming);
        final db = await DatabaseHelper.instance.database;
        // Preserve mobile's own device ID and record sync cursor for instant future Delta Syncs
        await db.insert(
          'app_settings',
          {'key': 'sync_device_id', 'value': ownDeviceId},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        final notesCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM notes')) ?? 0;
        final report = SyncReportModel(
          peerId: peerId,
          peerName: peerName,
          notesAdded: notesCount,
        );
        if (peerId.isNotEmpty) {
          await db.insert(
            'sync_state',
            {
              'peer_id': peerId,
              'peer_name': peerName,
              'last_sync_at': syncAt.isNotEmpty ? syncAt : _utcNowIso(),
              'last_summary': jsonEncode(report.toJson()),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        _log('Binary fast-seed complete (${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB, $notesCount notes)');
        _syncCompletedController.add(report);
        _writeJson(req, {'ok': true, 'notes_count': notesCount, 'bytes': totalBytes});
        return;
      }

      // ---------------- Protocol v1: Legacy Single-Shot Sync ----------------

      if (req.method == 'GET' && path == '/api/v1/snapshot') {
        _log('Desktop requested snapshot over USB...');
        final snap = await exportSnapshot();
        _writeJson(req, snap);
        _log('Sent ${(snap['notes'] as List).length} notes to Desktop');
        return;
      }

      if (req.method == 'POST' && path == '/api/v1/merge') {
        _log('Receiving merged snapshot from Desktop...');
        final body = await utf8.decoder.bind(req).join();
        final payload = jsonDecode(body) as Map<String, dynamic>;
        final report = await mergeSnapshot(payload);
        _log(
          'Merged from Desktop: +${report.notesAdded} notes, ~${report.notesUpdated} updated, -${report.notesDeleted} deleted',
        );
        _writeJson(req, {'ok': true, 'report': report.toJson()});
        return;
      }

      if (req.method == 'GET' && path == '/api/v1/media') {
        final rel = req.uri.queryParameters['path'] ?? '';
        final file = _safeMediaFile(dataDir, rel);
        if (!await file.exists()) {
          req.response.statusCode = HttpStatus.notFound;
          await req.response.close();
          return;
        }
        req.response.headers.contentType = ContentType.binary;
        await req.response.addStream(file.openRead());
        await req.response.close();
        _log('Sent media: $rel');
        return;
      }

      if (req.method == 'POST' && path == '/api/v1/media') {
        final rel = req.uri.queryParameters['path'] ?? '';
        final dest = _safeMediaFile(dataDir, rel);
        await dest.parent.create(recursive: true);
        final sink = dest.openWrite();
        await for (final chunk in req) {
          sink.add(chunk);
        }
        await sink.close();
        _writeJson(req, {'ok': true, 'path': rel});
        _log('Received media: $rel');
        return;
      }

      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    } catch (e) {
      _log('HTTP error: $e');
      try {
        req.response.statusCode = HttpStatus.internalServerError;
        req.response.write(jsonEncode({'error': e.toString()}));
        await req.response.close();
      } catch (_) {}
    }
  }

  void _writeJson(HttpRequest req, Map<String, dynamic> data) {
    req.response.headers.contentType = ContentType.json;
    req.response.write(jsonEncode(data));
    req.response.close();
  }

  // ---------------------------------------------------------------------------
  // Protocol v2 Helpers: Chunked Batch + Delta Sync (handles 200,000+ notes)
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> _exportV2Meta(String peerId) async {
    final db = await DatabaseHelper.instance.database;
    final dataDir = await DatabaseHelper.instance.dataDir;
    final devId = await DatabaseHelper.instance.getOrCreateDeviceId();

    String peerLastSyncAt = '';
    if (peerId.isNotEmpty) {
      final st = await db.query('sync_state', where: 'peer_id = ?', whereArgs: [peerId], limit: 1);
      if (st.isNotEmpty) {
        peerLastSyncAt = _normalizeTs(st.first['last_sync_at']);
      }
    }

    final secRows = await db.query('forum_sections', orderBy: 'id ASC');
    final secIdToUuid = <int, String>{
      for (final r in secRows) (r['id'] as num).toInt(): (r['sync_uuid'] as String?) ?? '',
    };
    final sections = secRows.map((r) {
      final pid = (r['parent_id'] as num?)?.toInt();
      return {
        'sync_uuid': r['sync_uuid'],
        'parent_sync_uuid': pid != null ? secIdToUuid[pid] : null,
        'name': r['name'],
        'description': r['description'] ?? '',
        'accepts_notes': ((r['accepts_notes'] as num?)?.toInt() ?? 1) != 0,
        'icon': r['icon'] ?? '📁',
        'sort_order': (r['sort_order'] as num?)?.toInt() ?? 0,
        'is_mandatory': ((r['is_mandatory'] as num?)?.toInt() ?? 0) != 0,
        'created_at': _normalizeTs(r['created_at']),
        'updated_at': _normalizeTs(r['updated_at']),
      };
    }).toList();

    final favRows = await db.query('favorite_lists', orderBy: 'id ASC');
    final favIdToUuid = <int, String>{
      for (final r in favRows) (r['id'] as num).toInt(): (r['sync_uuid'] as String?) ?? '',
    };
    final favLists = <Map<String, dynamic>>[];
    for (final r in favRows) {
      final lid = (r['id'] as num).toInt();
      final pid = (r['parent_id'] as num?)?.toInt();
      final itemRows = await db.rawQuery('''
        SELECT fi.sort_order, fi.created_at, n.sync_uuid AS note_sync_uuid
        FROM favorite_list_items fi
        JOIN notes n ON n.id = fi.note_id
        WHERE fi.list_id = ?
        ORDER BY fi.sort_order, fi.id
      ''', [lid]);
      favLists.add({
        'sync_uuid': r['sync_uuid'],
        'parent_sync_uuid': pid != null ? favIdToUuid[pid] : null,
        'node_kind': r['node_kind'] ?? 'page',
        'name': r['name'],
        'icon': r['icon'] ?? '📄',
        'description': r['description'] ?? '',
        'sort_order': (r['sort_order'] as num?)?.toInt() ?? 0,
        'created_at': _normalizeTs(r['created_at']),
        'updated_at': _normalizeTs(r['updated_at']),
        'items': itemRows
            .where((it) => it['note_sync_uuid'] != null)
            .map((it) => {
                  'note_sync_uuid': it['note_sync_uuid'],
                  'sort_order': (it['sort_order'] as num?)?.toInt() ?? 0,
                  'created_at': _normalizeTs(it['created_at']),
                })
            .toList(),
      });
    }

    final currencyRates = (await db.query('currency_rates'))
        .map((r) => {
              'code': r['code'],
              'rate_to_usd': (r['rate_to_usd'] as num).toDouble(),
              'is_manual': ((r['is_manual'] as num?)?.toInt() ?? 0) != 0,
              'updated_at': _normalizeTs(r['updated_at']),
            })
        .toList();

    final bioTemplates = (await db.query('bio_templates'))
        .map((r) => {
              'sync_uuid': r['sync_uuid'],
              'name': r['name'],
              'domain': r['domain'] ?? 'research',
              'fields_json': r['fields_json'] ?? '[]',
              'created_at': _normalizeTs(r['created_at']),
            })
        .toList();

    final tombstones = (await db.query('sync_tombstones'))
        .map((r) => {
              'entity_table': r['entity_table'],
              'sync_uuid': r['sync_uuid'],
              'deleted_at': _normalizeTs(r['deleted_at']),
            })
        .toList();

    final notesCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM notes')) ?? 0;

    return {
      'protocol_version': protocolVersion,
      'sync_v2': true,
      'device_id': devId,
      'device_name': 'Mobile (${Platform.operatingSystem})',
      'exported_at': _utcNowIso(),
      'peer_last_sync_at': peerLastSyncAt,
      'notes_count': notesCount,
      'forum_sections': sections,
      'favorite_lists': favLists,
      'currency_rates': currencyRates,
      'bio_templates': bioTemplates,
      'tombstones': tombstones,
      'media_manifest': await buildMediaManifest(dataDir),
    };
  }

  Future<Map<String, dynamic>> _exportV2Chunk(
    String table, {
    required String since,
    required int afterId,
    required int limit,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final hasSince = since.isNotEmpty;
    final sinceDt = hasSince ? _parseTs(since) : null;

    if (table == 'notes') {
      final secRows = await db.query('forum_sections', columns: ['id', 'sync_uuid']);
      final secIdToUuid = <int, String>{
        for (final r in secRows) (r['id'] as num).toInt(): (r['sync_uuid'] as String?) ?? '',
      };
      final rows = await db.rawQuery(
        'SELECT * FROM notes WHERE id > ? ORDER BY id ASC LIMIT ?',
        [afterId, limit],
      );
      final lastId = rows.isEmpty ? afterId : (rows.last['id'] as num).toInt();
      final items = <Map<String, dynamic>>[];
      Map<int, String>? noteIdToUuid;
      for (final r in rows) {
        final upd = _normalizeTs(r['updated_at'] ?? r['created_at']);
        if (sinceDt != null && !_parseTs(upd).isAfter(sinceDt)) continue;
        final ntype = ((r['note_type'] as String?) ?? 'simple').trim().toLowerCase();
        Map<String, dynamic>? profile;
        if (ntype != 'simple') {
          noteIdToUuid ??= {
            for (final nr in await db.query('notes', columns: ['id', 'sync_uuid']))
              (nr['id'] as num).toInt(): (nr['sync_uuid'] as String?) ?? '',
          };
          profile = await _exportNoteProfile(db, (r['id'] as num).toInt(), ntype, noteIdToUuid);
        }
        final sid = (r['section_id'] as num?)?.toInt();
        items.add({
          'sync_uuid': r['sync_uuid'],
          'section_sync_uuid': sid != null ? secIdToUuid[sid] : null,
          'note_type': ntype,
          'icon': r['icon'] ?? '📝',
          'body': r['body'] ?? '',
          'tags': r['tags'] ?? '',
          'is_pinned': ((r['is_pinned'] as num?)?.toInt() ?? 0) != 0,
          'created_at': _normalizeTs(r['created_at']),
          'updated_at': upd,
          'profile': profile,
        });
      }
      return {'items': items, 'has_more': rows.length == limit, 'last_id': lastId};
    }

    if (table == 'note_comments') {
      final rows = await db.rawQuery('''
        SELECT c.*, n.sync_uuid AS note_sync_uuid
        FROM note_comments c
        JOIN notes n ON n.id = c.note_id
        WHERE c.id > ? ORDER BY c.id ASC LIMIT ?
      ''', [afterId, limit]);
      final lastId = rows.isEmpty ? afterId : (rows.last['id'] as num).toInt();
      final items = <Map<String, dynamic>>[];
      for (final r in rows) {
        final upd = _normalizeTs(r['updated_at'] ?? r['created_at']);
        if (sinceDt != null && !_parseTs(upd).isAfter(sinceDt)) continue;
        items.add({
          'sync_uuid': r['sync_uuid'],
          'note_sync_uuid': r['note_sync_uuid'],
          'icon': r['icon'] ?? '💬',
          'body': r['body'] ?? '',
          'created_at': _normalizeTs(r['created_at']),
          'updated_at': upd,
        });
      }
      return {'items': items, 'has_more': rows.length == limit, 'last_id': lastId};
    }

    if (table == 'note_images') {
      final rows = await db.rawQuery('''
        SELECT i.*, n.sync_uuid AS note_sync_uuid
        FROM note_images i
        JOIN notes n ON n.id = i.note_id
        WHERE i.id > ? ORDER BY i.id ASC LIMIT ?
      ''', [afterId, limit]);
      final lastId = rows.isEmpty ? afterId : (rows.last['id'] as num).toInt();
      final items = <Map<String, dynamic>>[];
      for (final r in rows) {
        final cre = _normalizeTs(r['created_at']);
        if (sinceDt != null && !_parseTs(cre).isAfter(sinceDt)) continue;
        items.add({
          'sync_uuid': r['sync_uuid'],
          'note_sync_uuid': r['note_sync_uuid'],
          'filename': r['filename'],
          'caption': r['caption'] ?? '',
          'people': r['people'] ?? '',
          'objects': r['objects'] ?? '',
          'actions': r['actions'] ?? '',
          'object_properties': r['object_properties'] ?? '',
          'sort_order': (r['sort_order'] as num?)?.toInt() ?? 0,
          'created_at': cre,
        });
      }
      return {'items': items, 'has_more': rows.length == limit, 'last_id': lastId};
    }

    if (table == 'audio_attachments') {
      final rows = await db.rawQuery('''
        SELECT a.*, n.sync_uuid AS note_sync_uuid, c.sync_uuid AS comment_sync_uuid
        FROM audio_attachments a
        JOIN notes n ON n.id = a.note_id
        LEFT JOIN note_comments c ON c.id = a.comment_id
        WHERE a.id > ? ORDER BY a.id ASC LIMIT ?
      ''', [afterId, limit]);
      final lastId = rows.isEmpty ? afterId : (rows.last['id'] as num).toInt();
      final items = <Map<String, dynamic>>[];
      for (final r in rows) {
        final cre = _normalizeTs(r['created_at']);
        if (sinceDt != null && !_parseTs(cre).isAfter(sinceDt)) continue;
        items.add({
          'sync_uuid': r['sync_uuid'],
          'note_sync_uuid': r['note_sync_uuid'],
          'comment_sync_uuid': r['comment_sync_uuid'],
          'filename': r['filename'],
          'title': r['title'] ?? '',
          'icon': r['icon'] ?? '',
          'duration_ms': (r['duration_ms'] as num?)?.toInt() ?? 0,
          'created_at': cre,
        });
      }
      return {'items': items, 'has_more': rows.length == limit, 'last_id': lastId};
    }

    if (table == 'compound_note_links') {
      final rows = await db.rawQuery('''
        SELECT l.*, ns.sync_uuid AS src_uuid, nt.sync_uuid AS tgt_uuid
        FROM compound_note_links l
        JOIN notes ns ON ns.id = l.source_note_id
        JOIN notes nt ON nt.id = l.target_note_id
        WHERE l.id > ? ORDER BY l.id ASC LIMIT ?
      ''', [afterId, limit]);
      final lastId = rows.isEmpty ? afterId : (rows.last['id'] as num).toInt();
      final items = <Map<String, dynamic>>[];
      for (final r in rows) {
        final cre = _normalizeTs(r['created_at']);
        if (sinceDt != null && !_parseTs(cre).isAfter(sinceDt)) continue;
        items.add({
          'source_note_sync_uuid': r['src_uuid'],
          'target_note_sync_uuid': r['tgt_uuid'],
          'relation_label': r['relation_label'] ?? 'related',
          'created_at': cre,
        });
      }
      return {'items': items, 'has_more': rows.length == limit, 'last_id': lastId};
    }

    return {'items': const [], 'has_more': false, 'last_id': afterId};
  }

  /// Helper: fetch map of `sync_uuid -> row` for ONLY the given UUIDs (chunked by 450 to stay under SQLite 999 var limit).
  Future<Map<String, Map<String, Object?>>> _lookupByUuids(
    Transaction txn,
    String table,
    Iterable<String> uuids, {
    List<String> columns = const ['id', 'sync_uuid', 'updated_at'],
  }) async {
    final list = uuids.where((u) => u.isNotEmpty).toSet().toList();
    final out = <String, Map<String, Object?>>{};
    for (int i = 0; i < list.length; i += 450) {
      final sub = list.sublist(i, i + 450 > list.length ? list.length : i + 450);
      final placeholders = List.filled(sub.length, '?').join(',');
      final rows = await txn.rawQuery(
        'SELECT ${columns.join(',')} FROM $table WHERE sync_uuid IN ($placeholders)',
        sub,
      );
      for (final r in rows) {
        final u = r['sync_uuid'] as String?;
        if (u != null) out[u] = r;
      }
    }
    return out;
  }

  Future<void> _mergeV2Meta(Map<String, dynamic> meta) async {
    await DatabaseHelper.instance.createPreSyncBackup();
    final db = await DatabaseHelper.instance.database;

    _v2SecAdded = 0;
    _v2SecUpdated = 0;
    _v2NotesAdded = 0;
    _v2NotesUpdated = 0;
    _v2CommentsAdded = 0;
    _v2ImagesAdded = 0;
    _v2AudioAdded = 0;
    _v2SecUuidToId = {};
    _v2Tombstones = {};

    await db.transaction((txn) async {
      for (final r in await txn.query('sync_tombstones')) {
        _v2Tombstones['${r['entity_table']}:${r['sync_uuid']}'] = _normalizeTs(r['deleted_at']);
      }
      for (final tb in (meta['tombstones'] as List? ?? const [])) {
        final key = '${tb['entity_table']}:${tb['sync_uuid']}';
        final delAt = _normalizeTs(tb['deleted_at']);
        if (!_v2Tombstones.containsKey(key) || _tsIsNewer(delAt, _v2Tombstones[key])) {
          _v2Tombstones[key] = delAt;
          await txn.insert(
            'sync_tombstones',
            {'entity_table': tb['entity_table'].toString(), 'sync_uuid': tb['sync_uuid'].toString(), 'deleted_at': delAt},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      final localSecs = <String, Map<String, Object?>>{};
      for (final r in await txn.query('forum_sections', where: 'sync_uuid IS NOT NULL')) {
        final u = r['sync_uuid'] as String;
        localSecs[u] = r;
        _v2SecUuidToId[u] = (r['id'] as num).toInt();
      }
      final remoteSecs = (meta['forum_sections'] as List? ?? const []).cast<Map<String, dynamic>>();
      for (final sec in remoteSecs) {
        final suuid = sec['sync_uuid'].toString();
        final remUpd = _normalizeTs(sec['updated_at'] ?? sec['created_at']);
        final delAt = _v2Tombstones['forum_sections:$suuid'];
        if (delAt != null && !_tsIsNewer(remUpd, delAt)) continue;
        final existing = localSecs[suuid];
        if (existing == null) {
          final id = await txn.insert('forum_sections', {
            'name': sec['name'] ?? '',
            'description': sec['description'] ?? '',
            'parent_id': null,
            'accepts_notes': (sec['accepts_notes'] == false) ? 0 : 1,
            'icon': sec['icon'] ?? '📁',
            'sort_order': (sec['sort_order'] as num?)?.toInt() ?? 0,
            'is_mandatory': (sec['is_mandatory'] == true) ? 1 : 0,
            'created_at': _normalizeTs(sec['created_at']).isNotEmpty ? _normalizeTs(sec['created_at']) : _utcNowIso(),
            'updated_at': remUpd.isNotEmpty ? remUpd : _utcNowIso(),
            'sync_uuid': suuid,
          });
          _v2SecUuidToId[suuid] = id;
          _v2SecAdded++;
        } else if (_tsIsNewer(remUpd, existing['updated_at'])) {
          await txn.update(
            'forum_sections',
            {
              'name': sec['name'] ?? '',
              'description': sec['description'] ?? '',
              'accepts_notes': (sec['accepts_notes'] == false) ? 0 : 1,
              'icon': sec['icon'] ?? '📁',
              'sort_order': (sec['sort_order'] as num?)?.toInt() ?? 0,
              'is_mandatory': (sec['is_mandatory'] == true) ? 1 : 0,
              'updated_at': remUpd,
            },
            where: 'id = ?',
            whereArgs: [existing['id']],
          );
          _v2SecUpdated++;
        }
      }
      for (final sec in remoteSecs) {
        final suuid = sec['sync_uuid'].toString();
        final id = _v2SecUuidToId[suuid];
        if (id == null) continue;
        final existing = localSecs[suuid];
        final remUpd = _normalizeTs(sec['updated_at'] ?? sec['created_at']);
        if (existing == null || _tsIsNewer(remUpd, existing['updated_at'])) {
          final pid = sec['parent_sync_uuid'] != null ? _v2SecUuidToId[sec['parent_sync_uuid']] : null;
          await txn.update('forum_sections', {'parent_id': pid}, where: 'id = ?', whereArgs: [id]);
        }
      }

      for (final cr in (meta['currency_rates'] as List? ?? const [])) {
        final code = cr['code'].toString();
        final remUpd = _normalizeTs(cr['updated_at']);
        final existing = await txn.query('currency_rates', where: 'code = ?', whereArgs: [code], limit: 1);
        if (existing.isEmpty || _tsIsNewer(remUpd, existing.first['updated_at'])) {
          await txn.insert(
            'currency_rates',
            {
              'code': code,
              'rate_to_usd': (cr['rate_to_usd'] as num).toDouble(),
              'is_manual': (cr['is_manual'] == true) ? 1 : 0,
              'updated_at': remUpd.isNotEmpty ? remUpd : _utcNowIso(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    });
    _log('v2 meta merged: +$_v2SecAdded sections');
  }

  Future<int> _mergeV2Chunk(String table, List<Map<String, dynamic>> items) async {
    if (items.isEmpty) return 0;
    final db = await DatabaseHelper.instance.database;

    await db.transaction((txn) async {
      if (table == 'notes') {
        final existingMap = await _lookupByUuids(
          txn,
          'notes',
          items.map((e) => (e['sync_uuid'] ?? '').toString()),
        );
        final batch = txn.batch();
        final profileItems = <Map<String, dynamic>>[];

        for (final n in items) {
          final nuuid = (n['sync_uuid'] ?? '').toString();
          if (nuuid.isEmpty) continue;
          final remUpd = _normalizeTs(n['updated_at'] ?? n['created_at']);
          final remCre = _normalizeTs(n['created_at']).isNotEmpty
              ? _normalizeTs(n['created_at'])
              : (remUpd.isNotEmpty ? remUpd : _utcNowIso());
          final delAt = _v2Tombstones['notes:$nuuid'];
          if (delAt != null && !_tsIsNewer(remUpd, delAt)) continue;

          final sid = n['section_sync_uuid'] != null ? _v2SecUuidToId[n['section_sync_uuid']] : null;
          final ntype = (n['note_type'] ?? 'simple').toString().trim().toLowerCase();
          final existing = existingMap[nuuid];
          if (existing == null) {
            batch.insert('notes', {
              'section_id': sid,
              'note_type': ntype,
              'icon': n['icon'] ?? '📝',
              'body': n['body'] ?? '',
              'tags': n['tags'] ?? '',
              'is_pinned': (n['is_pinned'] == true) ? 1 : 0,
              'created_at': remCre,
              'updated_at': remUpd.isNotEmpty ? remUpd : remCre,
              'sync_uuid': nuuid,
            });
            _v2NotesAdded++;
            if (n['profile'] is Map) profileItems.add(n);
          } else if (_tsIsNewer(remUpd, existing['updated_at'])) {
            batch.update(
              'notes',
              {
                'section_id': sid,
                'note_type': ntype,
                'icon': n['icon'] ?? '📝',
                'body': n['body'] ?? '',
                'tags': n['tags'] ?? '',
                'is_pinned': (n['is_pinned'] == true) ? 1 : 0,
                'updated_at': remUpd,
              },
              where: 'id = ?',
              whereArgs: [existing['id']],
            );
            _v2NotesUpdated++;
            if (ntype != 'simple' || n['profile'] is Map) profileItems.add(n);
          }
        }
        await batch.commit(noResult: true);

        if (profileItems.isNotEmpty) {
          final neededUuids = <String>{};
          for (final n in profileItems) {
            neededUuids.add((n['sync_uuid'] ?? '').toString());
            final pr = n['profile'] is Map ? n['profile'] as Map : const {};
            for (final fk in const [
              'contact_note_sync_uuid',
              'linked_note_sync_uuid',
              'location_note_sync_uuid',
              'env_note_sync_uuid',
              'procedure_note_sync_uuid',
            ]) {
              if (pr[fk] != null) neededUuids.add(pr[fk].toString());
            }
          }
          final mapped = await _lookupByUuids(txn, 'notes', neededUuids, columns: ['id', 'sync_uuid']);
          final noteUuidToId = <String, int>{
            for (final e in mapped.entries) e.key: (e.value['id'] as num).toInt(),
          };
          for (final n in profileItems) {
            final nid = noteUuidToId[(n['sync_uuid'] ?? '').toString()];
            if (nid == null) continue;
            final ntype = (n['note_type'] ?? 'simple').toString().trim().toLowerCase();
            final remCre = _normalizeTs(n['created_at']).isNotEmpty ? _normalizeTs(n['created_at']) : _utcNowIso();
            final remUpd = _normalizeTs(n['updated_at']).isNotEmpty ? _normalizeTs(n['updated_at']) : remCre;
            final profile = n['profile'] is Map ? Map<String, dynamic>.from(n['profile'] as Map) : null;
            await _replaceNoteProfile(txn, nid, ntype, profile, noteUuidToId, remCre, remUpd);
          }
        }
        _log('v2 notes batch merged: +$_v2NotesAdded total added');
        return;
      }

      if (table == 'note_comments') {
        final existingMap = await _lookupByUuids(
          txn,
          'note_comments',
          items.map((e) => (e['sync_uuid'] ?? '').toString()),
        );
        final parentMap = await _lookupByUuids(
          txn,
          'notes',
          items.map((e) => (e['note_sync_uuid'] ?? '').toString()),
          columns: ['id', 'sync_uuid'],
        );
        final batch = txn.batch();
        for (final c in items) {
          final cuuid = (c['sync_uuid'] ?? '').toString();
          final remUpd = _normalizeTs(c['updated_at'] ?? c['created_at']);
          final delAt = _v2Tombstones['note_comments:$cuuid'];
          if (delAt != null && !_tsIsNewer(remUpd, delAt)) continue;
          final parentRow = parentMap[(c['note_sync_uuid'] ?? '').toString()];
          if (parentRow == null) continue;
          final nid = (parentRow['id'] as num).toInt();
          final existing = existingMap[cuuid];
          if (existing == null) {
            batch.insert('note_comments', {
              'note_id': nid,
              'icon': c['icon'] ?? '💬',
              'body': c['body'] ?? '',
              'created_at': _normalizeTs(c['created_at']).isNotEmpty ? _normalizeTs(c['created_at']) : _utcNowIso(),
              'updated_at': remUpd.isNotEmpty ? remUpd : _utcNowIso(),
              'sync_uuid': cuuid,
            });
            _v2CommentsAdded++;
          } else if (_tsIsNewer(remUpd, existing['updated_at'])) {
            batch.update(
              'note_comments',
              {'icon': c['icon'] ?? '💬', 'body': c['body'] ?? '', 'updated_at': remUpd},
              where: 'id = ?',
              whereArgs: [existing['id']],
            );
          }
        }
        await batch.commit(noResult: true);
        _log('v2 comments batch merged: +$_v2CommentsAdded total added');
        return;
      }

      if (table == 'note_images') {
        final existingMap = await _lookupByUuids(
          txn,
          'note_images',
          items.map((e) => (e['sync_uuid'] ?? '').toString()),
          columns: ['id', 'sync_uuid'],
        );
        final parentMap = await _lookupByUuids(
          txn,
          'notes',
          items.map((e) => (e['note_sync_uuid'] ?? '').toString()),
          columns: ['id', 'sync_uuid'],
        );
        final batch = txn.batch();
        for (final img in items) {
          final iuuid = (img['sync_uuid'] ?? '').toString();
          if (existingMap.containsKey(iuuid)) continue;
          final remCre = _normalizeTs(img['created_at']);
          final delAt = _v2Tombstones['note_images:$iuuid'];
          if (delAt != null && !_tsIsNewer(remCre, delAt)) continue;
          final parentRow = parentMap[(img['note_sync_uuid'] ?? '').toString()];
          if (parentRow == null) continue;
          batch.insert('note_images', {
            'note_id': (parentRow['id'] as num).toInt(),
            'filename': img['filename'] ?? '',
            'caption': img['caption'] ?? '',
            'people': img['people'] ?? '',
            'objects': img['objects'] ?? '',
            'actions': img['actions'] ?? '',
            'object_properties': img['object_properties'] ?? '',
            'sort_order': (img['sort_order'] as num?)?.toInt() ?? 0,
            'created_at': remCre.isNotEmpty ? remCre : _utcNowIso(),
            'sync_uuid': iuuid,
          });
          _v2ImagesAdded++;
        }
        await batch.commit(noResult: true);
        return;
      }

      if (table == 'audio_attachments') {
        final existingMap = await _lookupByUuids(
          txn,
          'audio_attachments',
          items.map((e) => (e['sync_uuid'] ?? '').toString()),
          columns: ['id', 'sync_uuid'],
        );
        final parentMap = await _lookupByUuids(
          txn,
          'notes',
          items.map((e) => (e['note_sync_uuid'] ?? '').toString()),
          columns: ['id', 'sync_uuid'],
        );
        final commentMap = await _lookupByUuids(
          txn,
          'note_comments',
          items.map((e) => (e['comment_sync_uuid'] ?? '').toString()),
          columns: ['id', 'sync_uuid'],
        );
        final batch = txn.batch();
        for (final aud in items) {
          final auuid = (aud['sync_uuid'] ?? '').toString();
          if (existingMap.containsKey(auuid)) continue;
          final remCre = _normalizeTs(aud['created_at']);
          final delAt = _v2Tombstones['audio_attachments:$auuid'];
          if (delAt != null && !_tsIsNewer(remCre, delAt)) continue;
          final parentRow = parentMap[(aud['note_sync_uuid'] ?? '').toString()];
          if (parentRow == null) continue;
          final commentRow = commentMap[(aud['comment_sync_uuid'] ?? '').toString()];
          batch.insert('audio_attachments', {
            'note_id': (parentRow['id'] as num).toInt(),
            'comment_id': commentRow != null ? (commentRow['id'] as num).toInt() : null,
            'filename': aud['filename'] ?? '',
            'title': aud['title'] ?? '',
            'icon': (aud['icon'] ?? '').toString(),
            'duration_ms': (aud['duration_ms'] as num?)?.toInt() ?? 0,
            'created_at': remCre.isNotEmpty ? remCre : _utcNowIso(),
            'sync_uuid': auuid,
          });
          _v2AudioAdded++;
        }
        await batch.commit(noResult: true);
        return;
      }

      if (table == 'compound_note_links') {
        final allUuids = <String>{
          for (final l in items) (l['source_note_sync_uuid'] ?? '').toString(),
          for (final l in items) (l['target_note_sync_uuid'] ?? '').toString(),
        };
        final noteMap = await _lookupByUuids(txn, 'notes', allUuids, columns: ['id', 'sync_uuid']);
        final existingLinks = (await txn.query('compound_note_links',
                columns: ['source_note_id', 'target_note_id', 'relation_label']))
            .map((r) => '${r['source_note_id']}:${r['target_note_id']}:${r['relation_label']}')
            .toSet();
        final batch = txn.batch();
        for (final lk in items) {
          final src = noteMap[(lk['source_note_sync_uuid'] ?? '').toString()];
          final tgt = noteMap[(lk['target_note_sync_uuid'] ?? '').toString()];
          if (src == null || tgt == null) continue;
          final rel = (lk['relation_label'] ?? 'related').toString();
          final key = '${src['id']}:${tgt['id']}:$rel';
          if (existingLinks.contains(key)) continue;
          batch.insert('compound_note_links', {
            'source_note_id': (src['id'] as num).toInt(),
            'target_note_id': (tgt['id'] as num).toInt(),
            'relation_label': rel,
            'created_at': _normalizeTs(lk['created_at']).isNotEmpty ? _normalizeTs(lk['created_at']) : _utcNowIso(),
          });
          existingLinks.add(key);
        }
        await batch.commit(noResult: true);
      }
    });

    return items.length;
  }

  Future<SyncReportModel> _commitV2Sync(Map<String, dynamic> payload) async {
    final db = await DatabaseHelper.instance.database;
    final peerId = (payload['peer_id'] ?? '').toString();
    final peerName = (payload['peer_name'] ?? '').toString();
    final syncAt = _normalizeTs(payload['sync_at']).isNotEmpty ? _normalizeTs(payload['sync_at']) : _utcNowIso();
    int notesDeleted = 0;

    await db.transaction((txn) async {
      // Merge favorite lists & items (notes are now present!)
      final remoteFavs = (payload['favorite_lists'] as List? ?? const []).cast<Map<String, dynamic>>();
      if (remoteFavs.isNotEmpty) {
        final localFavs = <String, Map<String, Object?>>{};
        final favUuidToId = <String, int>{};
        for (final r in await txn.query('favorite_lists', where: 'sync_uuid IS NOT NULL')) {
          final u = r['sync_uuid'] as String;
          localFavs[u] = r;
          favUuidToId[u] = (r['id'] as num).toInt();
        }
        for (final fl in remoteFavs) {
          final fuuid = fl['sync_uuid'].toString();
          final remUpd = _normalizeTs(fl['updated_at'] ?? fl['created_at']);
          final existing = localFavs[fuuid];
          if (existing == null) {
            final id = await txn.insert('favorite_lists', {
              'parent_id': null,
              'node_kind': fl['node_kind'] ?? 'page',
              'name': fl['name'] ?? '',
              'icon': fl['icon'] ?? '📄',
              'description': fl['description'] ?? '',
              'sort_order': (fl['sort_order'] as num?)?.toInt() ?? 0,
              'created_at': _normalizeTs(fl['created_at']).isNotEmpty ? _normalizeTs(fl['created_at']) : _utcNowIso(),
              'updated_at': remUpd.isNotEmpty ? remUpd : _utcNowIso(),
              'sync_uuid': fuuid,
            });
            favUuidToId[fuuid] = id;
          } else if (_tsIsNewer(remUpd, existing['updated_at'])) {
            await txn.update(
              'favorite_lists',
              {
                'node_kind': fl['node_kind'] ?? 'page',
                'name': fl['name'] ?? '',
                'icon': fl['icon'] ?? '📄',
                'description': fl['description'] ?? '',
                'sort_order': (fl['sort_order'] as num?)?.toInt() ?? 0,
                'updated_at': remUpd,
              },
              where: 'id = ?',
              whereArgs: [existing['id']],
            );
          }
        }
        final favNoteUuids = <String>{
          for (final fl in remoteFavs)
            for (final it in (fl['items'] as List? ?? const [])) (it['note_sync_uuid'] ?? '').toString(),
        };
        final noteMap = await _lookupByUuids(txn, 'notes', favNoteUuids, columns: ['id', 'sync_uuid']);
        for (final fl in remoteFavs) {
          final lid = favUuidToId[fl['sync_uuid'].toString()];
          if (lid == null) continue;
          final pid = fl['parent_sync_uuid'] != null ? favUuidToId[fl['parent_sync_uuid']] : null;
          await txn.update('favorite_lists', {'parent_id': pid}, where: 'id = ?', whereArgs: [lid]);
          for (final it in (fl['items'] as List? ?? const [])) {
            final nrow = noteMap[(it['note_sync_uuid'] ?? '').toString()];
            if (nrow != null) {
              await txn.insert(
                'favorite_list_items',
                {
                  'list_id': lid,
                  'note_id': (nrow['id'] as num).toInt(),
                  'sort_order': (it['sort_order'] as num?)?.toInt() ?? 0,
                  'created_at': _normalizeTs(it['created_at']).isNotEmpty ? _normalizeTs(it['created_at']) : _utcNowIso(),
                },
                conflictAlgorithm: ConflictAlgorithm.ignore,
              );
            }
          }
        }
      }

      // Apply tombstones
      for (final entry in _v2Tombstones.entries) {
        final idx = entry.key.indexOf(':');
        final tbl = entry.key.substring(0, idx);
        final suuid = entry.key.substring(idx + 1);
        final delAt = entry.value;
        if (!DatabaseHelper.uuidTables.contains(tbl)) continue;
        final tsCol = (tbl == 'forum_sections' || tbl == 'notes' || tbl == 'note_comments' || tbl == 'favorite_lists')
            ? 'updated_at'
            : 'created_at';
        final rows = await txn.query(tbl, columns: ['id', tsCol], where: 'sync_uuid = ?', whereArgs: [suuid], limit: 1);
        if (rows.isNotEmpty && !_tsIsNewer(rows.first[tsCol], delAt)) {
          await txn.delete(tbl, where: 'id = ?', whereArgs: [rows.first['id']]);
          await txn.insert(
            'sync_tombstones',
            {'entity_table': tbl, 'sync_uuid': suuid, 'deleted_at': delAt},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          if (tbl == 'notes') notesDeleted++;
        }
      }

      final report = SyncReportModel(
        peerId: peerId,
        peerName: peerName,
        sectionsAdded: _v2SecAdded,
        sectionsUpdated: _v2SecUpdated,
        notesAdded: _v2NotesAdded,
        notesUpdated: _v2NotesUpdated,
        notesDeleted: notesDeleted,
        commentsAdded: _v2CommentsAdded,
        imagesAdded: _v2ImagesAdded,
        audioAdded: _v2AudioAdded,
      );
      if (peerId.isNotEmpty) {
        await txn.insert(
          'sync_state',
          {
            'peer_id': peerId,
            'peer_name': peerName,
            'last_sync_at': syncAt,
            'last_summary': jsonEncode(report.toJson()),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });

    final finalReport = SyncReportModel(
      peerId: peerId,
      peerName: peerName,
      sectionsAdded: _v2SecAdded,
      sectionsUpdated: _v2SecUpdated,
      notesAdded: _v2NotesAdded,
      notesUpdated: _v2NotesUpdated,
      notesDeleted: notesDeleted,
      commentsAdded: _v2CommentsAdded,
      imagesAdded: _v2ImagesAdded,
      audioAdded: _v2AudioAdded,
    );
    _log('Protocol v2 sync committed: +${finalReport.notesAdded} notes, +${finalReport.commentsAdded} comments');
    _syncCompletedController.add(finalReport);
    return finalReport;
  }

  // ---------------------------------------------------------------------------
  // Transport 2: Shared USB / MTP Folder Sync (No Developer Options Needed)
  // ---------------------------------------------------------------------------

  Future<SyncReportModel> syncWithFolder(String folderPath) async {
    final syncDir = Directory(folderPath);
    if (!await syncDir.exists()) {
      await syncDir.create(recursive: true);
    }
    final bundleMedia = Directory(p.join(syncDir.path, 'media'));
    if (!await bundleMedia.exists()) {
      await bundleMedia.create(recursive: true);
    }
    final dataDir = await DatabaseHelper.instance.dataDir;
    final snapFile = File(p.join(syncDir.path, 'snapshot.json'));

    int mediaPulled = 0;
    int mediaPushed = 0;
    SyncReportModel merged = const SyncReportModel(peerId: 'usb-folder', peerName: 'USB Folder');

    if (await snapFile.exists()) {
      _log('Reading bundle snapshot.json...');
      final remote = jsonDecode(await snapFile.readAsString()) as Map<String, dynamic>;
      merged = await mergeSnapshot(remote);
      final localManifest = await buildMediaManifest(dataDir);
      final remoteManifest = (remote['media_manifest'] as Map?)?.cast<String, dynamic>() ?? {};
      for (final entry in remoteManifest.entries) {
        final sha = (entry.value as Map)['sha256'];
        if (localManifest[entry.key]?['sha256'] == sha) continue;
        final src = _safeMediaFile(bundleMedia, entry.key);
        if (await src.exists()) {
          final dest = _safeMediaFile(dataDir, entry.key);
          await dest.parent.create(recursive: true);
          await src.copy(dest.path);
          mediaPulled++;
        }
      }
    }

    // Export updated snapshot & copy missing media into USB folder
    final updatedSnap = await exportSnapshot();
    final bundleManifest = await buildMediaManifest(bundleMedia);
    final updatedManifest = (updatedSnap['media_manifest'] as Map).cast<String, dynamic>();
    for (final entry in updatedManifest.entries) {
      final sha = (entry.value as Map)['sha256'];
      if (bundleManifest[entry.key]?['sha256'] == sha) continue;
      final src = _safeMediaFile(dataDir, entry.key);
      if (await src.exists()) {
        final dest = _safeMediaFile(bundleMedia, entry.key);
        await dest.parent.create(recursive: true);
        await src.copy(dest.path);
        mediaPushed++;
      }
    }

    final tmp = File('${snapFile.path}.tmp');
    await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(updatedSnap));
    await tmp.rename(snapFile.path);

    final finalReport = SyncReportModel(
      peerId: merged.peerId,
      peerName: p.basename(folderPath),
      sectionsAdded: merged.sectionsAdded,
      sectionsUpdated: merged.sectionsUpdated,
      notesAdded: merged.notesAdded,
      notesUpdated: merged.notesUpdated,
      notesDeleted: merged.notesDeleted,
      commentsAdded: merged.commentsAdded,
      imagesAdded: merged.imagesAdded,
      audioAdded: merged.audioAdded,
      mediaPulled: mediaPulled,
      mediaPushed: mediaPushed,
    );
    _log('Folder sync done: +${finalReport.notesAdded} notes, pulled $mediaPulled / pushed $mediaPushed media');
    _syncCompletedController.add(finalReport);
    return finalReport;
  }
}
