import { randomUUID } from 'node:crypto';
import { Router } from 'express';
import { asyncHandler } from '../async-handler.js';
import { query } from '../db.js';
import { AppError } from '../errors.js';
import { isUuid } from '../validation.js';

export const environmentsRouter = Router();

type EnvironmentRow = {
  id: string;
  name: string;
  notes: string | null;
  created_at: string;
  route_count?: string;
};

environmentsRouter.get(
  '/',
  asyncHandler(async (_request, response) => {
    const rows = await query<EnvironmentRow>(
      `SELECT e.id, e.name, e.notes, e.created_at, COUNT(r.id)::text AS route_count
       FROM environments e
       LEFT JOIN routes r ON r.environment_id = e.id
       GROUP BY e.id
       ORDER BY e.created_at DESC`,
    );

    response.json({
      environments: rows.map((row) => ({
        id: row.id,
        name: row.name,
        notes: row.notes,
        createdAt: row.created_at,
        routeCount: Number(row.route_count ?? 0),
      })),
    });
  }),
);

environmentsRouter.post(
  '/',
  asyncHandler(async (request, response) => {
    const name = typeof request.body?.name === 'string' ? request.body.name.trim() : '';
    const notes = typeof request.body?.notes === 'string' ? request.body.notes.trim() : null;

    if (!name || name.length > 120) {
      throw new AppError(
        400,
        'BAD_NAME',
        'Give the place a name of 1 to 120 characters.',
      );
    }

    const id = randomUUID();
    const rows = await query<EnvironmentRow>(
      `INSERT INTO environments (id, name, notes)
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
      routeCount: 0,
    });
  }),
);

environmentsRouter.delete(
  '/:id',
  asyncHandler(async (request, response) => {
    if (!isUuid(request.params.id)) {
      throw new AppError(400, 'BAD_ID', 'The place id is not a valid id.');
    }

    const rows = await query<{ id: string }>(
      `DELETE FROM environments WHERE id = $1 RETURNING id`,
      [request.params.id],
    );

    if (!rows[0]) {
      throw new AppError(404, 'ENVIRONMENT_NOT_FOUND', 'There is no place with this id.');
    }

    response.status(204).end();
  }),
);
