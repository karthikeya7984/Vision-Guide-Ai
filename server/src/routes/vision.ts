import { randomUUID } from 'node:crypto';
import { Router } from 'express';
import { asyncHandler } from '../async-handler.js';
import { query } from '../db.js';
import { AppError } from '../errors.js';
import { isVlmConfigured, describeScene } from '../services/vlm.js';
import { imageUrl, isStorageConfigured, putImage } from '../storage.js';
import { readImageUpload } from '../upload.js';

export const visionRouter = Router();

visionRouter.post(
  '/describe',
  readImageUpload,
  asyncHandler(async (request, response) => {
    const file = request.file;
    if (!file) {
      throw new AppError(400, 'IMAGE_REQUIRED', 'Send one image in the "image" field.');
    }
    if (!isVlmConfigured()) {
      throw new AppError(
        503,
        'VLM_NOT_CONFIGURED',
        'Cloud scene description is off. Set VLM_PROVIDER and VLM_API_KEY on the server.',
      );
    }

    const prompt = typeof request.body?.prompt === 'string' ? request.body.prompt.trim() : '';
    const description = await describeScene(
      file.buffer,
      file.mimetype,
      prompt || undefined,
    );

    const result: {
      description: string;
      imageId?: string;
      url?: string;
    } = { description };

    if (isStorageConfigured()) {
      const key = await putImage(file.buffer, file.mimetype);
      const id = randomUUID();
      await query(
        `INSERT INTO images (id, storage_key, content_type, byte_size, description)
         VALUES ($1, $2, $3, $4, $5)`,
        [id, key, file.mimetype, file.size, description],
      );
      result.imageId = id;
      result.url = await imageUrl(key);
    }

    response.json(result);
  }),
);
