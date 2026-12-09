import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/utils/app_log.dart';

/// SQLite database. Everything the offline app needs lives here; the backend
/// is optional. A custom factory can be injected in tests.
class AppDatabase {
  AppDatabase({DatabaseFactory? factory, String? databasePath})
      : _factory = factory ?? databaseFactory,
        _requestedPath = databasePath;

  static const int schemaVersion = 1;
  static const String fileName = 'visionguide.db';

  final DatabaseFactory _factory;
  final String? _requestedPath;
  Database? _database;

  Future<Database> get database async {
    final existing = _database;
    if (existing != null && existing.isOpen) return existing;
    final path = _requestedPath ??
        p.join(await _factory.getDatabasesPath(), fileName);
    _database = await _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    return _database!;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE users (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        language TEXT NOT NULL DEFAULT 'en-US',
        voice_preferences TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE saved_routes (
        id TEXT PRIMARY KEY,
        route_name TEXT NOT NULL,
        starting_point TEXT NOT NULL DEFAULT '',
        distance_meters REAL NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE route_landmarks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        route_id TEXT NOT NULL,
        landmark_reference TEXT NOT NULL,
        relative_position TEXT NOT NULL DEFAULT '',
        sequence_number INTEGER NOT NULL DEFAULT 0,
        fingerprint TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        FOREIGN KEY (route_id) REFERENCES saved_routes (id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_landmarks_route ON route_landmarks (route_id, sequence_number)',
    );
    await db.execute('''
      CREATE TABLE user_settings (
        id INTEGER PRIMARY KEY,
        speech_speed REAL NOT NULL DEFAULT 0.5,
        speech_volume REAL NOT NULL DEFAULT 1.0,
        processing_mode TEXT,
        preferred_language TEXT NOT NULL DEFAULT 'en-US',
        user_name TEXT NOT NULL DEFAULT 'Guest',
        theme_mode TEXT NOT NULL DEFAULT 'dark',
        high_contrast INTEGER NOT NULL DEFAULT 1,
        text_scale REAL NOT NULL DEFAULT 1.0,
        cloud_ai_enabled INTEGER NOT NULL DEFAULT 0,
        save_landmark_images INTEGER NOT NULL DEFAULT 0,
        route_sync_enabled INTEGER NOT NULL DEFAULT 0,
        haptic_alerts INTEGER NOT NULL DEFAULT 1,
        voice_commands_enabled INTEGER NOT NULL DEFAULT 1,
        emergency_contact TEXT NOT NULL DEFAULT '',
        alerts_enabled INTEGER NOT NULL DEFAULT 1
      )
    ''');
    AppLog.debug('Database created at version $version');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    AppLog.warn('Database upgraded from $oldVersion to $newVersion');
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }
}
