import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

/// Manages the local SQLite database (`notebook.db`) with exact 34-table parity
/// with MOUSSAHAMDI Notebook Desktop 1.5.0 Gold, plus bidirectional USB sync
/// metadata (`sync_uuid`, `sync_tombstones`, `sync_state`, delete triggers).
class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  static const _uuid = Uuid();
  Database? _db;
  Directory? _dataDir;

  static const List<String> uuidTables = [
    'forum_sections',
    'notes',
    'note_comments',
    'note_images',
    'audio_attachments',
    'favorite_lists',
    'bio_templates',
    'video_reels',
    'audio_markers',
  ];

  static const List<String> mediaFolders = [
    'images',
    'covers',
    'audio',
    'videos',
    'map_tiles',
  ];

  Future<Directory> get dataDir async {
    if (_dataDir != null) return _dataDir!;
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'moussahamdi_notebook'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    for (final folder in mediaFolders) {
      final sub = Directory(p.join(dir.path, folder));
      if (!await sub.exists()) {
        await sub.create(recursive: true);
      }
    }
    _dataDir = dir;
    return dir;
  }

  Future<Directory> mediaDir(String folder) async {
    final root = await dataDir;
    final sub = Directory(p.join(root.path, folder));
    if (!await sub.exists()) {
      await sub.create(recursive: true);
    }
    return sub;
  }

  Future<String> get dbFilePath async {
    final root = await dataDir;
    return p.join(root.path, 'notebook.db');
  }

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    final dbPath = await dbFilePath;
    _db = await openDatabase(
      dbPath,
      version: 1,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        await db.execute('PRAGMA busy_timeout = 5000');
        await db.rawQuery('PRAGMA journal_mode = WAL');
        await db.execute('PRAGMA synchronous = NORMAL');
        await db.execute('PRAGMA cache_size = -16384');
      },
      onCreate: (db, version) async {
        await _createAllTables(db);
        await _ensureSyncSchema(db);
      },
      onOpen: (db) async {
        await _ensureSyncSchema(db);
      },
    );
    return _db!;
  }

  Future<void> _createAllTables(Database db) async {
    final statements = <String>[
      '''CREATE TABLE IF NOT EXISTS app_settings (
        key VARCHAR(80) PRIMARY KEY,
        value TEXT DEFAULT ''
      )''',
      '''CREATE TABLE IF NOT EXISTS forum_sections (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name VARCHAR(160) NOT NULL,
        description TEXT DEFAULT '',
        parent_id INTEGER REFERENCES forum_sections(id) ON DELETE SET NULL,
        accepts_notes BOOLEAN DEFAULT 1,
        icon VARCHAR(16) DEFAULT '📁',
        sort_order INTEGER DEFAULT 0,
        is_mandatory BOOLEAN DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_uuid VARCHAR(36)
      )''',
      '''CREATE TABLE IF NOT EXISTS notes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        section_id INTEGER REFERENCES forum_sections(id) ON DELETE SET NULL,
        note_type VARCHAR(24) DEFAULT 'simple',
        icon VARCHAR(16) DEFAULT '📝',
        body TEXT NOT NULL,
        tags VARCHAR(300) DEFAULT '',
        is_pinned BOOLEAN DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_uuid VARCHAR(36)
      )''',
      '''CREATE TABLE IF NOT EXISTS note_comments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
        icon VARCHAR(16) DEFAULT '💬',
        body TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_uuid VARCHAR(36)
      )''',
      '''CREATE TABLE IF NOT EXISTS note_images (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
        filename VARCHAR(260) NOT NULL,
        caption VARCHAR(200) DEFAULT '',
        people VARCHAR(300) DEFAULT '',
        objects VARCHAR(300) DEFAULT '',
        actions VARCHAR(300) DEFAULT '',
        object_properties VARCHAR(300) DEFAULT '',
        media_kind VARCHAR(32) DEFAULT 'photo',
        category VARCHAR(120) DEFAULT '',
        properties_json TEXT DEFAULT '[]',
        contact_ids_json TEXT DEFAULT '[]',
        sort_order INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        sync_uuid VARCHAR(36)
      )''',
      '''CREATE TABLE IF NOT EXISTS compound_note_links (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        source_note_id INTEGER NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
        target_note_id INTEGER NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
        relation_label VARCHAR(80) DEFAULT 'related',
        created_at TEXT NOT NULL
      )''',
      '''CREATE TABLE IF NOT EXISTS favorite_lists (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        parent_id INTEGER REFERENCES favorite_lists(id) ON DELETE CASCADE,
        node_kind VARCHAR(16) DEFAULT 'page',
        name VARCHAR(140) NOT NULL,
        icon VARCHAR(16) DEFAULT '📄',
        description TEXT DEFAULT '',
        sort_order INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_uuid VARCHAR(36)
      )''',
      '''CREATE TABLE IF NOT EXISTS favorite_list_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        list_id INTEGER NOT NULL REFERENCES favorite_lists(id) ON DELETE CASCADE,
        note_id INTEGER NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
        sort_order INTEGER DEFAULT 0,
        created_at TEXT NOT NULL
      )''',
      '''CREATE TABLE IF NOT EXISTS audio_attachments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
        comment_id INTEGER REFERENCES note_comments(id) ON DELETE CASCADE,
        filename VARCHAR(260) NOT NULL,
        title VARCHAR(200) DEFAULT '',
        icon VARCHAR(16) DEFAULT '',
        duration_ms INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        sync_uuid VARCHAR(36)
      )''',
      '''CREATE TABLE IF NOT EXISTS contact_profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL UNIQUE REFERENCES notes(id) ON DELETE CASCADE,
        full_name VARCHAR(180) DEFAULT '',
        email VARCHAR(200) DEFAULT '',
        home_address TEXT DEFAULT '',
        work_address TEXT DEFAULT '',
        latitude REAL,
        longitude REAL,
        notes TEXT DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )''',
      '''CREATE TABLE IF NOT EXISTS contact_phones (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        contact_id INTEGER NOT NULL REFERENCES contact_profiles(id) ON DELETE CASCADE,
        label VARCHAR(64) DEFAULT 'Mobile',
        phone_number VARCHAR(64) NOT NULL,
        sort_order INTEGER DEFAULT 0
      )''',
      '''CREATE TABLE IF NOT EXISTS contact_websites (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        contact_id INTEGER NOT NULL REFERENCES contact_profiles(id) ON DELETE CASCADE,
        label VARCHAR(80) DEFAULT 'Website',
        url VARCHAR(512) NOT NULL,
        sort_order INTEGER DEFAULT 0
      )''',
      '''CREATE TABLE IF NOT EXISTS location_profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL UNIQUE REFERENCES notes(id) ON DELETE CASCADE,
        geometry_type VARCHAR(24) DEFAULT 'point',
        address_text TEXT DEFAULT '',
        contact_note_id INTEGER REFERENCES notes(id) ON DELETE SET NULL,
        address_slot VARCHAR(24) DEFAULT 'none',
        notes TEXT DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )''',
      '''CREATE TABLE IF NOT EXISTS location_points (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        location_id INTEGER NOT NULL REFERENCES location_profiles(id) ON DELETE CASCADE,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        label VARCHAR(120) DEFAULT '',
        sort_order INTEGER DEFAULT 0
      )''',
      '''CREATE TABLE IF NOT EXISTS bookmark_profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL UNIQUE REFERENCES notes(id) ON DELETE CASCADE,
        url VARCHAR(1024) NOT NULL,
        site_name VARCHAR(160) DEFAULT '',
        notes_summary TEXT DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )''',
      '''CREATE TABLE IF NOT EXISTS citation_profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL UNIQUE REFERENCES notes(id) ON DELETE CASCADE,
        quote_text TEXT NOT NULL,
        source_kind VARCHAR(24) DEFAULT 'printed',
        reference_name VARCHAR(250) DEFAULT '',
        author VARCHAR(200) DEFAULT '',
        publication_year VARCHAR(32) DEFAULT '',
        source_url VARCHAR(1024) DEFAULT '',
        page_or_location VARCHAR(120) DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )''',
      '''CREATE TABLE IF NOT EXISTS citation_custom_details (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        citation_id INTEGER NOT NULL REFERENCES citation_profiles(id) ON DELETE CASCADE,
        field_name VARCHAR(120) NOT NULL,
        field_value VARCHAR(500) DEFAULT '',
        sort_order INTEGER DEFAULT 0
      )''',
      '''CREATE TABLE IF NOT EXISTS procedure_profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL UNIQUE REFERENCES notes(id) ON DELETE CASCADE,
        domain VARCHAR(32) DEFAULT 'general',
        default_splits INTEGER DEFAULT 1,
        summary_notes TEXT DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )''',
      '''CREATE TABLE IF NOT EXISTS procedure_ingredients (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        procedure_id INTEGER NOT NULL REFERENCES procedure_profiles(id) ON DELETE CASCADE,
        name VARCHAR(180) NOT NULL,
        quantity REAL DEFAULT 0.0,
        unit VARCHAR(64) DEFAULT '',
        split_parts INTEGER DEFAULT 1,
        notes VARCHAR(250) DEFAULT '',
        sort_order INTEGER DEFAULT 0
      )''',
      '''CREATE TABLE IF NOT EXISTS procedure_steps (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        procedure_id INTEGER NOT NULL REFERENCES procedure_profiles(id) ON DELETE CASCADE,
        instruction TEXT NOT NULL,
        duration_value REAL DEFAULT 0.0,
        duration_unit VARCHAR(16) DEFAULT 'minutes',
        sort_order INTEGER DEFAULT 0
      )''',
      '''CREATE TABLE IF NOT EXISTS appointment_profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL UNIQUE REFERENCES notes(id) ON DELETE CASCADE,
        linked_note_id INTEGER REFERENCES notes(id) ON DELETE SET NULL,
        start_at TEXT NOT NULL,
        end_at TEXT NOT NULL,
        is_all_day BOOLEAN DEFAULT 0,
        location_text VARCHAR(250) DEFAULT '',
        status VARCHAR(24) DEFAULT 'scheduled',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )''',
      '''CREATE TABLE IF NOT EXISTS currency_rates (
        code VARCHAR(12) PRIMARY KEY,
        rate_to_usd REAL NOT NULL DEFAULT 1.0,
        is_manual BOOLEAN DEFAULT 0,
        updated_at TEXT NOT NULL
      )''',
      '''CREATE TABLE IF NOT EXISTS bio_templates (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name VARCHAR(160) NOT NULL UNIQUE,
        domain VARCHAR(64) DEFAULT 'research',
        fields_json TEXT DEFAULT '[]',
        created_at TEXT NOT NULL,
        sync_uuid VARCHAR(36)
      )''',
      '''CREATE TABLE IF NOT EXISTS meter_profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL UNIQUE REFERENCES notes(id) ON DELETE CASCADE,
        meter_type VARCHAR(48) DEFAULT 'electricity',
        meter_number VARCHAR(120) DEFAULT '',
        unit VARCHAR(32) DEFAULT 'kWh',
        unit_price REAL DEFAULT 0.0,
        currency VARCHAR(12) DEFAULT 'EGP',
        notes TEXT DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )''',
      '''CREATE TABLE IF NOT EXISTS meter_readings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        meter_id INTEGER NOT NULL REFERENCES meter_profiles(id) ON DELETE CASCADE,
        reading_date VARCHAR(32) DEFAULT '',
        value REAL DEFAULT 0.0,
        note VARCHAR(250) DEFAULT '',
        sort_order INTEGER DEFAULT 0
      )''',
      '''CREATE TABLE IF NOT EXISTS product_profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL UNIQUE REFERENCES notes(id) ON DELETE CASCADE,
        category VARCHAR(120) DEFAULT '',
        brand VARCHAR(120) DEFAULT '',
        currency VARCHAR(12) DEFAULT 'EGP',
        notes TEXT DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )''',
      '''CREATE TABLE IF NOT EXISTS product_prices (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER NOT NULL REFERENCES product_profiles(id) ON DELETE CASCADE,
        store_name VARCHAR(160) DEFAULT '',
        price REAL DEFAULT 0.0,
        currency VARCHAR(12) DEFAULT 'EGP',
        price_date VARCHAR(32) DEFAULT '',
        note VARCHAR(250) DEFAULT '',
        sort_order INTEGER DEFAULT 0
      )''',
      '''CREATE TABLE IF NOT EXISTS product_specs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER NOT NULL REFERENCES product_profiles(id) ON DELETE CASCADE,
        spec_name VARCHAR(160) NOT NULL,
        spec_value VARCHAR(300) DEFAULT '',
        unit VARCHAR(32) DEFAULT '',
        sort_order INTEGER DEFAULT 0
      )''',
      '''CREATE TABLE IF NOT EXISTS comparison_profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL UNIQUE REFERENCES notes(id) ON DELETE CASCADE,
        display_currency VARCHAR(12) DEFAULT 'USD',
        summary_notes TEXT DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )''',
      '''CREATE TABLE IF NOT EXISTS comparison_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        comparison_id INTEGER NOT NULL REFERENCES comparison_profiles(id) ON DELETE CASCADE,
        product_note_id INTEGER REFERENCES notes(id) ON DELETE SET NULL,
        name VARCHAR(180) NOT NULL,
        price REAL DEFAULT 0.0,
        currency VARCHAR(12) DEFAULT 'USD',
        rating REAL DEFAULT 0.0,
        is_recommended BOOLEAN DEFAULT 0,
        sort_order INTEGER DEFAULT 0
      )''',
      '''CREATE TABLE IF NOT EXISTS comparison_rows (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        comparison_id INTEGER NOT NULL REFERENCES comparison_profiles(id) ON DELETE CASCADE,
        criterion VARCHAR(160) NOT NULL,
        values_json TEXT DEFAULT '[]',
        sort_order INTEGER DEFAULT 0
      )''',
      '''CREATE TABLE IF NOT EXISTS environment_profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL UNIQUE REFERENCES notes(id) ON DELETE CASCADE,
        env_kind VARCHAR(24) DEFAULT 'combined',
        measured_at VARCHAR(32) DEFAULT '',
        station_or_lab VARCHAR(200) DEFAULT '',
        location_note_id INTEGER REFERENCES notes(id) ON DELETE SET NULL,
        weather_json TEXT DEFAULT '{}',
        water_json TEXT DEFAULT '{}',
        soil_json TEXT DEFAULT '{}',
        custom_metrics_json TEXT DEFAULT '[]',
        notes TEXT DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )''',
      '''CREATE TABLE IF NOT EXISTS bio_profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL UNIQUE REFERENCES notes(id) ON DELETE CASCADE,
        experiment_code VARCHAR(120) DEFAULT '',
        replicate VARCHAR(64) DEFAULT '',
        species VARCHAR(160) DEFAULT '',
        stage VARCHAR(120) DEFAULT '',
        measured_at VARCHAR(32) DEFAULT '',
        template_name VARCHAR(160) DEFAULT '',
        location_note_id INTEGER REFERENCES notes(id) ON DELETE SET NULL,
        env_note_id INTEGER REFERENCES notes(id) ON DELETE SET NULL,
        procedure_note_id INTEGER REFERENCES notes(id) ON DELETE SET NULL,
        measurements_json TEXT DEFAULT '[]',
        notes TEXT DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )''',
      '''CREATE TABLE IF NOT EXISTS engineering_profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER NOT NULL UNIQUE REFERENCES notes(id) ON DELETE CASCADE,
        scale_unit VARCHAR(16) DEFAULT 'm',
        pixels_per_unit REAL DEFAULT 40.0,
        depth_or_height REAL DEFAULT 0.0,
        shape_3d VARCHAR(24) DEFAULT 'prism',
        sketch_json TEXT DEFAULT '{}',
        perimeter REAL DEFAULT 0.0,
        area REAL DEFAULT 0.0,
        volume REAL DEFAULT 0.0,
        notes TEXT DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )''',
      // Indexes matching Desktop performance profile
      'CREATE INDEX IF NOT EXISTS ix_notes_section_order ON notes (section_id, is_pinned, updated_at, id)',
      'CREATE INDEX IF NOT EXISTS ix_notes_order ON notes (is_pinned, updated_at, id)',
      'CREATE INDEX IF NOT EXISTS ix_notes_order_desc ON notes (is_pinned DESC, updated_at DESC, id DESC)',
      'CREATE INDEX IF NOT EXISTS ix_notes_type_order ON notes (note_type, is_pinned, updated_at, id)',
      'CREATE INDEX IF NOT EXISTS ix_notes_tags ON notes (tags)',
      'CREATE INDEX IF NOT EXISTS ix_sections_parent ON forum_sections (parent_id, sort_order, id)',
      'CREATE INDEX IF NOT EXISTS ix_comments_note ON note_comments (note_id, created_at, id)',
      'CREATE INDEX IF NOT EXISTS ix_images_note ON note_images (note_id, sort_order, id)',
      'CREATE INDEX IF NOT EXISTS ix_audio_note ON audio_attachments (note_id, created_at DESC, id DESC)',
      'CREATE UNIQUE INDEX IF NOT EXISTS uq_fav_list_note ON favorite_list_items (list_id, note_id)',
    ];

    for (final sql in statements) {
      await db.execute(sql);
    }
    await _ensureSuperAppTables(db);
  }

  Future<void> _ensureSuperAppTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS video_reels (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id INTEGER REFERENCES notes(id) ON DELETE SET NULL,
        filename VARCHAR(260) NOT NULL,
        caption TEXT DEFAULT '',
        category VARCHAR(120) DEFAULT 'general',
        duration_ms INTEGER DEFAULT 8000,
        people VARCHAR(400) DEFAULT '',
        objects VARCHAR(400) DEFAULT '',
        actions VARCHAR(400) DEFAULT '',
        object_properties TEXT DEFAULT '',
        properties_json TEXT DEFAULT '[]',
        contact_ids_json TEXT DEFAULT '[]',
        total_likes INTEGER DEFAULT 0,
        total_views INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_uuid VARCHAR(36)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS reel_daily_likes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        reel_id INTEGER NOT NULL REFERENCES video_reels(id) ON DELETE CASCADE,
        like_date VARCHAR(16) NOT NULL,
        created_at TEXT NOT NULL,
        UNIQUE(reel_id, like_date)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS reel_daily_views (
        reel_id INTEGER NOT NULL REFERENCES video_reels(id) ON DELETE CASCADE,
        view_date VARCHAR(16) NOT NULL,
        view_count INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL,
        PRIMARY KEY(reel_id, view_date)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS audio_markers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        audio_id INTEGER NOT NULL REFERENCES audio_attachments(id) ON DELETE CASCADE,
        position_ms INTEGER NOT NULL DEFAULT 0,
        comment TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_uuid VARCHAR(36)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS ix_reels_created ON video_reels (created_at DESC, id DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS ix_reel_likes_reel_date ON reel_daily_likes (reel_id, like_date)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS ix_reel_views_reel_date ON reel_daily_views (reel_id, view_date)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS ix_audio_markers_audio ON audio_markers (audio_id, position_ms ASC, id ASC)',
    );

    // Upgrade note_images safely for existing installations
    final imgCols = await db.rawQuery('PRAGMA table_info(note_images)');
    final imgColNames = imgCols.map((r) => r['name'] as String).toSet();
    if (!imgColNames.contains('media_kind')) {
      await db.execute("ALTER TABLE note_images ADD COLUMN media_kind VARCHAR(32) DEFAULT 'photo'");
    }
    if (!imgColNames.contains('category')) {
      await db.execute("ALTER TABLE note_images ADD COLUMN category VARCHAR(120) DEFAULT ''");
    }
    if (!imgColNames.contains('properties_json')) {
      await db.execute("ALTER TABLE note_images ADD COLUMN properties_json TEXT DEFAULT '[]'");
    }
    if (!imgColNames.contains('contact_ids_json')) {
      await db.execute("ALTER TABLE note_images ADD COLUMN contact_ids_json TEXT DEFAULT '[]'");
    }
  }

  Future<void> _ensureSyncSchema(Database db) async {
    await _ensureSuperAppTables(db);
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_tombstones (
        entity_table TEXT NOT NULL,
        sync_uuid TEXT NOT NULL,
        deleted_at TEXT NOT NULL,
        PRIMARY KEY (entity_table, sync_uuid)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_state (
        peer_id TEXT PRIMARY KEY,
        peer_name TEXT NOT NULL DEFAULT '',
        last_sync_at TEXT NOT NULL DEFAULT '',
        last_summary TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS ix_notes_order_desc ON notes (is_pinned DESC, updated_at DESC, id DESC)',
    );

    for (final table in uuidTables) {
      final cols = await db.rawQuery('PRAGMA table_info($table)');
      final colNames = cols.map((r) => r['name'] as String).toSet();
      if (!colNames.contains('sync_uuid')) {
        await db.execute('ALTER TABLE $table ADD COLUMN sync_uuid VARCHAR(36)');
      }
      if (table == 'audio_attachments' && !colNames.contains('icon')) {
        await db.execute("ALTER TABLE audio_attachments ADD COLUMN icon VARCHAR(16) DEFAULT ''");
      }
      await db.execute(
        'CREATE UNIQUE INDEX IF NOT EXISTS uq_${table}_sync_uuid '
        "ON $table (sync_uuid) WHERE sync_uuid IS NOT NULL AND sync_uuid != ''",
      );
      await db.execute('''
        UPDATE $table
        SET sync_uuid = lower(
          hex(randomblob(4)) || '-' ||
          hex(randomblob(2)) || '-4' ||
          substr(hex(randomblob(2)), 2) || '-' ||
          substr('89ab', abs(random()) % 4 + 1, 1) ||
          substr(hex(randomblob(2)), 2) || '-' ||
          hex(randomblob(6))
        )
        WHERE sync_uuid IS NULL OR sync_uuid = ''
      ''');
      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS trg_${table}_sync_delete
        AFTER DELETE ON $table
        WHEN OLD.sync_uuid IS NOT NULL AND OLD.sync_uuid != ''
        BEGIN
          INSERT OR REPLACE INTO sync_tombstones (entity_table, sync_uuid, deleted_at)
          VALUES ('$table', OLD.sync_uuid, strftime('%Y-%m-%dT%H:%M:%f+00:00', 'now'));
        END;
      ''');
    }
  }

  Future<String> getOrCreateDeviceId() async {
    final db = await database;
    final rows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: ['sync_device_id'],
    );
    if (rows.isNotEmpty && (rows.first['value'] as String?)?.isNotEmpty == true) {
      return rows.first['value'] as String;
    }
    final devId = 'mobile-${_uuid.v4().replaceAll('-', '').substring(0, 12)}';
    await db.insert(
      'app_settings',
      {'key': 'sync_device_id', 'value': devId},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return devId;
  }

  Future<File> createPreSyncBackup() async {
    final root = await dataDir;
    final backupsDir = Directory(p.join(root.path, 'backups'));
    if (!await backupsDir.exists()) {
      await backupsDir.create(recursive: true);
    }
    final ts = DateTime.now().toUtc().toIso8601String().replaceAll(RegExp(r'[:\-\.]'), '').substring(0, 15);
    final src = File(await dbFilePath);
    final dest = File(p.join(backupsDir.path, 'notebook_pre_sync_$ts.db'));
    if (await src.exists()) {
      await src.copy(dest.path);
    }
    // Keep last 5 backups
    final files = backupsDir
        .listSync()
        .whereType<File>()
        .where((f) => p.basename(f.path).startsWith('notebook_pre_sync_'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    if (files.length > 5) {
      for (final old in files.take(files.length - 5)) {
        try {
          await old.delete();
        } catch (_) {}
      }
    }
    return dest;
  }

  /// Atomically swap the active SQLite database file (used by Protocol v2 Binary Fast-Seed
  /// when initial sync exceeds 5,000 notes, preserving zero-copy speed & prebuilt indexes).
  Future<void> replaceDatabaseFile(File incomingFile) async {
    final targetPath = await dbFilePath;
    final existing = _db;
    _db = null;
    if (existing != null && existing.isOpen) {
      await existing.close();
    }
    for (final suffix in const ['-wal', '-shm', '-journal']) {
      final f = File('$targetPath$suffix');
      if (await f.exists()) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
    final targetFile = File(targetPath);
    if (await targetFile.exists()) {
      await targetFile.delete();
    }
    await incomingFile.rename(targetPath);
    // Reopen to verify schema/WAL and refresh handle
    await database;
  }
}
