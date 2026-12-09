import { randomUUID } from 'node:crypto';
import { Router } from 'express';
import { asyncHandler } from '../async-handler.js';
import { query } from '../db.js';
import { AppError } from '../errors.js';
import { isRecord, isUuid } from '../validation.js';

export const routesRouter = Router();

type RouteRow = {
  id: string;
  name: string;
  notes: string | null;
  created_at: string;
  environment_id?: string | null;
  point_count?: string;
};

type PointRow = {
  seq: number;
  latitude: number;
  longitude: number;
  heading: number | null;
  recorded_at: string;
};

function isFiniteNumber(value: unknown): value is number {
  return typeof value === 'number' && Number.isFinite(value);
}

function readPoint(raw: unknown, index: number) {
  const number = index + 1;
  if (!isRecord(raw)) {
    throw new AppError(400, 'BAD_POINT', `Point ${number} must be an object with latitude and longitude.`);
  }

  const { latitude, longitude, heading } = raw;

  if (!isFiniteNumber(latitude) || latitude < -90 || latitude > 90) {
    throw new AppError(
      400,
      'BAD_POINT',
      `Point ${number} needs a latitude from -90 to 90.`,
    );
  }
  if (!isFiniteNumber(longitude) || longitude < -180 || longitude > 180) {
    throw new AppError(
      400,
      'BAD_POINT',
      `Point ${number} needs a longitude from -180 to 180.`,
    );
  }
  if (heading !== undefined && heading !== null && !isFiniteNumber(heading)) {
    throw new AppError(
      400,
      'BAD_POINT',
      `Point ${number} has a heading that is not a number. Send a number from 0 to 360, or null.`,
    );
  }
  if (isFiniteNumber(heading) && (heading < 0 || heading > 360)) {
    throw new AppError(
      400,
      'BAD_POINT',
      `Point ${number} has a heading outside 0 to 360.`,
    );
  }

  return {
    latitude,
    longitude,
    heading: isFiniteNumber(heading) ? heading : null,
  };
}

function readRouteId(value: unknown): string {
  if (!isUuid(value)) {
    throw new AppError(400, 'BAD_ID', 'The route id is not a valid id.');
  }
  return value;
}

/** Distance between two points in metres. */
function distanceMeters(
  a: { latitude: number; longitude: number },
  b: { latitude: number; longitude: number },
): number {
  const earthRadius = 6_371_000;
  const toRadians = (degrees: number) => (degrees * Math.PI) / 180;
  const deltaLat = toRadians(b.latitude - a.latitude);
  const deltaLon = toRadians(b.longitude - a.longitude);
  const latA = toRadians(a.latitude);
  const latB = toRadians(b.latitude);

  const h =
    Math.sin(deltaLat / 2) ** 2 +
    Math.cos(latA) * Math.cos(latB) * Math.sin(deltaLon / 2) ** 2;

  return 2 * earthRadius * Math.asin(Math.sqrt(h));
}

function totalDistance(points: PointRow[]): number {
  let metres = 0;
  for (let index = 1; index < points.length; index += 1) {
    metres += distanceMeters(points[index - 1], points[index]);
  }
  return Math.round(metres);
}

routesRouter.get(
  '/',
  asyncHandler(async (_request, response) => {
    const rows = await query<RouteRow>(
      `SELECT r.id, r.name, r.notes, r.created_at, r.environment_id,
              COUNT(p.id)::text AS point_count
       FROM routes r
       LEFT JOIN route_points p ON p.route_id = r.id
       GROUP BY r.id
       ORDER BY r.created_at DESC`,
    );

    response.json({
      routes: rows.map((row) => ({
        id: row.id,
        name: row.name,
        notes: row.notes,
        createdAt: row.created_at,
        environmentId: row.environment_id ?? null,
        pointCount: Number(row.point_count ?? 0),
      })),
    });
  }),
);

routesRouter.post(
  '/',
  asyncHandler(async (request, response) => {
    const name = typeof request.body?.name === 'string' ? request.body.name.trim() : '';
    const notes = typeof request.body?.notes === 'string' ? request.body.notes.trim() : null;

    if (!name || name.length > 120) {
      throw new AppError(400, 'BAD_NAME', 'Give the route a name of 1 to 120 characters.');
    }
    if (notes && notes.length > 500) {
      throw new AppError(400, 'BAD_NOTES', 'Keep the notes to 500 characters or fewer.');
    }

    const rawEnvironmentId = request.body?.environmentId;
    let environmentId: string | null = null;
    if (rawEnvironmentId !== undefined && rawEnvironmentId !== null && rawEnvironmentId !== '') {
      if (!isUuid(rawEnvironmentId)) {
        throw new AppError(400, 'BAD_ID', 'The place id is not a valid id.');
      }
      const environment = await query<{ id: string }>(
        `SELECT id FROM environments WHERE id = $1`,
        [rawEnvironmentId],
      );
      if (!environment[0]) {
        throw new AppError(404, 'ENVIRONMENT_NOT_FOUND', 'There is no place with this id.');
      }
      environmentId = rawEnvironmentId;
    }

    const id = randomUUID();
    const rows = await query<RouteRow>(
      `INSERT INTO routes (id, name, notes, environment_id)
       VALUES ($1, $2, $3, $4)
       RETURNING id, name, notes, created_at, environment_id`,
      [id, name, notes, environmentId],
    );

    const row = rows[0];
    response.status(201).json({
      id: row.id,
      name: row.name,
      notes: row.notes,
      createdAt: row.created_at,
      environmentId: row.environment_id ?? null,
      pointCount: 0,
    });
  }),
);

routesRouter.get(
  '/:id',
  asyncHandler(async (request, response) => {
    const routeId = readRouteId(request.params.id);
    const routeRows = await query<RouteRow>(
      `SELECT id, name, notes, created_at, environment_id FROM routes WHERE id = $1`,
      [routeId],
    );
    const route = routeRows[0];
    if (!route) {
      throw new AppError(404, 'ROUTE_NOT_FOUND', 'There is no route with this id.');
    }

    const points = await query<PointRow>(
      `SELECT seq, latitude, longitude, heading, recorded_at
       FROM route_points WHERE route_id = $1 ORDER BY seq`,
      [route.id],
    );

    const landmarks = await query<{
      id: string;
      seq: number;
      name: string;
      note: string | null;
      image_key: string | null;
      latitude: number | null;
      longitude: number | null;
    }>(
      `SELECT id, seq, name, note, image_key, latitude, longitude
       FROM landmarks WHERE route_id = $1 ORDER BY seq`,
      [route.id],
    );

    response.json({
      id: route.id,
      name: route.name,
      notes: route.notes,
      createdAt: route.created_at,
      environmentId: route.environment_id ?? null,
      pointCount: points.length,
      distanceMeters: totalDistance(points),
      points: points.map((point) => ({
        seq: point.seq,
        latitude: point.latitude,
        longitude: point.longitude,
        heading: point.heading,
        recordedAt: point.recorded_at,
      })),
      landmarks: landmarks.map((landmark) => ({
        id: landmark.id,
        seq: landmark.seq,
        name: landmark.name,
        note: landmark.note,
        imageKey: landmark.image_key,
        latitude: landmark.latitude,
        longitude: landmark.longitude,
      })),
    });
  }),
);

routesRouter.post(
  '/:id/points',
  asyncHandler(async (request, response) => {
    const routeId = readRouteId(request.params.id);
    const rawPoints: unknown[] | null = Array.isArray(request.body?.points)
      ? (request.body.points as unknown[])
      : null;
    if (!rawPoints || rawPoints.length === 0) {
      throw new AppError(400, 'POINTS_REQUIRED', 'Send a "points" list with at least one point.');
    }
    if (rawPoints.length > 500) {
      throw new AppError(400, 'TOO_MANY_POINTS', 'Send 500 points or fewer in one request.');
    }

    const routeRows = await query<{ id: string }>(
      `SELECT id FROM routes WHERE id = $1`,
      [routeId],
    );
    if (!routeRows[0]) {
      throw new AppError(404, 'ROUTE_NOT_FOUND', 'There is no route with this id.');
    }

    const existing = await query<{ next_seq: string }>(
      `SELECT COALESCE(MAX(seq), 0) + 1 AS next_seq FROM route_points WHERE route_id = $1`,
      [routeId],
    );
    const firstSeq = Number(existing[0]?.next_seq ?? 1);

    const points = rawPoints.map(readPoint);

    const values: unknown[] = [];
    const placeholders = points.map((point, index) => {
      const offset = index * 5;
      values.push(
        routeId,
        firstSeq + index,
        point.latitude,
        point.longitude,
        point.heading,
      );
      return `($${offset + 1}, $${offset + 2}, $${offset + 3}, $${offset + 4}, $${offset + 5})`;
    });

    await query(
      `INSERT INTO route_points (route_id, seq, latitude, longitude, heading)
       VALUES ${placeholders.join(', ')}`,
      values,
    );

    response.status(201).json({ inserted: points.length });
  }),
);

routesRouter.delete(
  '/:id',
  asyncHandler(async (request, response) => {
    const routeId = readRouteId(request.params.id);
    const rows = await query<{ id: string }>(
      `DELETE FROM routes WHERE id = $1 RETURNING id`,
      [routeId],
    );

    if (!rows[0]) {
      throw new AppError(404, 'ROUTE_NOT_FOUND', 'There is no route with this id.');
    }

    response.status(204).end();
  }),
);
