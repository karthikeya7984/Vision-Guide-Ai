import { randomUUID } from 'node:crypto';
import { Router } from 'express';
import { asyncHandler } from '../async-handler.js';
import { query } from '../db.js';
import { AppError } from '../errors.js';
import { detectObjects } from '../services/local-vision.js';
import { isVlmConfigured, describeScene, summariseWithSearch, suggestSearchQuery } from '../services/vlm.js';
import { isSearchConfigured, verifyResults, webSearch } from '../services/web-search.js';
import type { SearchResult } from '../services/web-search.js';
import { imageUrl, isStorageConfigured, putImage } from '../storage.js';
import { readImageUpload } from '../upload.js';

export const visionRouter = Router();

visionRouter.post(
  '/detect',
  readImageUpload,
  asyncHandler(async (request, response) => {
    const file = request.file;
    if (!file) {
      throw new AppError(400, 'IMAGE_REQUIRED', 'Send one image in the "image" field.');
    }

    const rawOffset = request.body?.headingOffsetDeg;
    let headingOffsetDeg = 0;
    if (rawOffset !== undefined && rawOffset !== '') {
      headingOffsetDeg = Number(rawOffset);
      if (!Number.isFinite(headingOffsetDeg) || Math.abs(headingOffsetDeg) > 180) {
        throw new AppError(
          400,
          'BAD_OFFSET',
          'headingOffsetDeg must be a number from -180 to 180.',
        );
      }
    }

    const detections = await detectObjects(file.buffer, file.mimetype, {
      headingOffsetDeg,
    });
    response.json({ model: 'coco-ssd', headingOffsetDeg, detections });
  }),
);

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
      context: string | null;
      search: { query: string; results: SearchResult[] } | null;
      searchError?: string;
      imageId?: string;
      url?: string;
    } = { description, context: null, search: null };

    // Brain 3: look for public information about a landmark in the scene.
    const wantsSearch = request.body?.search !== 'false';
    if (wantsSearch && isSearchConfigured()) {
      try {
        const query = await suggestSearchQuery(description);
        if (query) {
          const rawResults = await webSearch(query, 4);
          const confirmed = verifyResults(query, rawResults);
          result.search = { query, results: rawResults };

          if (confirmed.length > 0) {
            result.context = await summariseWithSearch(description, query, confirmed);
          } else {
            result.context =
              'The web search did not confirm this place or object. Use the picture description only.';
          }
        }
      } catch (error) {
        result.searchError =
          error instanceof AppError ? error.message : 'The web search failed.';
      }
    }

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
