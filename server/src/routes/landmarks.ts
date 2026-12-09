import { randomUUID } from 'node:crypto';
import { Router } from 'express';
import { asyncHandler } from '../async-handler.js';
import { query } from '../db.js';
import { AppError } from '../errors.js';
import { isUuid } from '../validation.js';

export const landmarksRouter = Router({ mergeParams: true });

type LandmarkRow = {
  id: string;
  seq: number;
  name: string;
  note: string | null;
  image_key: string | null;
  latitude: number | null;
  longitude: number | null;
  created_at: string;
};

function toLandmark(row: LandmarkRow) {
  return {
    id: row.id,
    seq: row.seq,
    name: row.name,
    note: row.note,
    imageKey: row.image_key,
    latitude: row.latitude,
    longitude: row.longitude,
    createdAt: row.created_at,
  };
}

function readRouteId(value: unknown): string {
  if (!isUuid(value)) {
    throw new AppError(400, 'BAD_ID', 'The route id is not a valid id.');
  }
  return value;
}

landmarksRouter.get(
  '/',
  asyncHandler(async (request, response) => {
    const routeId = readRouteId(request.params.routeId);
    const rows = await query<LandmarkRow>(
      `SELECT id, seq, name, note, image_key, latitude, longitude, created_at
       FROM landmarks WHERE route_id = $1 ORDER BY seq`,
      [routeId],
    );

    response.json({ landmarks: rows.map(toLandmark) });
  }),
);

landmarksRouter.post(
  '/',
  asyncHandler(async (request, response) => {
    const routeId = readRouteId(request.params.routeId);
    const name = typeof request.body?.name === 'string' ? request.body.name.trim() : '';
    const note = typeof request.body?.note === 'string' ? request.body.note.trim() : null;
    const imageKey =
      typeof request.body?.imageKey === 'string' ? request.body.imageKey.trim() : null;
    const latitude = request.body?.latitude;
    const longitude = request.body?.longitude;

    if (!name || name.length > 120) {
      throw new AppError(400, 'BAD_NAME', 'Give the landmark a name of 1 to 120 characters.');
    }
    if (note && note.length > 300) {
      throw new AppError(400, 'BAD_NOTE', 'Keep the note to 300 characters or fewer.');
    }
    if (imageKey && imageKey.length > 300) {
      throw new AppError(400, 'BAD_IMAGE_KEY', 'The image key is too long.');
    }
    if (latitude !== undefined || longitude !== undefined) {
      if (
        typeof latitude !== 'number' ||
        typeof longitude !== 'number' ||
        !Number.isFinite(latitude) ||
        !Number.isFinite(longitude) ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180
      ) {
        throw new AppError(
          400,
          'BAD_POINT',
          'Send both latitude (-90 to 90) and longitude (-180 to 180) as numbers.',
        );
      }
    }

    const routeRows = await query<{ id: string }>(
      `SELECT id FROM routes WHERE id = $1`,
      [routeId],
    );
    if (!routeRows[0]) {
      throw new AppError(404, 'ROUTE_NOT_FOUND', 'There is no route with this id.');
    }

    const next = await query<{ next_seq: string }>(
      `SELECT COALESCE(MAX(seq), 0) + 1 AS next_seq FROM landmarks WHERE route_id = $1`,
      [routeId],
    );

    const id = randomUUID();
    const rows = await query<LandmarkRow>(
      `INSERT INTO landmarks (id, route_id, seq, name, note, image_key, latitude, longitude)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
       RETURNING id, seq, name, note, image_key, latitude, longitude, created_at`,
      [
        id,
        routeId,
        Number(next[0]?.next_seq ?? 1),
        name,
        note,
        imageKey,
        latitude ?? null,
        longitude ?? null,
      ],
    );

    response.status(201).json(toLandmark(rows[0]));
  }),
);
