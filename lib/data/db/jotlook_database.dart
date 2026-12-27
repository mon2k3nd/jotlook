import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/jotlook_space.dart';

class JotlookDatabase {
  JotlookDatabase._();

  static const int schemaVersion = 9;
  static const String dbFileName = 'jotlook.db';

  static Future<Database> open({String? customPath}) async {
    final dbPath = customPath ?? p.join(await getDatabasesPath(), dbFileName);
    return openDatabase(
      dbPath,
      version: schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await _createSchemaV9(db);
        await _seedDefaultJourneys(db);
        await _seedDefaultSpace(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        await runMigrations(db, oldVersion: oldVersion, newVersion: newVersion);
      },
    );
  }

  /// Idempotent, non-destructive migration pipeline (safe to re-run if
  /// interrupted mid-upgrade — directly verified by acceptance test T02).
  static Future<void> runMigrations(
    Database db, {
    required int oldVersion,
    required int newVersion,
  }) async {
    if (oldVersion < 2) {
      await _addColumnIfMissing(
        db,
        table: 'journeys',
        column: 'icon_name',
        definition: "TEXT NOT NULL DEFAULT 'sparkles'",
      );
      await db.update(
        'journeys',
        {'icon_name': 'utensils'},
        where: 'id = ?',
        whereArgs: ['journey_food'],
      );
      await db.update(
        'journeys',
        {'icon_name': 'plane'},
        where: 'id = ?',
        whereArgs: ['journey_travel'],
      );
      await db.update(
        'journeys',
        {'icon_name': 'dumbbell'},
        where: 'id = ?',
        whereArgs: ['journey_workout'],
      );
      await db.update(
        'journeys',
        {'icon_name': 'heart'},
        where: 'id = ?',
        whereArgs: ['journey_memory'],
      );
    }
    if (oldVersion < 3) {
      await _addColumnIfMissing(
        db,
        table: 'moments',
        column: 'blob_spec_json',
        definition: 'TEXT',
      );
      await _addColumnIfMissing(
        db,
        table: 'moments',
        column: 'camera_lens',
        definition: 'TEXT',
      );
      await _addColumnIfMissing(
        db,
        table: 'moments',
        column: 'zoom_ratio',
        definition: 'REAL',
      );
      await _addColumnIfMissing(
        db,
        table: 'moments',
        column: 'flash_mode',
        definition: 'TEXT',
      );
      await _addColumnIfMissing(
        db,
        table: 'moments',
        column: 'device_gallery_uri',
        definition: 'TEXT',
      );
    }
    if (oldVersion < 4) {
      await _addColumnIfMissing(
        db,
        table: 'moments',
        column: 'audio_path',
        definition: 'TEXT',
      );
      await _addColumnIfMissing(
        db,
        table: 'moments',
        column: 'unlock_at',
        definition: 'INTEGER',
      );
      await _addColumnIfMissing(
        db,
        table: 'moments',
        column: 'dominant_color',
        definition: 'INTEGER',
      );
    }
    if (oldVersion < 5) {
      await _addColumnIfMissing(
        db,
        table: 'moments',
        column: 'video_path',
        definition: 'TEXT',
      );
    }
    if (oldVersion < 6) {
      await _upgradeToV6(db);
    }
    if (oldVersion < 7) {
      await _upgradeToV7(db);
    }
    if (oldVersion < 8) {
      await _upgradeToV8(db);
    }
    if (oldVersion < 9) {
      await _upgradeToV9(db);
    }
  }

  static Future<void> _addColumnIfMissing(
    Database db, {
    required String table,
    required String column,
    required String definition,
  }) async {
    final cols = await db.rawQuery('PRAGMA table_info($table)');
    final exists = cols.any((r) => r['name'] == column);
    if (!exists) {
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  static Future<void> _upgradeToV6(Database db) async {
    await _addColumnIfMissing(
      db,
      table: 'moments',
      column: 'deleted_at',
      definition: 'INTEGER',
    );
    await _addColumnIfMissing(
      db,
      table: 'moments',
      column: 'is_favorite',
      definition: 'INTEGER NOT NULL DEFAULT 0',
    );
    await _addColumnIfMissing(
      db,
      table: 'moments',
      column: 'mood_level',
      definition: 'INTEGER',
    );
    await _addColumnIfMissing(
      db,
      table: 'moments',
      column: 'tz_offset_minutes',
      definition: 'INTEGER',
    );
    await _addColumnIfMissing(
      db,
      table: 'moments',
      column: 'source',
      definition: "TEXT NOT NULL DEFAULT 'camera'",
    );
    await _addColumnIfMissing(
      db,
      table: 'moments',
      column: 'storage_state',
      definition: "TEXT NOT NULL DEFAULT 'committed'",
    );
    await _addColumnIfMissing(
      db,
      table: 'moments',
      column: 'focal_x',
      definition: 'REAL NOT NULL DEFAULT 0.5',
    );
    await _addColumnIfMissing(
      db,
      table: 'moments',
      column: 'focal_y',
      definition: 'REAL NOT NULL DEFAULT 0.5',
    );
    await _addColumnIfMissing(
      db,
      table: 'moments',
      column: 'hide_from_memories',
      definition: 'INTEGER NOT NULL DEFAULT 0',
    );

    await _createSpacesAndRecoveryTables(db);
    await _seedDefaultSpace(db);

    // Backfill all existing moments into default space cleanly via INSERT OR IGNORE
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await db.execute(
      '''
      INSERT OR IGNORE INTO space_moments (space_id, moment_id, is_day_cover, added_at)
      SELECT ?, id, is_day_cover, ? FROM moments
      ''',
      [JotlookSpace.defaultSpaceId, now],
    );
  }

  static Future<void> _createSpacesAndRecoveryTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS spaces (
        id TEXT PRIMARY KEY,
        kind TEXT NOT NULL,
        name TEXT NOT NULL,
        cover_path TEXT,
        anchor_date TEXT,
        secondary_date TEXT,
        timezone_id TEXT,
        config_json TEXT NOT NULL DEFAULT '{}',
        sort_order INTEGER NOT NULL DEFAULT 0,
        is_archived INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS space_moments (
        space_id TEXT NOT NULL REFERENCES spaces(id) ON DELETE CASCADE,
        moment_id TEXT NOT NULL REFERENCES moments(id) ON DELETE CASCADE,
        is_day_cover INTEGER NOT NULL DEFAULT 0,
        trip_order INTEGER,
        added_at INTEGER NOT NULL,
        PRIMARY KEY (space_id, moment_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS pending_writes (
        moment_id TEXT PRIMARY KEY,
        stage TEXT NOT NULL,
        temp_path TEXT,
        payload_json TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_moments_deleted_at ON moments(deleted_at)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_moments_favorite ON moments(is_favorite)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_space_moments_space ON space_moments(space_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_space_moments_moment ON space_moments(moment_id)',
    );
  }

  static Future<void> _upgradeToV7(Database db) async {
    await _addColumnIfMissing(
      db,
      table: 'moments',
      column: 'dna_json',
      definition: 'TEXT',
    );
    await _addColumnIfMissing(
      db,
      table: 'moments',
      column: 'audio_rms',
      definition: 'REAL',
    );
    await _addColumnIfMissing(
      db,
      table: 'moments',
      column: 'audio_centroid',
      definition: 'REAL',
    );
    await _addColumnIfMissing(
      db,
      table: 'moments',
      column: 'blur_score',
      definition: 'REAL',
    );
    await _addColumnIfMissing(
      db,
      table: 'moments',
      column: 'perceptual_hash',
      definition: 'TEXT',
    );
    await _addColumnIfMissing(
      db,
      table: 'moments',
      column: 'ocr_text',
      definition: 'TEXT',
    );
    await _createV7ExtensionTables(db);
  }

  static Future<void> _createV7ExtensionTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS memory_chains (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        cover_moment_id TEXT,
        space_id TEXT,
        color_hex TEXT NOT NULL DEFAULT '#FF2D22',
        start_date_ymd TEXT,
        end_date_ymd TEXT,
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS memory_chain_items (
        chain_id TEXT NOT NULL REFERENCES memory_chains(id) ON DELETE CASCADE,
        moment_id TEXT NOT NULL REFERENCES moments(id) ON DELETE CASCADE,
        sort_order INTEGER NOT NULL DEFAULT 0,
        is_milestone INTEGER NOT NULL DEFAULT 0,
        added_at INTEGER NOT NULL,
        PRIMARY KEY (chain_id, moment_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS memory_fusions (
        id TEXT PRIMARY KEY,
        kind TEXT NOT NULL,
        title TEXT NOT NULL,
        moment_ids_json TEXT NOT NULL,
        linked_chain_id TEXT,
        created_at INTEGER NOT NULL,
        undone_at INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS memory_reflections (
        id TEXT PRIMARY KEY,
        moment_id TEXT NOT NULL REFERENCES moments(id) ON DELETE CASCADE,
        body TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS backup_records (
        id TEXT PRIMARY KEY,
        kind TEXT NOT NULL,
        base_backup_id TEXT,
        file_name TEXT NOT NULL,
        moment_count INTEGER NOT NULL DEFAULT 0,
        checksum_sha256 TEXT NOT NULL,
        encrypted INTEGER NOT NULL DEFAULT 0,
        verified INTEGER NOT NULL DEFAULT 0,
        location_hint TEXT NOT NULL DEFAULT 'device',
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_chain_items_chain ON memory_chain_items(chain_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_chain_items_moment ON memory_chain_items(moment_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_reflections_moment ON memory_reflections(moment_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_backup_records_created ON backup_records(created_at)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_moments_active_created ON moments(deleted_at, created_at DESC)',
    );
  }

  static Future<void> _upgradeToV8(Database db) async {
    await _addColumnIfMissing(
      db,
      table: 'moments',
      column: 'original_image_path',
      definition: 'TEXT',
    );
  }

  static Future<void> _upgradeToV9(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS time_capsules (
        id TEXT PRIMARY KEY,
        moment_id TEXT NOT NULL REFERENCES moments(id) ON DELETE CASCADE,
        space_id TEXT NOT NULL DEFAULT 'space_default',
        message TEXT NOT NULL DEFAULT '',
        unlock_at INTEGER NOT NULL,
        notify_enabled INTEGER NOT NULL DEFAULT 0,
        opened_at INTEGER,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS then_now_pairs (
        id TEXT PRIMARY KEY,
        then_moment_id TEXT NOT NULL,
        now_moment_id TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_time_capsules_unlock ON time_capsules(unlock_at)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_time_capsules_moment ON time_capsules(moment_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_then_now_then ON then_now_pairs(then_moment_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_then_now_now ON then_now_pairs(now_moment_id)',
    );
  }

  static Future<void> _createSchemaV9(Database db) async {
    await _createSchemaV6(db);
    await _upgradeToV7(db);
    await _upgradeToV8(db);
    await _upgradeToV9(db);
  }

  static Future<void> _createSchemaV6(Database db) async {
    await db.execute('''
      CREATE TABLE journeys (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        color_hex TEXT NOT NULL,
        icon_name TEXT NOT NULL DEFAULT 'sparkles',
        enable_ghost_overlay INTEGER NOT NULL DEFAULT 0,
        extra_fields TEXT NOT NULL DEFAULT '[]',
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE moments (
        id TEXT PRIMARY KEY,
        created_at INTEGER NOT NULL,
        local_date TEXT NOT NULL,
        caption TEXT NOT NULL DEFAULT '',
        image_path TEXT NOT NULL,
        thumb_path TEXT NOT NULL,
        mood_id TEXT,
        journey_id TEXT REFERENCES journeys(id) ON DELETE SET NULL,
        lat REAL,
        lng REAL,
        location_label TEXT,
        hide_location INTEGER NOT NULL DEFAULT 0,
        rating INTEGER,
        cost REAL,
        metric_value REAL,
        is_day_cover INTEGER NOT NULL DEFAULT 0,
        blob_spec_json TEXT,
        camera_lens TEXT,
        zoom_ratio REAL,
        flash_mode TEXT,
        device_gallery_uri TEXT,
        audio_path TEXT,
        video_path TEXT,
        unlock_at INTEGER,
        dominant_color INTEGER,
        deleted_at INTEGER,
        is_favorite INTEGER NOT NULL DEFAULT 0,
        mood_level INTEGER,
        tz_offset_minutes INTEGER,
        source TEXT NOT NULL DEFAULT 'camera',
        storage_state TEXT NOT NULL DEFAULT 'committed',
        focal_x REAL NOT NULL DEFAULT 0.5,
        focal_y REAL NOT NULL DEFAULT 0.5,
        hide_from_memories INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_moments_local_date ON moments(local_date)',
    );
    await db.execute(
      'CREATE INDEX idx_moments_created_at ON moments(created_at)',
    );
    await db.execute(
      'CREATE INDEX idx_moments_journey_id ON moments(journey_id)',
    );

    await _createSpacesAndRecoveryTables(db);
  }

  static Future<void> _seedDefaultSpace(Database db) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await db.insert(
      'spaces',
      {
        'id': JotlookSpace.defaultSpaceId,
        'kind': JotlookSpaceKind.soul.name,
        'name': 'Góc Lặng',
        'cover_path': null,
        'anchor_date': null,
        'secondary_date': null,
        'timezone_id': null,
        'config_json': '{}',
        'sort_order': 0,
        'is_archived': 0,
        'created_at': now,
        'updated_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  static Future<void> _seedDefaultJourneys(Database db) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final defaults = [
      {
        'id': 'journey_food',
        'name': 'Ăn uống',
        'color_hex': '#E07853',
        'icon_name': '3d:🍜',
        'enable_ghost_overlay': 0,
        'extra_fields': '["rating","cost"]',
        'sort_order': 0,
        'created_at': now,
      },
      {
        'id': 'journey_travel',
        'name': 'Du lịch',
        'color_hex': '#5E9FC6',
        'icon_name': '3d:✈️',
        'enable_ghost_overlay': 0,
        'extra_fields': '[]',
        'sort_order': 1,
        'created_at': now,
      },
      {
        'id': 'journey_workout',
        'name': 'Tập luyện',
        'color_hex': '#68A37D',
        'icon_name': '3d:🏋️',
        'enable_ghost_overlay': 0,
        'extra_fields': '["metric"]',
        'sort_order': 2,
        'created_at': now,
      },
      {
        'id': 'journey_memory',
        'name': 'Kỷ niệm',
        'color_hex': '#D17A8A',
        'icon_name': '3d:🫶',
        'enable_ghost_overlay': 0,
        'extra_fields': '[]',
        'sort_order': 3,
        'created_at': now,
      },
    ];
    for (final row in defaults) {
      await db.insert(
        'journeys',
        row,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
  }
}
