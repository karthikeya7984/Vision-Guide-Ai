import { Router } from 'express';
import { asyncHandler } from '../async-handler.js';
import { query } from '../db.js';
import { AppError } from '../errors.js';
import { bearingDegrees, bearingDelta, distanceMeters } from '../geometry.js';
import { isUuid } from '../validation.js';

export const guidanceRouter = Router({ mergeParams: true });

type PointRow = { seq: number; latitude: number; longitude: number };

function readNumberParam(value: unknown, name: string, min: number, max: number): number {
  const number = Number(value);
  if (value === undefined || value === '' || !Number.isFinite(number) || number < min || number > max) {
    throw new AppError(
      400,
      'BAD_POSITION',
      `Send ${name} as a number from ${min} to ${max}.`,
    );
  }
  return number;
}

/**
 * Guide the user back along a saved route from their current position.
 * The browser sends its position and heading; this answers with one short
 * instruction. It uses saved points only and does not measure the room.
 */
guidanceRouter.get(
  '/',
  asyncHandler(async (request, response) => {
    if (!isUuid(request.params.routeId)) {
      throw new AppError(400, 'BAD_ID', 'The route id is not a valid id.');
    }

    const current = {
      latitude: readNumberParam(request.query.lat, 'lat', -90, 90),
      longitude: readNumberParam(request.query.lng, 'lng', -180, 180),
    };
    const heading =
      request.query.heading === undefined || request.query.heading === ''
        ? null
        : readNumberParam(request.query.heading, 'heading', -360, 360);

    const points = await query<PointRow>(
      `SELECT seq, latitude, longitude FROM route_points
       WHERE route_id = $1 ORDER BY seq`,
      [request.params.routeId],
    );

    if (points.length === 0) {
      throw new AppError(404, 'ROUTE_NOT_FOUND', 'There is no route with this id.');
    }
    if (points.length < 2) {
      throw new AppError(
        400,
        'ROUTE_TOO_SHORT',
        'This route has fewer than two points, so it cannot guide you.',
      );
    }

    const last = points[points.length - 1];
    const endDistance = Math.round(distanceMeters(current, last));
    if (endDistance <= 8) {
      response.json({
        status: 'arrived',
        instruction: 'You are at the end of this route.',
        distanceToNextMeters: endDistance,
        bearingToNextDeg: null,
        turn: null,
        remainingMeters: endDistance,
        note: 'Position from the browser is approximate. Use your own senses near the end.',
      });
      return;
    }

    let nearest = 0;
    let nearestDistance = Number.POSITIVE_INFINITY;
    points.forEach((point, index) => {
      const distance = distanceMeters(current, point);
      if (distance < nearestDistance) {
        nearestDistance = distance;
        nearest = index;
      }
    });

    if (nearestDistance > 30) {
      response.json({
        status: 'off_route',
        instruction:
          'You are not near this saved route. Go back to its start, then try again.',
        distanceToNextMeters: null,
        bearingToNextDeg: null,
        turn: null,
        remainingMeters: null,
        note: `Nearest saved point is ${Math.round(nearestDistance)} metres away.`,
      });
      return;
    }

    let targetIndex = Math.min(nearest + 1, points.length - 1);
    while (
      targetIndex < points.length - 1 &&
      distanceMeters(current, points[targetIndex]) < 2
    ) {
      targetIndex += 1;
    }

    const target = points[targetIndex];
    const distanceToNext = Math.round(distanceMeters(current, target));
    const bearingToNext = Math.round(bearingDegrees(current, target));

    let turn: 'left' | 'right' | null = null;
    let nextBearing: number | null = null;
    if (targetIndex + 1 < points.length) {
      nextBearing = bearingDegrees(target, points[targetIndex + 1]);
      const delta = bearingDelta(bearingToNext, nextBearing);
      if (Math.abs(delta) >= 25) turn = delta > 0 ? 'right' : 'left';
    }

    let remaining = 0;
    for (let index = targetIndex; index < points.length - 1; index += 1) {
      remaining += distanceMeters(points[index], points[index + 1]);
    }

    const parts: string[] = [];
    if (heading !== null) {
      const facingDelta = bearingDelta(heading, bearingToNext);
      if (Math.abs(facingDelta) >= 60) {
        parts.push(`Turn ${facingDelta > 0 ? 'right' : 'left'} to face the path.`);
      }
    }
    parts.push(`Move ${distanceToNext} metres forward.`);
    if (turn) {
      parts.push(`The path then turns ${turn}.`);
    }

    response.json({
      status: 'go',
      instruction: parts.join(' '),
      distanceToNextMeters: distanceToNext,
      bearingToNextDeg: bearingToNext,
      nextBearingDeg: nextBearing === null ? null : Math.round(nextBearing),
      turn,
      remainingMeters: Math.round(remaining),
      note: 'This uses saved points and the browser position. Indoor position can drift.',
    });
  }),
);
