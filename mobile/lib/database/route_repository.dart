import 'package:sqflite/sqflite.dart';

import '../models/route_model.dart';
import 'app_database.dart';

/// Local storage for recorded routes and their landmarks.
class RouteRepository {
  RouteRepository(this._database);

  final AppDatabase _database;

  Future<List<SavedRoute>> listRoutes() async {
    final db = await _database.database;
    final rows = await db.query('saved_routes', orderBy: 'updated_at DESC');
    final result = <SavedRoute>[];
    for (final row in rows) {
      final landmarks = await _landmarksFor(db, row['id'] as String);
      result.add(SavedRoute.fromMap(row, landmarks: landmarks));
    }
    return result;
  }

  Future<SavedRoute?> getRoute(String id) async {
    final db = await _database.database;
    final rows = await db.query('saved_routes', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return SavedRoute.fromMap(rows.first, landmarks: await _landmarksFor(db, id));
  }

  Future<void> saveRoute(SavedRoute route) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.insert(
        'saved_routes',
        route.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.delete('route_landmarks', where: 'route_id = ?', whereArgs: [route.id]);
      for (final landmark in route.landmarks) {
        await txn.insert('route_landmarks', {
          'route_id': route.id,
          'landmark_reference': landmark.reference,
          'relative_position':
              '{"x": ${landmark.x}, "y": ${landmark.y}, "heading": ${landmark.heading}}',
          'sequence_number': landmark.sequenceNumber,
          'fingerprint': landmark.fingerprint,
          'notes': landmark.notes,
        });
      }
    });
  }

  Future<void> renameRoute(String id, String newName) async {
    final db = await _database.database;
    await db.update(
      'saved_routes',
      {'route_name': newName, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteRoute(String id) async {
    final db = await _database.database;
    await db.delete('route_landmarks', where: 'route_id = ?', whereArgs: [id]);
    return db.delete('saved_routes', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> countRoutes() async {
    final db = await _database.database;
    final result = await db.rawQuery('SELECT COUNT(*) AS total FROM saved_routes');
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<List<RouteLandmark>> _landmarksFor(DatabaseExecutor db, String routeId) async {
    final rows = await db.query(
      'route_landmarks',
      where: 'route_id = ?',
      whereArgs: [routeId],
      orderBy: 'sequence_number ASC',
    );
    return rows.map(RouteLandmark.fromMap).toList();
  }
}
