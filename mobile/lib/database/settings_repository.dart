import 'package:sqflite/sqflite.dart';

import '../config/app_config.dart';
import '../models/user_settings.dart';
import 'app_database.dart';

/// Stores the single settings row and the local (optional) user profile.
class SettingsRepository {
  SettingsRepository(this._database);

  static const int _settingsId = 1;

  final AppDatabase _database;

  Future<UserSettings> load() async {
    final db = await _database.database;
    final rows = await db.query('user_settings', where: 'id = ?', whereArgs: [_settingsId]);
    if (rows.isEmpty) {
      await _ensureUser(db);
      return const UserSettings();
    }
    return UserSettings.fromMap(rows.first);
  }

  Future<void> save(UserSettings settings) async {
    final db = await _database.database;
    final map = settings.toMap()..['id'] = _settingsId;
    await db.insert('user_settings', map, conflictAlgorithm: ConflictAlgorithm.replace);
    await db.update(
      'users',
      {'name': settings.userName, 'language': settings.language},
      where: 'id = ?',
      whereArgs: [AppConfig.guestUserId],
    );
  }

  Future<void> ensureGuestUser() async {
    final db = await _database.database;
    await _ensureUser(db);
  }

  Future<Map<String, Object?>?> loadUser() async {
    final db = await _database.database;
    final rows = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [AppConfig.guestUserId],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> _ensureUser(dynamic db) async {
    await db.insert(
      'users',
      {
        'id': AppConfig.guestUserId,
        'name': 'Guest',
        'language': 'en-US',
        'voice_preferences': '{"speed": 0.5, "volume": 1.0}',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }
}
