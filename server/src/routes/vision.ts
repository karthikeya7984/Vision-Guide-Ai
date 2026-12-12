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

type SceneAnswer = {
  description: string;
  context: string | null;
  search: { query: string; results: SearchResult[] } | null;
  searchError?: string;
};

function readHeadingOffset(raw: unknown): number {
  if (raw === undefined || raw === '') return 0;
  const value = Number(raw);
  if (!Number.isFinite(value) || Math.abs(value) > 180) {
    throw new AppError(400, 'BAD_OFFSET', 'headingOffsetDeg must be a number from -180 to 180.');
  }
  return value;
}

/**
 * Brain 3: describe the picture, then look for public information about a
 * landmark in it. The search only confirms facts that match the description.
 */
async function answerScene(
  bytes: Buffer,
  contentType: string,
  prompt: string,
  wantsSearch: boolean,
): Promise<SceneAnswer> {
  if (!isVlmConfigured()) {
    throw new AppError(
      503,
      'VLM_NOT_CONFIGURED',
      'Cloud scene description is off. Set VLM_PROVIDER and VLM_API_KEY on the server.',
    );
  }

  const description = await describeScene(bytes, contentType, prompt || undefined);
  const result: SceneAnswer = { description, context: null, search: null };

  if (wantsSearch && isSearchConfigured()) {
    try {
      const searchQuery = await suggestSearchQuery(description);
      if (searchQuery) {
        const rawResults = await webSearch(searchQuery, 4);
        const confirmed = verifyResults(searchQuery, rawResults);
        result.search = { query: searchQuery, results: rawResults };

        if (confirmed.length > 0) {
          result.context = await summariseWithSearch(description, searchQuery, confirmed);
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

  return result;
}

visionRouter.post(
  '/detect',
  readImageUpload,
  asyncHandler(async (request, response) => {
    const file = request.file;
    if (!file) {
      throw new AppError(400, 'IMAGE_REQUIRED', 'Send one image in the "image" field.');
    }

    const headingOffsetDeg = readHeadingOffset(request.body?.headingOffsetDeg);
    const detections = await detectObjects(file.buffer, file.mimetype, {
      headingOffsetDeg,
    });
    response.json({ model: 'coco-ssd', headingOffsetDeg, detections });
  }),
);

/**
 * One picture, all brains that need it. The phone sends each automatic photo
 * here: object directions (brain 1) always run. The scene summary (brain 3)
 * runs only when asked, because it uses a paid cloud provider.
 */
visionRouter.post(
  '/frame',
  readImageUpload,
  asyncHandler(async (request, response) => {
    const file = request.file;
    if (!file) {
      throw new AppError(400, 'IMAGE_REQUIRED', 'Send one image in the "image" field.');
    }

    const headingOffsetDeg = readHeadingOffset(request.body?.headingOffsetDeg);
    // The phone can run the model itself. Then it asks only for the summary,
    // so the server skips its own detection and saves the work.
    const wantsDetection = request.body?.detect !== 'false' && request.body?.detect !== '0';
    const detections = wantsDetection
      ? await detectObjects(file.buffer, file.mimetype, { headingOffsetDeg })
      : [];

    const wantsDescription = request.body?.describe === 'true' || request.body?.describe === '1';
    const wantsSearch = request.body?.search === 'true' || request.body?.search === '1';
    const prompt = typeof request.body?.prompt === 'string' ? request.body.prompt.trim() : '';

    let scene: SceneAnswer | null = null;
    let sceneError: string | null = null;

    if (wantsDescription) {
      if (!isVlmConfigured()) {
        sceneError =
          'Scene summary is off. Set VLM_PROVIDER and VLM_API_KEY on the server to use it.';
      } else {
        try {
          scene = await answerScene(file.buffer, file.mimetype, prompt, wantsSearch);
        } catch (error) {
          sceneError =
            error instanceof AppError ? error.message : 'The scene summary failed.';
        }
      }
    }

    response.json({
      model: 'coco-ssd',
      headingOffsetDeg,
      detected: wantsDetection,
      detections,
      scene,
      sceneError,
    });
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

    const prompt = typeof request.body?.prompt === 'string' ? request.body.prompt.trim() : '';
    const wantsSearch = request.body?.search !== 'false';
    const result = await answerScene(file.buffer, file.mimetype, prompt, wantsSearch);

    if (isStorageConfigured()) {
      const key = await putImage(file.buffer, file.mimetype);
      const id = randomUUID();
      await query(
        `INSERT INTO images (id, storage_key, content_type, byte_size, description)
         VALUES ($1, $2, $3, $4, $5)`,
        [id, key, file.mimetype, file.size, result.description],
      );
      response.json({
        ...result,
        imageId: id,
        url: await imageUrl(key),
      });
      return;
    }

    response.json(result);
  }),
);
