import { randomUUID } from 'node:crypto';
import { Router } from 'express';
import { asyncHandler } from '../async-handler.js';
import { query } from '../db.js';
import { AppError } from '../errors.js';
import { imageUrl, putImage } from '../storage.js';
import { readImageUpload } from '../upload.js';
import { isUuid } from '../validation.js';

export const imagesRouter = Router();

type ImageRow = {
  id: string;
  storage_key: string;
  content_type: string;
  byte_size: number;
  description: string | null;
  created_at: string;
};

function toImage(row: ImageRow) {
  return {
    id: row.id,
    contentType: row.content_type,
    byteSize: row.byte_size,
    description: row.description,
    createdAt: row.created_at,
  };
}

imagesRouter.post(
  '/',
  readImageUpload,
  asyncHandler(async (request, response) => {
    const file = request.file;
    if (!file) {
      throw new AppError(400, 'IMAGE_REQUIRED', 'Send one image in the "image" field.');
    }

    const key = await putImage(file.buffer, file.mimetype);
    const id = randomUUID();

    await query(
      `INSERT INTO images (id, storage_key, content_type, byte_size)
       VALUES ($1, $2, $3, $4)`,
      [id, key, file.mimetype, file.size],
    );

    response.status(201).json({
      id,
      contentType: file.mimetype,
      byteSize: file.size,
      url: await imageUrl(key),
    });
  }),
);

imagesRouter.get(
  '/',
  asyncHandler(async (_request, response) => {
    const rows = await query<ImageRow>(
      `SELECT id, storage_key, content_type, byte_size, description, created_at
       FROM images ORDER BY created_at DESC LIMIT 24`,
    );

    response.json({ images: rows.map(toImage) });
  }),
);

imagesRouter.get(
  '/:id',
  asyncHandler(async (request, response) => {
    if (!isUuid(request.params.id)) {
      throw new AppError(400, 'BAD_ID', 'The image id is not a valid id.');
    }

    const rows = await query<ImageRow>(
      `SELECT id, storage_key, content_type, byte_size, description, created_at
       FROM images WHERE id = $1`,
      [request.params.id],
    );

    const row = rows[0];
    if (!row) {
      throw new AppError(404, 'IMAGE_NOT_FOUND', 'There is no image with this id.');
    }

    response.json({ ...toImage(row), url: await imageUrl(row.storage_key) });
  }),
);
