import { randomUUID } from 'node:crypto';
import { Router } from 'express';
import { asyncHandler } from '../async-handler.js';
import { query } from '../db.js';
import { AppError } from '../errors.js';

export const routesRouter = Router();

type RouteRow = {
  id: string;
  name: string;
  notes: string | null;
  created_at: string;
  point_count?: string;
};

type PointRow = {
  seq: number;
  latitude: number;
  longitude: number;
  heading: number | null;
  recorded_at: string;
};

type IncomingPoint = {
  latitude?: unknown;
  longitude?: unknown;
  heading?: unknown;
};

function isFiniteNumber(value: unknown): value is number {
  return typeof value === 'number' && Number.isFinite(value);
}

function readPoint(raw: IncomingPoint, index: number) {
  const { latitude, longitude, heading } = raw;

  if (!isFiniteNumber(latitude) || latitude < -90 || latitude > 90) {
    throw new AppError(400, 'BAD_POINT', `Point ${index} needs a latitude from -90 to 90.`);
  }
  if (!isFiniteNumber(longitude) || longitude < -180 || longitude > 180) {
    throw new AppError(400, 'BAD_POINT', `Point ${index} needs a longitude from -180 to 180.`);
  }
  if (heading !== undefined && heading !== null && !isFiniteNumber(heading)) {
    throw new AppError(400, 'BAD_POINT', `Point ${index} has a heading that is not a number.`);
  }

  return {
    latitude,
    longitude,
    heading: isFiniteNumber(heading) ? heading : null,
  };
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
      `SELECT r.id, r.name, r.notes, r.created_at,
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

    const id = randomUUID();
    const rows = await query<RouteRow>(
      `INSERT INTO routes (id, name, notes)
       VALUES ($1, $2, $3)
       RETURNING id, name, notes, created_at`,
      [id, name, notes],
    );

    const row = rows[0];
    response.status(201).json({
      id: row.id,
      name: row.name,
      notes: row.notes,
      createdAt: row.created_at,
      pointCount: 0,
    });
  }),
);

routesRouter.get(
  '/:id',
  asyncHandler(async (request, response) => {
    const routeRows = await query<RouteRow>(
      `SELECT id, name, notes, created_at FROM routes WHERE id = $1`,
      [request.params.id],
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

    response.json({
      id: route.id,
      name: route.name,
      notes: route.notes,
      createdAt: route.created_at,
      pointCount: points.length,
      distanceMeters: totalDistance(points),
      points: points.map((point) => ({
        seq: point.seq,
        latitude: point.latitude,
        longitude: point.longitude,
        heading: point.heading,
        recordedAt: point.recorded_at,
      })),
    });
  }),
);

routesRouter.post(
  '/:id/points',
  asyncHandler(async (request, response) => {
    const rawPoints = Array.isArray(request.body?.points) ? request.body.points : null;
    if (!rawPoints || rawPoints.length === 0) {
      throw new AppError(400, 'POINTS_REQUIRED', 'Send a "points" list with at least one point.');
    }
    if (rawPoints.length > 500) {
      throw new AppError(400, 'TOO_MANY_POINTS', 'Send 500 points or fewer in one request.');
    }

    const routeRows = await query<{ id: string }>(
      `SELECT id FROM routes WHERE id = $1`,
      [request.params.id],
    );
    if (!routeRows[0]) {
      throw new AppError(404, 'ROUTE_NOT_FOUND', 'There is no route with this id.');
    }

    const existing = await query<{ next_seq: string }>(
      `SELECT COALESCE(MAX(seq), 0) + 1 AS next_seq FROM route_points WHERE route_id = $1`,
      [request.params.id],
    );
    const firstSeq = Number(existing[0]?.next_seq ?? 1);

    const points = (rawPoints as IncomingPoint[]).map(readPoint);

    const values: unknown[] = [];
    const placeholders = points.map((point, index) => {
      const offset = index * 5;
      values.push(
        request.params.id,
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
    const rows = await query<{ id: string }>(
      `DELETE FROM routes WHERE id = $1 RETURNING id`,
      [request.params.id],
    );

    if (!rows[0]) {
      throw new AppError(404, 'ROUTE_NOT_FOUND', 'There is no route with this id.');
    }

    response.status(204).end();
  }),
);
