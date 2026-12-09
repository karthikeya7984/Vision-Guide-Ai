import { Router } from 'express';
import { asyncHandler } from '../async-handler.js';
import { databaseIsUp } from '../db.js';
import { isStorageConfigured } from '../storage.js';
import { vlmProviderName } from '../services/vlm.js';

export const healthRouter = Router();

healthRouter.get(
  '/',
  asyncHandler(async (_request, response) => {
    const database = (await databaseIsUp()) ? 'up' : 'down';
    response.status(database === 'up' ? 200 : 503).json({
      status: database === 'up' ? 'ok' : 'degraded',
      service: 'visionguide-server',
      database,
      imageStorage: isStorageConfigured() ? 'configured' : 'off',
      sceneDescription: vlmProviderName() ?? 'off',
      time: new Date().toISOString(),
    });
  }),
);
