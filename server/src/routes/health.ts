import { Router } from 'express';
import { asyncHandler } from '../async-handler.js';
import { databaseIsUp } from '../db.js';
import { isStorageConfigured } from '../storage.js';
import { isSearchConfigured } from '../services/web-search.js';
import { localVisionStatus } from '../services/local-vision.js';
import { vlmProviderName } from '../services/vlm.js';

export const healthRouter = Router();

healthRouter.get(
  '/',
  asyncHandler(async (_request, response) => {
    const database = (await databaseIsUp()) ? 'up' : 'down';
    const localVision = localVisionStatus();
    response.status(database === 'up' ? 200 : 503).json({
      status: database === 'up' ? 'ok' : 'degraded',
      service: 'visionguide-server',
      database,
      imageStorage: isStorageConfigured() ? 'configured' : 'off',
      sceneDescription: vlmProviderName() ?? 'off',
      localDetection: localVision.state,
      localDetectionError: localVision.error,
      webSearch: isSearchConfigured() ? 'configured' : 'off',
      time: new Date().toISOString(),
    });
  }),
);
