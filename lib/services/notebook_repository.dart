import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../core/database_helper.dart';
import '../core/i18n.dart';
import '../core/voice_icons.dart';
import '../models/notebook_models.dart';
import 'reel_rules.dart';

String utcNowIso() => DateTime.now().toUtc().toIso8601String();

class NotebookRepository {
  final DatabaseHelper _dbHelper;
  static const _uuid = Uuid();

  NotebookRepository({DatabaseHelper? dbHelper})
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<Database> get _db => _dbHelper.database;

  // ---------------- Settings ----------------

  Future<String> getSetting(String key, {String fallback = ''}) async {
    final db = await _db;
    final rows = await db.query('app_settings', where: 'key = ?', whereArgs: [key], limit: 1);
    if (rows.isEmpty) return fallback;
    final val = (rows.first['value'] as String?) ?? '';
    return val.isNotEmpty ? val : fallback;
  }

  Future<void> setSetting(String key, String value) async {
    final db = await _db;
    await db.insert(
      'app_settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ---------------- Stats ----------------

  Future<Map<String, int>> getStats() async {
    final db = await _db;
    final notes = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM notes')) ?? 0;
    final sections = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM forum_sections')) ?? 0;
    final comments = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM note_comments')) ?? 0;
    final images = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM note_images')) ?? 0;
    final audio = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM audio_attachments')) ?? 0;
    final favs = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM favorite_lists')) ?? 0;
    final reels = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM video_reels')) ?? 0;
    final reelLikes = Sqflite.firstIntValue(await db.rawQuery('SELECT COALESCE(SUM(total_likes), 0) FROM video_reels')) ?? 0;
    final reelViews = Sqflite.firstIntValue(await db.rawQuery('SELECT COALESCE(SUM(total_views), 0) FROM video_reels')) ?? 0;
    final docs = Sqflite.firstIntValue(
          await db.rawQuery("SELECT COUNT(*) FROM note_images WHERE media_kind = 'document'"),
        ) ??
        0;
    final handwritten = Sqflite.firstIntValue(
          await db.rawQuery("SELECT COUNT(*) FROM note_images WHERE media_kind = 'handwritten'"),
        ) ??
        0;
    final markers = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM audio_markers')) ?? 0;
    return {
      'notes': notes,
      'sections': sections,
      'comments': comments,
      'images': images,
      'audio': audio,
      'favorites': favs,
      'reels': reels,
      'reel_likes': reelLikes,
      'reel_views': reelViews,
      'documents': docs,
      'handwritten': handwritten,
      'audio_markers': markers,
    };
  }

  Future<Map<String, int>> getNoteTypeCounts() async {
    final db = await _db;
    final rows = await db.rawQuery(
      "SELECT LOWER(COALESCE(note_type, 'simple')) AS nt, COUNT(*) AS cnt FROM notes GROUP BY nt",
    );
    return {
      for (final r in rows) (r['nt'] as String): (r['cnt'] as num).toInt(),
    };
  }

  // ---------------- Sections ----------------

  Future<List<SectionModel>> listSections() async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT s.*,
        (SELECT COUNT(*) FROM notes n WHERE n.section_id = s.id) AS note_count
      FROM forum_sections s
      ORDER BY s.sort_order ASC, s.id ASC
    ''');
    return rows
        .map((r) => SectionModel.fromMap(r, noteCount: (r['note_count'] as num?)?.toInt() ?? 0))
        .toList();
  }

  Future<int> createSection({
    required String name,
    String description = '',
    int? parentId,
    String icon = '📁',
  }) async {
    final db = await _db;
    final now = utcNowIso();
    return db.insert('forum_sections', {
      'name': name.trim(),
      'description': description.trim(),
      'parent_id': parentId,
      'accepts_notes': 1,
      'icon': icon,
      'sort_order': 0,
      'is_mandatory': 0,
      'created_at': now,
      'updated_at': now,
      'sync_uuid': _uuid.v4(),
    });
  }

  Future<void> deleteSection(int id) async {
    final db = await _db;
    await db.delete('forum_sections', where: 'id = ?', whereArgs: [id]);
  }

  // ---------------- Notes & All 13 Specialized Profiles ----------------

  Future<List<NoteModel>> listNotes({
    String query = '',
    int? sectionId,
    String? noteType,
    int limit = 100,
  }) async {
    final db = await _db;
    final whereParts = <String>[];
    final args = <Object?>[];

    if (sectionId != null) {
      whereParts.add('n.section_id = ?');
      args.add(sectionId);
    }
    if (noteType != null && noteType.isNotEmpty) {
      if (noteType.toLowerCase() == 'voice') {
        whereParts.add('EXISTS (SELECT 1 FROM audio_attachments a WHERE a.note_id = n.id)');
      } else {
        whereParts.add("LOWER(COALESCE(n.note_type, 'simple')) = ?");
        args.add(noteType.toLowerCase());
      }
    }
    final q = query.trim();
    if (q.isNotEmpty) {
      whereParts.add('(LOWER(n.body) LIKE ? OR LOWER(n.tags) LIKE ?)');
      final pattern = '%${q.toLowerCase()}%';
      args.add(pattern);
      args.add(pattern);
    }

    final whereSql = whereParts.isEmpty ? '' : 'WHERE ${whereParts.join(' AND ')}';
    final rows = await db.rawQuery('''
      SELECT n.*,
        s.name AS section_name,
        (SELECT COUNT(*) FROM note_comments c WHERE c.note_id = n.id) AS comment_count,
        (SELECT COUNT(*) FROM note_images i WHERE i.note_id = n.id) AS image_count,
        (SELECT COUNT(*) FROM audio_attachments a WHERE a.note_id = n.id) AS audio_count
      FROM notes n
      LEFT JOIN forum_sections s ON s.id = n.section_id
      $whereSql
      ORDER BY n.is_pinned DESC, n.updated_at DESC, n.id DESC
      LIMIT ?
    ''', [...args, limit]);

    return rows.map(NoteModel.fromMap).toList();
  }

  Future<NoteModel?> getNoteById(int id) async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT n.*,
        s.name AS section_name,
        (SELECT COUNT(*) FROM note_comments c WHERE c.note_id = n.id) AS comment_count,
        (SELECT COUNT(*) FROM note_images i WHERE i.note_id = n.id) AS image_count,
        (SELECT COUNT(*) FROM audio_attachments a WHERE a.note_id = n.id) AS audio_count
      FROM notes n
      LEFT JOIN forum_sections s ON s.id = n.section_id
      WHERE n.id = ?
      LIMIT 1
    ''', [id]);
    if (rows.isEmpty) return null;
    return NoteModel.fromMap(rows.first);
  }

  Future<int> createNote({
    required String body,
    int? sectionId,
    String noteType = 'simple',
    String? icon,
    String tags = '',
    bool isPinned = false,
    Map<String, dynamic>? profileData,
  }) async {
    final db = await _db;
    final now = utcNowIso();
    final cleanType = noteType.trim().toLowerCase();
    late int noteId;
    await db.transaction((txn) async {
      noteId = await txn.insert('notes', {
        'section_id': sectionId,
        'note_type': cleanType,
        'icon': icon ?? AppI18n.noteTypeIcons[cleanType] ?? '📝',
        'body': body.trim(),
        'tags': tags.trim(),
        'is_pinned': isPinned ? 1 : 0,
        'created_at': now,
        'updated_at': now,
        'sync_uuid': _uuid.v4(),
      });
      if (profileData != null && cleanType != 'simple') {
        await _saveNoteProfileTxn(txn, noteId, cleanType, profileData, now, now);
      }
    });
    return noteId;
  }

  Future<void> updateNote({
    required int id,
    required String body,
    int? sectionId,
    String? noteType,
    String? tags,
    bool? isPinned,
    Map<String, dynamic>? profileData,
  }) async {
    final db = await _db;
    final now = utcNowIso();
    await db.transaction((txn) async {
      final values = <String, Object?>{
        'body': body.trim(),
        'section_id': sectionId,
        'updated_at': now,
      };
      final cleanType = noteType?.trim().toLowerCase();
      if (cleanType != null) {
        values['note_type'] = cleanType;
        values['icon'] = AppI18n.noteTypeIcons[cleanType] ?? '📝';
      }
      if (tags != null) values['tags'] = tags.trim();
      if (isPinned != null) values['is_pinned'] = isPinned ? 1 : 0;
      await txn.update('notes', values, where: 'id = ?', whereArgs: [id]);
      if (cleanType != null && profileData != null) {
        await _saveNoteProfileTxn(txn, id, cleanType, profileData, now, now);
      }
    });
  }

  Future<void> _saveNoteProfileTxn(
    Transaction txn,
    int noteId,
    String noteType,
    Map<String, dynamic> profile,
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
    if (noteType == 'simple') return;

    switch (noteType) {
      case 'contact':
        final cid = await txn.insert('contact_profiles', {
          'note_id': noteId,
          'full_name': (profile['full_name'] ?? '').toString(),
          'email': (profile['email'] ?? '').toString(),
          'home_address': (profile['home_address'] ?? '').toString(),
          'work_address': (profile['work_address'] ?? '').toString(),
          'latitude': profile['latitude'] is num ? (profile['latitude'] as num).toDouble() : null,
          'longitude': profile['longitude'] is num ? (profile['longitude'] as num).toDouble() : null,
          'notes': (profile['notes'] ?? '').toString(),
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        int i = 0;
        for (final ph in (profile['phones'] as List? ?? const [])) {
          final numStr = (ph['phone_number'] ?? '').toString().trim();
          if (numStr.isEmpty) continue;
          await txn.insert('contact_phones', {
            'contact_id': cid,
            'label': (ph['label'] ?? 'Mobile').toString(),
            'phone_number': numStr,
            'sort_order': i++,
          });
        }
        i = 0;
        for (final ws in (profile['websites'] as List? ?? const [])) {
          final urlStr = (ws['url'] ?? '').toString().trim();
          if (urlStr.isEmpty) continue;
          await txn.insert('contact_websites', {
            'contact_id': cid,
            'label': (ws['label'] ?? 'Website').toString(),
            'url': urlStr,
            'sort_order': i++,
          });
        }
        break;

      case 'location':
        final lid = await txn.insert('location_profiles', {
          'note_id': noteId,
          'geometry_type': (profile['geometry_type'] ?? 'point').toString(),
          'address_text': (profile['address_text'] ?? '').toString(),
          'contact_note_id': (profile['contact_note_id'] as num?)?.toInt(),
          'address_slot': (profile['address_slot'] ?? 'none').toString(),
          'notes': (profile['notes'] ?? '').toString(),
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        int i = 0;
        for (final pt in (profile['points'] as List? ?? const [])) {
          final lat = (pt['latitude'] as num?)?.toDouble();
          final lng = (pt['longitude'] as num?)?.toDouble();
          if (lat == null || lng == null) continue;
          await txn.insert('location_points', {
            'location_id': lid,
            'latitude': lat,
            'longitude': lng,
            'label': (pt['label'] ?? '').toString(),
            'sort_order': i++,
          });
        }
        break;

      case 'bookmark':
        await txn.insert('bookmark_profiles', {
          'note_id': noteId,
          'url': (profile['url'] ?? '').toString(),
          'site_name': (profile['site_name'] ?? '').toString(),
          'notes_summary': (profile['notes_summary'] ?? '').toString(),
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        break;

      case 'citation':
        final cid = await txn.insert('citation_profiles', {
          'note_id': noteId,
          'quote_text': (profile['quote_text'] ?? '').toString(),
          'source_kind': (profile['source_kind'] ?? 'printed').toString(),
          'reference_name': (profile['reference_name'] ?? '').toString(),
          'author': (profile['author'] ?? '').toString(),
          'publication_year': (profile['publication_year'] ?? '').toString(),
          'source_url': (profile['source_url'] ?? '').toString(),
          'page_or_location': (profile['page_or_location'] ?? '').toString(),
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        int i = 0;
        for (final d in (profile['custom_details'] as List? ?? const [])) {
          final fn = (d['field_name'] ?? '').toString().trim();
          if (fn.isEmpty) continue;
          await txn.insert('citation_custom_details', {
            'citation_id': cid,
            'field_name': fn,
            'field_value': (d['field_value'] ?? '').toString(),
            'sort_order': i++,
          });
        }
        break;

      case 'procedure':
        final pid = await txn.insert('procedure_profiles', {
          'note_id': noteId,
          'domain': (profile['domain'] ?? 'general').toString(),
          'default_splits': (profile['default_splits'] as num?)?.toInt() ?? 1,
          'summary_notes': (profile['summary_notes'] ?? '').toString(),
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        int i = 0;
        for (final ing in (profile['ingredients'] as List? ?? const [])) {
          final nm = (ing['name'] ?? '').toString().trim();
          if (nm.isEmpty) continue;
          await txn.insert('procedure_ingredients', {
            'procedure_id': pid,
            'name': nm,
            'quantity': (ing['quantity'] as num?)?.toDouble() ?? 0.0,
            'unit': (ing['unit'] ?? '').toString(),
            'split_parts': (ing['split_parts'] as num?)?.toInt() ?? 1,
            'notes': (ing['notes'] ?? '').toString(),
            'sort_order': i++,
          });
        }
        i = 0;
        for (final st in (profile['steps'] as List? ?? const [])) {
          final inst = (st['instruction'] ?? '').toString().trim();
          if (inst.isEmpty) continue;
          await txn.insert('procedure_steps', {
            'procedure_id': pid,
            'instruction': inst,
            'duration_value': (st['duration_value'] as num?)?.toDouble() ?? 0.0,
            'duration_unit': (st['duration_unit'] ?? 'minutes').toString(),
            'sort_order': i++,
          });
        }
        break;

      case 'appointment':
        await txn.insert('appointment_profiles', {
          'note_id': noteId,
          'linked_note_id': (profile['linked_note_id'] as num?)?.toInt(),
          'start_at': (profile['start_at'] ?? createdAt).toString(),
          'end_at': (profile['end_at'] ?? createdAt).toString(),
          'is_all_day': (profile['is_all_day'] == true || profile['is_all_day'] == 1) ? 1 : 0,
          'location_text': (profile['location_text'] ?? '').toString(),
          'status': (profile['status'] ?? 'scheduled').toString(),
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        break;

      case 'meter':
        final mid = await txn.insert('meter_profiles', {
          'note_id': noteId,
          'meter_type': (profile['meter_type'] ?? 'electricity').toString(),
          'meter_number': (profile['meter_number'] ?? '').toString(),
          'unit': (profile['unit'] ?? 'kWh').toString(),
          'unit_price': (profile['unit_price'] as num?)?.toDouble() ?? 0.0,
          'currency': (profile['currency'] ?? 'EGP').toString(),
          'notes': (profile['notes'] ?? '').toString(),
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        int i = 0;
        for (final rd in (profile['readings'] as List? ?? const [])) {
          await txn.insert('meter_readings', {
            'meter_id': mid,
            'reading_date': (rd['reading_date'] ?? '').toString(),
            'value': (rd['value'] as num?)?.toDouble() ?? 0.0,
            'note': (rd['note'] ?? '').toString(),
            'sort_order': i++,
          });
        }
        break;

      case 'product':
        final pid = await txn.insert('product_profiles', {
          'note_id': noteId,
          'category': (profile['category'] ?? '').toString(),
          'brand': (profile['brand'] ?? '').toString(),
          'currency': (profile['currency'] ?? 'EGP').toString(),
          'notes': (profile['notes'] ?? '').toString(),
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        int i = 0;
        for (final pr in (profile['prices'] as List? ?? const [])) {
          await txn.insert('product_prices', {
            'product_id': pid,
            'store_name': (pr['store_name'] ?? '').toString(),
            'price': (pr['price'] as num?)?.toDouble() ?? 0.0,
            'currency': (pr['currency'] ?? profile['currency'] ?? 'EGP').toString(),
            'price_date': (pr['price_date'] ?? '').toString(),
            'note': (pr['note'] ?? '').toString(),
            'sort_order': i++,
          });
        }
        i = 0;
        for (final sp in (profile['specs'] as List? ?? const [])) {
          final sn = (sp['spec_name'] ?? '').toString().trim();
          if (sn.isEmpty) continue;
          await txn.insert('product_specs', {
            'product_id': pid,
            'spec_name': sn,
            'spec_value': (sp['spec_value'] ?? '').toString(),
            'unit': (sp['unit'] ?? '').toString(),
            'sort_order': i++,
          });
        }
        break;

      case 'comparison':
        final cid = await txn.insert('comparison_profiles', {
          'note_id': noteId,
          'display_currency': (profile['display_currency'] ?? 'USD').toString(),
          'summary_notes': (profile['summary_notes'] ?? '').toString(),
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        int i = 0;
        for (final it in (profile['items'] as List? ?? const [])) {
          final nm = (it['name'] ?? '').toString().trim();
          if (nm.isEmpty) continue;
          await txn.insert('comparison_items', {
            'comparison_id': cid,
            'product_note_id': (it['product_note_id'] as num?)?.toInt(),
            'name': nm,
            'price': (it['price'] as num?)?.toDouble() ?? 0.0,
            'currency': (it['currency'] ?? profile['display_currency'] ?? 'USD').toString(),
            'rating': (it['rating'] as num?)?.toDouble() ?? 0.0,
            'is_recommended': (it['is_recommended'] == true || it['is_recommended'] == 1) ? 1 : 0,
            'sort_order': i++,
          });
        }
        i = 0;
        for (final rw in (profile['rows'] as List? ?? const [])) {
          final cr = (rw['criterion'] ?? '').toString().trim();
          if (cr.isEmpty) continue;
          final vj = rw['values_json'] is String
              ? rw['values_json']
              : jsonEncode(rw['values'] ?? const []);
          await txn.insert('comparison_rows', {
            'comparison_id': cid,
            'criterion': cr,
            'values_json': vj,
            'sort_order': i++,
          });
        }
        break;

      case 'environment':
        await txn.insert('environment_profiles', {
          'note_id': noteId,
          'env_kind': (profile['env_kind'] ?? 'combined').toString(),
          'measured_at': (profile['measured_at'] ?? '').toString(),
          'station_or_lab': (profile['station_or_lab'] ?? '').toString(),
          'location_note_id': (profile['location_note_id'] as num?)?.toInt(),
          'weather_json': profile['weather_json'] is String
              ? profile['weather_json']
              : jsonEncode(profile['weather'] ?? const {}),
          'water_json': profile['water_json'] is String
              ? profile['water_json']
              : jsonEncode(profile['water'] ?? const {}),
          'soil_json': profile['soil_json'] is String
              ? profile['soil_json']
              : jsonEncode(profile['soil'] ?? const {}),
          'custom_metrics_json': profile['custom_metrics_json'] is String
              ? profile['custom_metrics_json']
              : jsonEncode(profile['custom_metrics'] ?? const []),
          'notes': (profile['notes'] ?? '').toString(),
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        break;

      case 'bio':
        await txn.insert('bio_profiles', {
          'note_id': noteId,
          'experiment_code': (profile['experiment_code'] ?? '').toString(),
          'replicate': (profile['replicate'] ?? '').toString(),
          'species': (profile['species'] ?? '').toString(),
          'stage': (profile['stage'] ?? '').toString(),
          'measured_at': (profile['measured_at'] ?? '').toString(),
          'template_name': (profile['template_name'] ?? '').toString(),
          'location_note_id': (profile['location_note_id'] as num?)?.toInt(),
          'env_note_id': (profile['env_note_id'] as num?)?.toInt(),
          'procedure_note_id': (profile['procedure_note_id'] as num?)?.toInt(),
          'measurements_json': profile['measurements_json'] is String
              ? profile['measurements_json']
              : jsonEncode(profile['measurements'] ?? const []),
          'notes': (profile['notes'] ?? '').toString(),
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        break;

      case 'engineering':
        await txn.insert('engineering_profiles', {
          'note_id': noteId,
          'scale_unit': (profile['scale_unit'] ?? 'm').toString(),
          'pixels_per_unit': (profile['pixels_per_unit'] as num?)?.toDouble() ?? 40.0,
          'depth_or_height': (profile['depth_or_height'] as num?)?.toDouble() ?? 0.0,
          'shape_3d': (profile['shape_3d'] ?? 'prism').toString(),
          'sketch_json': profile['sketch_json'] is String
              ? profile['sketch_json']
              : jsonEncode(profile['sketch'] ?? {'shapes': []}),
          'perimeter': (profile['perimeter'] as num?)?.toDouble() ?? 0.0,
          'area': (profile['area'] as num?)?.toDouble() ?? 0.0,
          'volume': (profile['volume'] as num?)?.toDouble() ?? 0.0,
          'notes': (profile['notes'] ?? '').toString(),
          'created_at': createdAt,
          'updated_at': updatedAt,
        });
        break;
    }
  }

  Future<void> deleteNote(int id) async {
    final db = await _db;
    await db.delete('notes', where: 'id = ?', whereArgs: [id]);
  }

  // ---------------- Comments, Images, Audio ----------------

  Future<List<CommentModel>> listComments(int noteId) async {
    final db = await _db;
    final rows = await db.query(
      'note_comments',
      where: 'note_id = ?',
      whereArgs: [noteId],
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(CommentModel.fromMap).toList();
  }

  Future<int> addComment(int noteId, String body) async {
    final db = await _db;
    final now = utcNowIso();
    final id = await db.insert('note_comments', {
      'note_id': noteId,
      'icon': '💬',
      'body': body.trim(),
      'created_at': now,
      'updated_at': now,
      'sync_uuid': _uuid.v4(),
    });
    await db.update('notes', {'updated_at': now}, where: 'id = ?', whereArgs: [noteId]);
    return id;
  }

  Future<void> deleteComment(int commentId) async {
    final db = await _db;
    await db.delete('note_comments', where: 'id = ?', whereArgs: [commentId]);
  }

  Future<List<NoteImageModel>> listImages(int noteId) async {
    final db = await _db;
    final rows = await db.query(
      'note_images',
      where: 'note_id = ?',
      whereArgs: [noteId],
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map(NoteImageModel.fromMap).toList();
  }

  Future<NoteImageModel> attachImage(
    int noteId,
    File sourceFile, {
    String caption = '',
    String people = '',
    String objects = '',
    String actions = '',
    String objectProperties = '',
  }) async {
    final db = await _db;
    final imagesDir = await _dbHelper.mediaDir('images');
    final ext = p.extension(sourceFile.path).isNotEmpty ? p.extension(sourceFile.path) : '.jpg';
    final filename = 'img_${_uuid.v4().replaceAll('-', '').substring(0, 12)}$ext';
    final dest = File(p.join(imagesDir.path, filename));
    await sourceFile.copy(dest.path);

    final now = utcNowIso();
    final suuid = _uuid.v4();
    final id = await db.insert('note_images', {
      'note_id': noteId,
      'filename': filename,
      'caption': caption.trim(),
      'people': people.trim(),
      'objects': objects.trim(),
      'actions': actions.trim(),
      'object_properties': objectProperties.trim(),
      'sort_order': 0,
      'created_at': now,
      'sync_uuid': suuid,
    });
    await db.update('notes', {'updated_at': now}, where: 'id = ?', whereArgs: [noteId]);
    return NoteImageModel(
      id: id,
      syncUuid: suuid,
      noteId: noteId,
      filename: filename,
      caption: caption.trim(),
      createdAt: now,
    );
  }

  Future<List<Map<String, Object?>>> searchImages(String query) async {
    final db = await _db;
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      return db.rawQuery('''
        SELECT i.*, n.body AS note_body, n.note_type
        FROM note_images i
        JOIN notes n ON n.id = i.note_id
        ORDER BY i.created_at DESC, i.id DESC
        LIMIT 100
      ''');
    }
    final pat = '%$q%';
    return db.rawQuery('''
      SELECT i.*, n.body AS note_body, n.note_type
      FROM note_images i
      JOIN notes n ON n.id = i.note_id
      WHERE LOWER(i.caption) LIKE ?
         OR LOWER(i.people) LIKE ?
         OR LOWER(i.objects) LIKE ?
         OR LOWER(i.actions) LIKE ?
         OR LOWER(i.object_properties) LIKE ?
         OR LOWER(n.body) LIKE ?
      ORDER BY i.created_at DESC, i.id DESC
      LIMIT 100
    ''', [pat, pat, pat, pat, pat, pat]);
  }

  Future<List<AudioAttachmentModel>> listAudio(int noteId) async {
    final db = await _db;
    final rows = await db.query(
      'audio_attachments',
      where: 'note_id = ?',
      whereArgs: [noteId],
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(AudioAttachmentModel.fromMap).toList();
  }

  /// Sequential Audio Radio playlist across all notes (newest first, matching Desktop Radio).
  Future<List<Map<String, Object?>>> listAllRadioClips({int limit = 200, String query = ''}) async {
    final db = await _db;
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      return db.rawQuery('''
        SELECT a.*,
          n.body AS note_body,
          n.note_type,
          s.name AS section_name,
          (SELECT COUNT(*) FROM audio_markers m WHERE m.audio_id = a.id) AS marker_count
        FROM audio_attachments a
        JOIN notes n ON n.id = a.note_id
        LEFT JOIN forum_sections s ON s.id = n.section_id
        ORDER BY a.created_at DESC, a.id DESC
        LIMIT ?
      ''', [limit]);
    }
    final pat = '%$q%';
    return db.rawQuery('''
      SELECT a.*,
        n.body AS note_body,
        n.note_type,
        s.name AS section_name,
        (SELECT COUNT(*) FROM audio_markers m WHERE m.audio_id = a.id) AS marker_count
      FROM audio_attachments a
      JOIN notes n ON n.id = a.note_id
      LEFT JOIN forum_sections s ON s.id = n.section_id
      WHERE LOWER(a.title) LIKE ?
         OR LOWER(n.body) LIKE ?
         OR EXISTS (
           SELECT 1 FROM audio_markers m
           WHERE m.audio_id = a.id AND LOWER(m.comment) LIKE ?
         )
      ORDER BY a.created_at DESC, a.id DESC
      LIMIT ?
    ''', [pat, pat, pat, limit]);
  }

  Future<String> pickFreshVoiceIcon() async {
    final db = await _db;
    final rows = await db.rawQuery(
      "SELECT icon FROM audio_attachments WHERE icon IS NOT NULL AND icon != '' ORDER BY created_at DESC, id DESC LIMIT 12",
    );
    final recent = rows.map((r) => (r['icon'] as String?) ?? '').where((e) => e.isNotEmpty).toList();
    return pickRandomVoiceIcon(avoid: recent);
  }

  Future<AudioAttachmentModel> attachAudio({
    required int noteId,
    required String filename,
    String title = '',
    String? icon,
    int durationMs = 0,
  }) async {
    final db = await _db;
    final now = utcNowIso();
    final suuid = _uuid.v4();
    final chosenIcon = (icon != null && icon.trim().isNotEmpty) ? icon.trim() : await pickFreshVoiceIcon();
    final id = await db.insert('audio_attachments', {
      'note_id': noteId,
      'comment_id': null,
      'filename': filename,
      'title': title.trim(),
      'icon': chosenIcon,
      'duration_ms': durationMs,
      'created_at': now,
      'sync_uuid': suuid,
    });
    await db.update('notes', {'updated_at': now}, where: 'id = ?', whereArgs: [noteId]);
    return AudioAttachmentModel(
      id: id,
      syncUuid: suuid,
      noteId: noteId,
      filename: filename,
      title: title.trim(),
      icon: chosenIcon,
      durationMs: durationMs,
      createdAt: now,
    );
  }

  Future<String> updateAudioIcon(int audioId, {String? icon}) async {
    final db = await _db;
    final chosen = (icon != null && icon.trim().isNotEmpty) ? icon.trim() : await pickFreshVoiceIcon();
    await db.update('audio_attachments', {'icon': chosen}, where: 'id = ?', whereArgs: [audioId]);
    final rows = await db.query('audio_attachments', columns: ['note_id'], where: 'id = ?', whereArgs: [audioId], limit: 1);
    if (rows.isNotEmpty) {
      final nid = (rows.first['note_id'] as num).toInt();
      await db.update('notes', {'updated_at': utcNowIso()}, where: 'id = ?', whereArgs: [nid]);
    }
    return chosen;
  }

  Future<({int noteId, AudioAttachmentModel audio, String icon})> createQuickVoiceNote({
    required String filename,
    required int durationMs,
    String title = 'Voice Note',
    String? icon,
    int? sectionId,
  }) async {
    final chosenIcon = (icon != null && icon.trim().isNotEmpty) ? icon.trim() : await pickFreshVoiceIcon();
    final cleanTitle = title.trim().isEmpty ? 'Voice Note' : title.trim();
    final nowLocal = DateTime.now();
    final stamp =
        '${nowLocal.year}-${nowLocal.month.toString().padLeft(2, '0')}-${nowLocal.day.toString().padLeft(2, '0')} '
        '${nowLocal.hour.toString().padLeft(2, '0')}:${nowLocal.minute.toString().padLeft(2, '0')}';
    final noteId = await createNote(
      body: '$chosenIcon $cleanTitle — $stamp',
      sectionId: sectionId,
      noteType: 'simple',
      icon: chosenIcon,
      tags: 'voice',
    );
    final audio = await attachAudio(
      noteId: noteId,
      filename: filename,
      title: cleanTitle,
      icon: chosenIcon,
      durationMs: durationMs,
    );
    return (noteId: noteId, audio: audio, icon: chosenIcon);
  }

  // ---------------- Calendar / Appointments ----------------

  Future<List<Map<String, Object?>>> listAppointments() async {
    final db = await _db;
    return db.rawQuery('''
      SELECT a.*, n.body AS note_body, n.tags, n.section_id, s.name AS section_name
      FROM appointment_profiles a
      JOIN notes n ON n.id = a.note_id
      LEFT JOIN forum_sections s ON s.id = n.section_id
      ORDER BY a.start_at ASC
    ''');
  }

  // ---------------- Favorites ----------------

  Future<List<FavoriteListModel>> listFavoriteLists() async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT f.*,
        (SELECT COUNT(*) FROM favorite_list_items fi WHERE fi.list_id = f.id) AS item_count
      FROM favorite_lists f
      ORDER BY f.sort_order ASC, f.id ASC
    ''');
    return rows
        .map((r) => FavoriteListModel.fromMap(r, itemCount: (r['item_count'] as num?)?.toInt() ?? 0))
        .toList();
  }

  Future<int> createFavoriteList({
    required String name,
    String nodeKind = 'page',
    int? parentId,
    String description = '',
  }) async {
    final db = await _db;
    final now = utcNowIso();
    return db.insert('favorite_lists', {
      'parent_id': parentId,
      'node_kind': nodeKind,
      'name': name.trim(),
      'icon': nodeKind == 'folder' ? '📂' : '⭐',
      'description': description.trim(),
      'sort_order': 0,
      'created_at': now,
      'updated_at': now,
      'sync_uuid': _uuid.v4(),
    });
  }

  Future<void> addNoteToFavorite(int listId, int noteId) async {
    final db = await _db;
    await db.insert(
      'favorite_list_items',
      {
        'list_id': listId,
        'note_id': noteId,
        'sort_order': 0,
        'created_at': utcNowIso(),
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<List<NoteModel>> listNotesInFavorite(int listId) async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT n.*,
        s.name AS section_name,
        (SELECT COUNT(*) FROM note_comments c WHERE c.note_id = n.id) AS comment_count,
        (SELECT COUNT(*) FROM note_images i WHERE i.note_id = n.id) AS image_count,
        (SELECT COUNT(*) FROM audio_attachments a WHERE a.note_id = n.id) AS audio_count
      FROM favorite_list_items fi
      JOIN notes n ON n.id = fi.note_id
      LEFT JOIN forum_sections s ON s.id = n.section_id
      WHERE fi.list_id = ?
      ORDER BY fi.sort_order ASC, fi.id ASC
    ''', [listId]);
    return rows.map(NoteModel.fromMap).toList();
  }

  // ---------------- Bio Templates ----------------

  Future<List<Map<String, Object?>>> listBioTemplates() async {
    final db = await _db;
    return db.query('bio_templates', orderBy: 'id ASC');
  }

  // ---------------- Profile Loader (all 12 non-simple note types) ----------------

  Future<Map<String, dynamic>?> getNoteProfile(int noteId, String noteType) async {
    final db = await _db;
    Future<Map<String, dynamic>?> single(String table) async {
      final r = await db.query(table, where: 'note_id = ?', whereArgs: [noteId], limit: 1);
      return r.isEmpty ? null : Map<String, dynamic>.from(r.first);
    }

    switch (noteType) {
      case 'contact':
        final p = await single('contact_profiles');
        if (p == null) return null;
        p['phones'] = (await db.query('contact_phones', where: 'contact_id = ?', whereArgs: [p['id']], orderBy: 'sort_order, id'))
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        p['websites'] = (await db.query('contact_websites', where: 'contact_id = ?', whereArgs: [p['id']], orderBy: 'sort_order, id'))
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        return p;
      case 'location':
        final p = await single('location_profiles');
        if (p == null) return null;
        p['points'] = (await db.query('location_points', where: 'location_id = ?', whereArgs: [p['id']], orderBy: 'sort_order, id'))
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        return p;
      case 'bookmark':
        return single('bookmark_profiles');
      case 'citation':
        final p = await single('citation_profiles');
        if (p == null) return null;
        p['custom_details'] = (await db.query('citation_custom_details', where: 'citation_id = ?', whereArgs: [p['id']], orderBy: 'sort_order, id'))
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        return p;
      case 'procedure':
        final p = await single('procedure_profiles');
        if (p == null) return null;
        p['ingredients'] = (await db.query('procedure_ingredients', where: 'procedure_id = ?', whereArgs: [p['id']], orderBy: 'sort_order, id'))
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        p['steps'] = (await db.query('procedure_steps', where: 'procedure_id = ?', whereArgs: [p['id']], orderBy: 'sort_order, id'))
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        return p;
      case 'appointment':
        return single('appointment_profiles');
      case 'meter':
        final p = await single('meter_profiles');
        if (p == null) return null;
        p['readings'] = (await db.query('meter_readings', where: 'meter_id = ?', whereArgs: [p['id']], orderBy: 'sort_order, id'))
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        return p;
      case 'product':
        final p = await single('product_profiles');
        if (p == null) return null;
        p['prices'] = (await db.query('product_prices', where: 'product_id = ?', whereArgs: [p['id']], orderBy: 'sort_order, id'))
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        p['specs'] = (await db.query('product_specs', where: 'product_id = ?', whereArgs: [p['id']], orderBy: 'sort_order, id'))
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        return p;
      case 'comparison':
        final p = await single('comparison_profiles');
        if (p == null) return null;
        p['items'] = (await db.query('comparison_items', where: 'comparison_id = ?', whereArgs: [p['id']], orderBy: 'sort_order, id'))
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        p['rows'] = (await db.query('comparison_rows', where: 'comparison_id = ?', whereArgs: [p['id']], orderBy: 'sort_order, id'))
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        return p;
      case 'environment':
        return single('environment_profiles');
      case 'bio':
        return single('bio_profiles');
      case 'engineering':
        return single('engineering_profiles');
      default:
        return null;
    }
  }

  // ---------------- Streaming Export (JSON / CSV) ----------------

  Future<File> exportToFile({required String format, required String outputDir}) async {
    final db = await _db;
    final ts = DateTime.now().toIso8601String().replaceAll(RegExp(r'[:\-\.]'), '').substring(0, 15);
    final ext = format.toLowerCase() == 'csv' ? 'csv' : 'json';
    final file = File(p.join(outputDir, 'moussahamdi_export_$ts.$ext'));
    final sink = file.openWrite();

    if (ext == 'csv') {
      sink.writeln('id,note_type,section_name,is_pinned,tags,body,created_at,updated_at');
      int lastId = 0;
      while (true) {
        final rows = await db.rawQuery('''
          SELECT n.id, n.note_type, s.name AS section_name, n.is_pinned, n.tags, n.body, n.created_at, n.updated_at
          FROM notes n
          LEFT JOIN forum_sections s ON s.id = n.section_id
          WHERE n.id > ? ORDER BY n.id ASC LIMIT 1000
        ''', [lastId]);
        if (rows.isEmpty) break;
        lastId = (rows.last['id'] as num).toInt();
        for (final r in rows) {
          String esc(Object? v) => '"${(v ?? '').toString().replaceAll('"', '""')}"';
          sink.writeln([
            r['id'],
            esc(r['note_type']),
            esc(r['section_name']),
            r['is_pinned'],
            esc(r['tags']),
            esc(r['body']),
            esc(r['created_at']),
            esc(r['updated_at']),
          ].join(','));
        }
      }
    } else {
      sink.write('[\n');
      int lastId = 0;
      bool first = true;
      while (true) {
        final rows = await db.rawQuery('''
          SELECT n.id, n.sync_uuid, n.note_type, s.name AS section_name, n.is_pinned, n.tags, n.body, n.created_at, n.updated_at
          FROM notes n
          LEFT JOIN forum_sections s ON s.id = n.section_id
          WHERE n.id > ? ORDER BY n.id ASC LIMIT 1000
        ''', [lastId]);
        if (rows.isEmpty) break;
        lastId = (rows.last['id'] as num).toInt();
        for (final r in rows) {
          if (!first) sink.write(',\n');
          first = false;
          sink.write(jsonEncode(r));
        }
      }
      sink.write('\n]\n');
    }
    await sink.close();
    return file;
  }

  Future<List<Map<String, Object?>>> listSyncHistory() async {
    final db = await _db;
    return db.query('sync_state', orderBy: 'last_sync_at DESC');
  }

  // ===========================================================================
  // 1. VIDEO REELS (8-second clips, max 1 like/day, max 5 counted views/day)
  // ===========================================================================

  Future<List<VideoReelModel>> listReels({
    String query = '',
    String? category,
    int? contactNoteId,
    DateTime? now,
    int limit = 200,
  }) async {
    final db = await _db;
    final today = ReelRules.localDateKey(now ?? DateTime.now());
    final where = <String>[];
    final args = <Object?>[today, today];

    if (category != null && category.trim().isNotEmpty && category != 'all') {
      where.add('LOWER(r.category) = ?');
      args.add(category.trim().toLowerCase());
    }
    if (contactNoteId != null) {
      where.add('(r.contact_ids_json LIKE ? OR r.contact_ids_json LIKE ? OR r.contact_ids_json LIKE ? OR r.contact_ids_json = ?)');
      args.add('[$contactNoteId,%');
      args.add('%,$contactNoteId,%');
      args.add('%,$contactNoteId]');
      args.add('[$contactNoteId]');
    }
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty) {
      final pat = '%$q%';
      where.add('''(
        LOWER(r.caption) LIKE ?
        OR LOWER(r.category) LIKE ?
        OR LOWER(r.people) LIKE ?
        OR LOWER(r.objects) LIKE ?
        OR LOWER(r.actions) LIKE ?
        OR LOWER(r.object_properties) LIKE ?
        OR LOWER(r.properties_json) LIKE ?
      )''');
      for (int i = 0; i < 7; i++) {
        args.add(pat);
      }
    }

    final whereSql = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = await db.rawQuery('''
      SELECT r.*,
        (SELECT COUNT(*) FROM reel_daily_likes l WHERE l.reel_id = r.id AND l.like_date = ?) AS liked_today,
        COALESCE((SELECT v.view_count FROM reel_daily_views v WHERE v.reel_id = r.id AND v.view_date = ?), 0) AS views_today
      FROM video_reels r
      $whereSql
      ORDER BY r.created_at DESC, r.id DESC
      LIMIT ?
    ''', [...args, limit]);
    return rows.map(VideoReelModel.fromMap).toList();
  }

  Future<VideoReelModel> createReel({
    required File sourceVideoFile,
    String caption = '',
    String category = 'general',
    int durationMs = ReelRules.maxReelDurationMs,
    List<VisualProperty> properties = const [],
    String objects = '',
    String actions = '',
    List<int> contactNoteIds = const [],
    String extraPeople = '',
    int? sectionId,
  }) async {
    final db = await _db;
    final videosDir = await _dbHelper.mediaDir('videos');
    final ext = p.extension(sourceVideoFile.path).isNotEmpty ? p.extension(sourceVideoFile.path) : '.mp4';
    final filename = 'reel_${_uuid.v4().replaceAll('-', '').substring(0, 12)}$ext';
    final dest = File(p.join(videosDir.path, filename));
    await sourceVideoFile.copy(dest.path);

    final linkedPeopleNames = await _resolveContactNames(contactNoteIds);
    final allPeople = [
      ...linkedPeopleNames,
      if (extraPeople.trim().isNotEmpty) extraPeople.trim(),
    ].join(', ');

    final propSummary = VisualProperty.toSearchableText(properties);
    final clampedMs = ReelRules.clampReelDurationMs(durationMs);

    final noteLines = <String>[
      '🎬 ${caption.trim().isEmpty ? 'Video Note (8s)' : caption.trim()}',
      if (category.trim().isNotEmpty) '📂 $category',
      if (propSummary.isNotEmpty) '🎨 $propSummary',
      if (allPeople.isNotEmpty) '👥 $allPeople',
      if (objects.trim().isNotEmpty) '🔎 ${objects.trim()}',
    ];
    final noteId = await createNote(
      body: noteLines.join('\n'),
      sectionId: sectionId,
      noteType: 'simple',
      icon: '🎬',
      tags: ['reel', if (category.trim().isNotEmpty) category.trim()].join(', '),
    );

    final now = utcNowIso();
    final suuid = _uuid.v4();
    final id = await db.insert('video_reels', {
      'note_id': noteId,
      'filename': filename,
      'caption': caption.trim(),
      'category': category.trim().isEmpty ? 'general' : category.trim(),
      'duration_ms': clampedMs,
      'people': allPeople,
      'objects': objects.trim(),
      'actions': actions.trim(),
      'object_properties': propSummary,
      'properties_json': VisualProperty.encodeList(properties),
      'contact_ids_json': jsonEncode(contactNoteIds),
      'total_likes': 0,
      'total_views': 0,
      'created_at': now,
      'updated_at': now,
      'sync_uuid': suuid,
    });

    return VideoReelModel(
      id: id,
      syncUuid: suuid,
      noteId: noteId,
      filename: filename,
      caption: caption.trim(),
      category: category.trim().isEmpty ? 'general' : category.trim(),
      durationMs: clampedMs,
      people: allPeople,
      objects: objects.trim(),
      actions: actions.trim(),
      objectProperties: propSummary,
      properties: properties,
      contactIds: contactNoteIds,
      totalLikes: 0,
      totalViews: 0,
      likedToday: false,
      viewsToday: 0,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> updateReelMetadata({
    required int reelId,
    required String caption,
    required String category,
    required List<VisualProperty> properties,
    String objects = '',
    String actions = '',
    List<int> contactNoteIds = const [],
    String extraPeople = '',
  }) async {
    final db = await _db;
    final linkedPeopleNames = await _resolveContactNames(contactNoteIds);
    final allPeople = [
      ...linkedPeopleNames,
      if (extraPeople.trim().isNotEmpty) extraPeople.trim(),
    ].join(', ');
    final propSummary = VisualProperty.toSearchableText(properties);
    final now = utcNowIso();

    await db.update(
      'video_reels',
      {
        'caption': caption.trim(),
        'category': category.trim().isEmpty ? 'general' : category.trim(),
        'people': allPeople,
        'objects': objects.trim(),
        'actions': actions.trim(),
        'object_properties': propSummary,
        'properties_json': VisualProperty.encodeList(properties),
        'contact_ids_json': jsonEncode(contactNoteIds),
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [reelId],
    );

    final rows = await db.query('video_reels', columns: ['note_id'], where: 'id = ?', whereArgs: [reelId], limit: 1);
    final noteId = rows.isNotEmpty ? (rows.first['note_id'] as num?)?.toInt() : null;
    if (noteId != null) {
      final noteLines = <String>[
        '🎬 ${caption.trim().isEmpty ? 'Video Note (8s)' : caption.trim()}',
        if (category.trim().isNotEmpty) '📂 $category',
        if (propSummary.isNotEmpty) '🎨 $propSummary',
        if (allPeople.isNotEmpty) '👥 $allPeople',
        if (objects.trim().isNotEmpty) '🔎 ${objects.trim()}',
      ];
      await db.update(
        'notes',
        {'body': noteLines.join('\n'), 'updated_at': now},
        where: 'id = ?',
        whereArgs: [noteId],
      );
    }
  }

  Future<void> deleteReel(int reelId) async {
    final db = await _db;
    final rows = await db.query('video_reels', columns: ['filename'], where: 'id = ?', whereArgs: [reelId], limit: 1);
    await db.delete('video_reels', where: 'id = ?', whereArgs: [reelId]);
    if (rows.isNotEmpty) {
      final fn = (rows.first['filename'] as String?) ?? '';
      if (fn.isNotEmpty) {
        final videosDir = await _dbHelper.mediaDir('videos');
        final f = File(p.join(videosDir.path, fn));
        if (await f.exists()) {
          try {
            await f.delete();
          } catch (_) {}
        }
      }
    }
  }

  /// Records a daily like for [reelId].
  /// Rule: User can like the same video multiple times across different days,
  /// but at most ONCE per calendar day.
  Future<({bool added, int totalLikes, bool likedToday})> recordReelLike(
    int reelId, {
    DateTime? now,
  }) async {
    final db = await _db;
    final today = ReelRules.localDateKey(now ?? DateTime.now());
    final iso = utcNowIso();
    return db.transaction((txn) async {
      final existing = await txn.query(
        'reel_daily_likes',
        where: 'reel_id = ? AND like_date = ?',
        whereArgs: [reelId, today],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        final r = await txn.query('video_reels', columns: ['total_likes'], where: 'id = ?', whereArgs: [reelId], limit: 1);
        final total = r.isNotEmpty ? (r.first['total_likes'] as num?)?.toInt() ?? 0 : 0;
        return (added: false, totalLikes: total, likedToday: true);
      }

      await txn.insert('reel_daily_likes', {
        'reel_id': reelId,
        'like_date': today,
        'created_at': iso,
      });
      await txn.rawUpdate(
        'UPDATE video_reels SET total_likes = total_likes + 1, updated_at = ? WHERE id = ?',
        [iso, reelId],
      );
      final r = await txn.query('video_reels', columns: ['total_likes'], where: 'id = ?', whereArgs: [reelId], limit: 1);
      final total = r.isNotEmpty ? (r.first['total_likes'] as num?)?.toInt() ?? 1 : 1;
      return (added: true, totalLikes: total, likedToday: true);
    });
  }

  /// Records a view for [reelId].
  /// Rule: User may watch unlimited times in a day, but view count only
  /// increments up to 5 times per video per calendar day.
  Future<({bool counted, int totalViews, int viewsToday})> recordReelView(
    int reelId, {
    DateTime? now,
  }) async {
    final db = await _db;
    final today = ReelRules.localDateKey(now ?? DateTime.now());
    final iso = utcNowIso();
    return db.transaction((txn) async {
      final existing = await txn.query(
        'reel_daily_views',
        where: 'reel_id = ? AND view_date = ?',
        whereArgs: [reelId, today],
        limit: 1,
      );
      final currentDaily = existing.isNotEmpty ? (existing.first['view_count'] as num?)?.toInt() ?? 0 : 0;
      final reelRow = await txn.query('video_reels', columns: ['total_views'], where: 'id = ?', whereArgs: [reelId], limit: 1);
      final currentTotal = reelRow.isNotEmpty ? (reelRow.first['total_views'] as num?)?.toInt() ?? 0 : 0;

      final eval = ReelRules.evaluateDailyView(
        currentDailyCount: currentDaily,
        currentTotalViews: currentTotal,
      );
      if (!eval.counted) {
        return (counted: false, totalViews: currentTotal, viewsToday: currentDaily);
      }

      if (existing.isEmpty) {
        await txn.insert('reel_daily_views', {
          'reel_id': reelId,
          'view_date': today,
          'view_count': eval.newDailyCount,
          'updated_at': iso,
        });
      } else {
        await txn.update(
          'reel_daily_views',
          {'view_count': eval.newDailyCount, 'updated_at': iso},
          where: 'reel_id = ? AND view_date = ?',
          whereArgs: [reelId, today],
        );
      }
      await txn.rawUpdate(
        'UPDATE video_reels SET total_views = ?, updated_at = ? WHERE id = ?',
        [eval.newTotalViews, iso, reelId],
      );
      return (counted: true, totalViews: eval.newTotalViews, viewsToday: eval.newDailyCount);
    });
  }

  Future<({List<String> likeDates, List<Map<String, Object?>> dailyViews})> getReelEngagementHistory(int reelId) async {
    final db = await _db;
    final likes = await db.query(
      'reel_daily_likes',
      columns: ['like_date'],
      where: 'reel_id = ?',
      whereArgs: [reelId],
      orderBy: 'like_date DESC',
      limit: 60,
    );
    final views = await db.query(
      'reel_daily_views',
      where: 'reel_id = ?',
      whereArgs: [reelId],
      orderBy: 'view_date DESC',
      limit: 60,
    );
    return (
      likeDates: likes.map((e) => (e['like_date'] as String?) ?? '').where((e) => e.isNotEmpty).toList(),
      dailyViews: views,
    );
  }

  // ===========================================================================
  // 2. PHOTO ALBUM, DOCUMENT SCANNER & VISUAL PROPERTIES
  // ===========================================================================

  Future<List<NoteImageModel>> listAlbumImages({
    String query = '',
    String? mediaKind,
    String? category,
    int? contactNoteId,
    int limit = 300,
  }) async {
    final db = await _db;
    final where = <String>[];
    final args = <Object?>[];

    if (mediaKind != null && mediaKind.isNotEmpty && mediaKind != 'all') {
      where.add('LOWER(COALESCE(i.media_kind, \'photo\')) = ?');
      args.add(mediaKind.toLowerCase());
    }
    if (category != null && category.trim().isNotEmpty && category != 'all') {
      where.add('LOWER(COALESCE(i.category, \'\')) = ?');
      args.add(category.trim().toLowerCase());
    }
    if (contactNoteId != null) {
      where.add('(i.contact_ids_json LIKE ? OR i.contact_ids_json LIKE ? OR i.contact_ids_json LIKE ? OR i.contact_ids_json = ?)');
      args.add('[$contactNoteId,%');
      args.add('%,$contactNoteId,%');
      args.add('%,$contactNoteId]');
      args.add('[$contactNoteId]');
    }
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty) {
      final pat = '%$q%';
      where.add('''(
        LOWER(i.caption) LIKE ?
        OR LOWER(i.people) LIKE ?
        OR LOWER(i.objects) LIKE ?
        OR LOWER(i.actions) LIKE ?
        OR LOWER(i.object_properties) LIKE ?
        OR LOWER(COALESCE(i.category, '')) LIKE ?
        OR LOWER(COALESCE(i.properties_json, '')) LIKE ?
        OR LOWER(n.body) LIKE ?
      )''');
      for (int i = 0; i < 8; i++) {
        args.add(pat);
      }
    }

    final whereSql = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = await db.rawQuery('''
      SELECT i.*, n.body AS note_body
      FROM note_images i
      JOIN notes n ON n.id = i.note_id
      $whereSql
      ORDER BY i.created_at DESC, i.id DESC
      LIMIT ?
    ''', [...args, limit]);
    return rows.map(NoteImageModel.fromMap).toList();
  }

  Future<NoteImageModel> createPhotoNote({
    required File sourceFile,
    String caption = '',
    String mediaKind = 'photo', // 'photo', 'document', 'handwritten'
    String category = '',
    List<VisualProperty> properties = const [],
    String objects = '',
    String actions = '',
    List<int> contactNoteIds = const [],
    String extraPeople = '',
    int? existingNoteId,
    int? sectionId,
  }) async {
    final db = await _db;
    final linkedPeopleNames = await _resolveContactNames(contactNoteIds);
    final allPeople = [
      ...linkedPeopleNames,
      if (extraPeople.trim().isNotEmpty) extraPeople.trim(),
    ].join(', ');
    final propSummary = VisualProperty.toSearchableText(properties);

    int noteId;
    if (existingNoteId != null) {
      noteId = existingNoteId;
    } else {
      final kindEmoji = mediaKind == 'document'
          ? '📄'
          : (mediaKind == 'handwritten' ? '✍️' : '🖼️');
      final defaultTitle = mediaKind == 'document'
          ? 'Scanned Document'
          : (mediaKind == 'handwritten' ? 'Handwritten Note' : 'Photo Note');
      final lines = <String>[
        '$kindEmoji ${caption.trim().isEmpty ? defaultTitle : caption.trim()}',
        if (category.trim().isNotEmpty) '📂 ${category.trim()}',
        if (propSummary.isNotEmpty) '🎨 $propSummary',
        if (allPeople.isNotEmpty) '👥 $allPeople',
        if (objects.trim().isNotEmpty) '🔎 ${objects.trim()}',
      ];
      noteId = await createNote(
        body: lines.join('\n'),
        sectionId: sectionId,
        noteType: 'simple',
        icon: kindEmoji,
        tags: [mediaKind, if (category.trim().isNotEmpty) category.trim()].join(', '),
      );
    }

    final imagesDir = await _dbHelper.mediaDir('images');
    final ext = p.extension(sourceFile.path).isNotEmpty ? p.extension(sourceFile.path) : '.jpg';
    final filename = 'img_${_uuid.v4().replaceAll('-', '').substring(0, 12)}$ext';
    final dest = File(p.join(imagesDir.path, filename));
    await sourceFile.copy(dest.path);

    final now = utcNowIso();
    final suuid = _uuid.v4();
    final id = await db.insert('note_images', {
      'note_id': noteId,
      'filename': filename,
      'caption': caption.trim(),
      'people': allPeople,
      'objects': objects.trim(),
      'actions': actions.trim(),
      'object_properties': propSummary,
      'media_kind': mediaKind,
      'category': category.trim(),
      'properties_json': VisualProperty.encodeList(properties),
      'contact_ids_json': jsonEncode(contactNoteIds),
      'sort_order': 0,
      'created_at': now,
      'sync_uuid': suuid,
    });
    await db.update('notes', {'updated_at': now}, where: 'id = ?', whereArgs: [noteId]);

    return NoteImageModel(
      id: id,
      syncUuid: suuid,
      noteId: noteId,
      filename: filename,
      caption: caption.trim(),
      people: allPeople,
      objects: objects.trim(),
      actions: actions.trim(),
      objectProperties: propSummary,
      mediaKind: mediaKind,
      category: category.trim(),
      properties: properties,
      contactIds: contactNoteIds,
      createdAt: now,
    );
  }

  Future<void> updateImageMetadata({
    required int imageId,
    required String caption,
    required String mediaKind,
    required String category,
    required List<VisualProperty> properties,
    String objects = '',
    String actions = '',
    List<int> contactNoteIds = const [],
    String extraPeople = '',
  }) async {
    final db = await _db;
    final linkedPeopleNames = await _resolveContactNames(contactNoteIds);
    final allPeople = [
      ...linkedPeopleNames,
      if (extraPeople.trim().isNotEmpty) extraPeople.trim(),
    ].join(', ');
    final propSummary = VisualProperty.toSearchableText(properties);

    await db.update(
      'note_images',
      {
        'caption': caption.trim(),
        'media_kind': mediaKind,
        'category': category.trim(),
        'people': allPeople,
        'objects': objects.trim(),
        'actions': actions.trim(),
        'object_properties': propSummary,
        'properties_json': VisualProperty.encodeList(properties),
        'contact_ids_json': jsonEncode(contactNoteIds),
      },
      where: 'id = ?',
      whereArgs: [imageId],
    );
    final rows = await db.query('note_images', columns: ['note_id'], where: 'id = ?', whereArgs: [imageId], limit: 1);
    if (rows.isNotEmpty) {
      final nid = (rows.first['note_id'] as num).toInt();
      await db.update('notes', {'updated_at': utcNowIso()}, where: 'id = ?', whereArgs: [nid]);
    }
  }

  Future<void> replaceImageFile(int imageId, File newFile) async {
    final db = await _db;
    final rows = await db.query('note_images', columns: ['filename', 'note_id'], where: 'id = ?', whereArgs: [imageId], limit: 1);
    if (rows.isEmpty) return;
    final filename = (rows.first['filename'] as String?) ?? '';
    final noteId = (rows.first['note_id'] as num).toInt();
    if (filename.isEmpty) return;
    final imagesDir = await _dbHelper.mediaDir('images');
    final dest = File(p.join(imagesDir.path, filename));
    await newFile.copy(dest.path);
    await db.update('notes', {'updated_at': utcNowIso()}, where: 'id = ?', whereArgs: [noteId]);
  }

  Future<void> deleteImage(int imageId) async {
    final db = await _db;
    final rows = await db.query('note_images', columns: ['filename'], where: 'id = ?', whereArgs: [imageId], limit: 1);
    await db.delete('note_images', where: 'id = ?', whereArgs: [imageId]);
    if (rows.isNotEmpty) {
      final fn = (rows.first['filename'] as String?) ?? '';
      if (fn.isNotEmpty) {
        final imagesDir = await _dbHelper.mediaDir('images');
        final f = File(p.join(imagesDir.path, fn));
        if (await f.exists()) {
          try {
            await f.delete();
          } catch (_) {}
        }
      }
    }
  }

  Future<List<String>> listImageCategories() async {
    final db = await _db;
    final rows = await db.rawQuery(
      "SELECT DISTINCT TRIM(category) AS cat FROM note_images WHERE category IS NOT NULL AND TRIM(category) != '' ORDER BY cat ASC",
    );
    return rows.map((r) => (r['cat'] as String?) ?? '').where((e) => e.isNotEmpty).toList();
  }

  // ===========================================================================
  // 3. CONTACTS LINKING FOR PHOTOS & VIDEO MEMORIES
  // ===========================================================================

  Future<List<ContactRefModel>> listContactsForLinking() async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT cp.note_id,
        COALESCE(NULLIF(TRIM(cp.full_name), ''), n.body) AS full_name,
        cp.email,
        COALESCE((SELECT p.phone_number FROM contact_phones p WHERE p.contact_id = cp.id ORDER BY p.sort_order, p.id LIMIT 1), '') AS phone
      FROM contact_profiles cp
      JOIN notes n ON n.id = cp.note_id
      ORDER BY full_name COLLATE NOCASE ASC
    ''');
    return rows.map(ContactRefModel.fromMap).toList();
  }

  Future<ContactRefModel> createQuickContact({
    required String fullName,
    String phone = '',
  }) async {
    final cleanName = fullName.trim();
    final cleanPhone = phone.trim();
    final noteId = await createNote(
      body: cleanPhone.isEmpty ? cleanName : '$cleanName — $cleanPhone',
      noteType: 'contact',
      profileData: {
        'full_name': cleanName,
        'phones': [
          if (cleanPhone.isNotEmpty) {'label': 'Mobile', 'phone_number': cleanPhone},
        ],
      },
    );
    return ContactRefModel(noteId: noteId, fullName: cleanName, phone: cleanPhone);
  }

  Future<List<String>> _resolveContactNames(List<int> contactNoteIds) async {
    if (contactNoteIds.isEmpty) return const [];
    final db = await _db;
    final placeholders = List.filled(contactNoteIds.length, '?').join(',');
    final rows = await db.rawQuery(
      'SELECT full_name FROM contact_profiles WHERE note_id IN ($placeholders)',
      contactNoteIds,
    );
    return rows
        .map((r) => (r['full_name'] as String?)?.trim() ?? '')
        .where((e) => e.isNotEmpty)
        .toList();
  }

  // ===========================================================================
  // 4. RADIO AUDIO TIMESTAMP MARKERS (Second-by-Second Comments)
  // ===========================================================================

  Future<List<AudioMarkerModel>> listAudioMarkers(int audioId) async {
    final db = await _db;
    final rows = await db.query(
      'audio_markers',
      where: 'audio_id = ?',
      whereArgs: [audioId],
      orderBy: 'position_ms ASC, id ASC',
    );
    return rows.map(AudioMarkerModel.fromMap).toList();
  }

  Future<AudioMarkerModel> addAudioMarker({
    required int audioId,
    required int positionMs,
    required String comment,
  }) async {
    final db = await _db;
    final now = utcNowIso();
    final suuid = _uuid.v4();
    final safePos = positionMs < 0 ? 0 : positionMs;
    final id = await db.insert('audio_markers', {
      'audio_id': audioId,
      'position_ms': safePos,
      'comment': comment.trim(),
      'created_at': now,
      'updated_at': now,
      'sync_uuid': suuid,
    });
    return AudioMarkerModel(
      id: id,
      syncUuid: suuid,
      audioId: audioId,
      positionMs: safePos,
      comment: comment.trim(),
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> updateAudioMarker(
    int markerId, {
    int? positionMs,
    String? comment,
  }) async {
    final db = await _db;
    final values = <String, Object?>{'updated_at': utcNowIso()};
    if (positionMs != null) values['position_ms'] = positionMs < 0 ? 0 : positionMs;
    if (comment != null) values['comment'] = comment.trim();
    await db.update('audio_markers', values, where: 'id = ?', whereArgs: [markerId]);
  }

  Future<void> deleteAudioMarker(int markerId) async {
    final db = await _db;
    await db.delete('audio_markers', where: 'id = ?', whereArgs: [markerId]);
  }
}
