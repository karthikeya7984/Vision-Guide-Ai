import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:visionguide_ai/database/app_database.dart';
import 'package:visionguide_ai/database/route_repository.dart';
import 'package:visionguide_ai/database/settings_repository.dart';
import 'package:visionguide_ai/models/route_model.dart';
import 'package:visionguide_ai/models/user_settings.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase database;

  setUp(() {
    database = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
  });

  tearDown(() async {
    await database.close();
  });

  SavedRoute sampleRoute({String id = 'route-1', String name = 'Kitchen to bedroom'}) {
    final now = DateTime(2026, 1, 2, 9, 30);
    return SavedRoute(
      id: id,
      name: name,
      startingPoint: 'Kitchen door',
      createdAt: now,
      updatedAt: now,
      distanceMeters: 12.5,
      landmarks: [
        RouteLandmark(
          routeId: id,
          reference: 'Start point',
          sequenceNumber: 0,
          x: 0,
          y: 0,
          heading: 0,
          fingerprint: '00000000000000ff',
        ),
        RouteLandmark(
          routeId: id,
          reference: 'Table',
          sequenceNumber: 1,
          x: 1.2,
          y: 3.4,
          heading: 25,
          fingerprint: 'ff00000000000000',
        ),
      ],
    );
  }

  test('saves and reads a route with landmarks', () async {
    final repository = RouteRepository(database);
    await repository.saveRoute(sampleRoute());

    final routes = await repository.listRoutes();
    expect(routes, hasLength(1));
    expect(routes.first.name, 'Kitchen to bedroom');
    expect(routes.first.landmarks, hasLength(2));
    expect(routes.first.landmarks[1].reference, 'Table');
    expect(routes.first.landmarks[1].x, closeTo(1.2, 0.001));
    expect(routes.first.distanceMeters, closeTo(12.5, 0.001));
  });

  test('renames a route', () async {
    final repository = RouteRepository(database);
    await repository.saveRoute(sampleRoute());
    await repository.renameRoute('route-1', 'Evening route');
    final route = await repository.getRoute('route-1');
    expect(route!.name, 'Evening route');
  });

  test('deletes a route and its landmarks', () async {
    final repository = RouteRepository(database);
    await repository.saveRoute(sampleRoute());
    final deleted = await repository.deleteRoute('route-1');
    expect(deleted, 1);
    expect(await repository.listRoutes(), isEmpty);
    final db = await database.database;
    final landmarks = await db.query('route_landmarks');
    expect(landmarks, isEmpty);
  });

  test('saving the same route twice replaces its landmarks', () async {
    final repository = RouteRepository(database);
    await repository.saveRoute(sampleRoute());
    final updated = sampleRoute(name: 'Renamed');
    await repository.saveRoute(updated);
    final routes = await repository.listRoutes();
    expect(routes, hasLength(1));
    expect(routes.first.name, 'Renamed');
    expect(routes.first.landmarks, hasLength(2));
  });

  test('settings are persisted and loaded', () async {
    final repository = SettingsRepository(database);
    final initial = await repository.load();
    expect(initial.language, 'en-US');

    await repository.save(
      initial.copyWith(
        language: 'de-DE',
        speechSpeed: 0.8,
        speechVolume: 0.6,
        processingModeOverride: 'lite',
        cloudAiEnabled: true,
        emergencyContact: '+15550100',
      ),
    );

    final loaded = await repository.load();
    expect(loaded.language, 'de-DE');
    expect(loaded.speechSpeed, 0.8);
    expect(loaded.processingModeOverride, 'lite');
    expect(loaded.cloudAiEnabled, isTrue);
    expect(loaded.emergencyContact, '+15550100');
  });

  test('guest user exists after the first load', () async {
    final repository = SettingsRepository(database);
    await repository.load();
    final user = await repository.loadUser();
    expect(user, isNotNull);
    expect(user!['id'], 'guest');
  });

  test('settings round trip keeps alert preferences', () {
    const settings = UserSettings(
      alertsEnabled: false,
      hapticAlerts: false,
      voiceCommandsEnabled: false,
      highContrast: true,
      textScale: 1.3,
    );
    final restored = UserSettings.fromMap(settings.toMap());
    expect(restored.alertsEnabled, isFalse);
    expect(restored.hapticAlerts, isFalse);
    expect(restored.voiceCommandsEnabled, isFalse);
    expect(restored.textScale, 1.3);
  });
}
