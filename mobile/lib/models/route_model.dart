import 'dart:convert';

/// A visual landmark stored along a recorded route.
class RouteLandmark {
  const RouteLandmark({
    this.id,
    required this.routeId,
    required this.reference,
    required this.sequenceNumber,
    required this.x,
    required this.y,
    required this.heading,
    required this.fingerprint,
    this.notes = '',
  });

  final int? id;
  final String routeId;
  final String reference;
  final int sequenceNumber;

  /// Local metric position (meters) from the route start.
  final double x;
  final double y;
  final double heading;
  final String fingerprint;
  final String notes;

  Map<String, Object?> toMap() => {
        'id': id,
        'route_id': routeId,
        'landmark_reference': reference,
        'relative_position': jsonEncode({'x': x, 'y': y, 'heading': heading}),
        'sequence_number': sequenceNumber,
        'fingerprint': fingerprint,
        'notes': notes,
      };

  factory RouteLandmark.fromMap(Map<String, Object?> map) {
    double x = 0;
    double y = 0;
    double heading = 0;
    final raw = map['relative_position'];
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        x = (decoded['x'] as num?)?.toDouble() ?? 0;
        y = (decoded['y'] as num?)?.toDouble() ?? 0;
        heading = (decoded['heading'] as num?)?.toDouble() ?? 0;
      } catch (_) {
        // Older rows stored a plain word such as "front"; keep the default.
      }
    }
    return RouteLandmark(
      id: map['id'] as int?,
      routeId: map['route_id'] as String,
      reference: map['landmark_reference'] as String? ?? 'landmark',
      sequenceNumber: (map['sequence_number'] as int?) ?? 0,
      x: x,
      y: y,
      heading: heading,
      fingerprint: map['fingerprint'] as String? ?? '',
      notes: map['notes'] as String? ?? '',
    );
  }

  RouteLandmark copyWith({int? id, String? reference, String? notes}) => RouteLandmark(
        id: id ?? this.id,
        routeId: routeId,
        reference: reference ?? this.reference,
        sequenceNumber: sequenceNumber,
        x: x,
        y: y,
        heading: heading,
        fingerprint: fingerprint,
        notes: notes ?? this.notes,
      );
}

/// A recorded indoor route. All data is local unless the user explicitly
/// enables optional cloud synchronisation.
class SavedRoute {
  const SavedRoute({
    required this.id,
    required this.name,
    required this.startingPoint,
    required this.createdAt,
    required this.updatedAt,
    this.distanceMeters = 0,
    this.landmarks = const [],
  });

  final String id;
  final String name;
  final String startingPoint;
  final DateTime createdAt;
  final DateTime updatedAt;
  final double distanceMeters;
  final List<RouteLandmark> landmarks;

  int get landmarkCount => landmarks.length;

  SavedRoute copyWith({
    String? name,
    String? startingPoint,
    DateTime? updatedAt,
    double? distanceMeters,
    List<RouteLandmark>? landmarks,
  }) =>
      SavedRoute(
        id: id,
        name: name ?? this.name,
        startingPoint: startingPoint ?? this.startingPoint,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        distanceMeters: distanceMeters ?? this.distanceMeters,
        landmarks: landmarks ?? this.landmarks,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'route_name': name,
        'starting_point': startingPoint,
        'distance_meters': distanceMeters,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };

  Map<String, Object?> toSyncJson() => {
        'id': id,
        'route_name': name,
        'starting_point': startingPoint,
        'distance_meters': distanceMeters,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'landmarks': landmarks
            .map((landmark) => {
                  'landmark_reference': landmark.reference,
                  'relative_position':
                      jsonEncode({'x': landmark.x, 'y': landmark.y, 'heading': landmark.heading}),
                  'sequence_number': landmark.sequenceNumber,
                  'fingerprint': landmark.fingerprint,
                })
            .toList(),
      };

  factory SavedRoute.fromMap(Map<String, Object?> map, {List<RouteLandmark> landmarks = const []}) =>
      SavedRoute(
        id: map['id'] as String,
        name: map['route_name'] as String? ?? 'Unnamed route',
        startingPoint: map['starting_point'] as String? ?? '',
        distanceMeters: (map['distance_meters'] as num?)?.toDouble() ?? 0,
        createdAt: DateTime.tryParse(map['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        updatedAt: DateTime.tryParse(map['updated_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        landmarks: landmarks,
      );
}
