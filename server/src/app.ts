import cors from 'cors';
import express from 'express';
import { config } from './config.js';
import { AppError, errorHandler, notFound } from './errors.js';
import { healthRouter } from './routes/health.js';
import { environmentsRouter } from './routes/environments.js';
import { guidanceRouter } from './routes/guidance.js';
import { imagesRouter } from './routes/images.js';
import { landmarksRouter } from './routes/landmarks.js';
import { routesRouter } from './routes/routes.js';
import { visionRouter } from './routes/vision.js';

export function createApp(): express.Express {
  const app = express();

  app.disable('x-powered-by');
  app.use(cors({ origin: config.corsOrigin === '*' ? true : config.corsOrigin }));
  app.use(express.json({ limit: '1mb' }));

  app.use('/api/v1/health', healthRouter);

  // The API key is optional. When set, it protects every other API path.
  app.use('/api/v1', (request, _response, next) => {
    if (!config.apiKey) {
      next();
      return;
    }
    if (request.get('x-api-key') === config.apiKey) {
      next();
      return;
    }
    next(new AppError(401, 'UNAUTHORIZED', 'Send your API key in the x-api-key header.'));
  });

  app.use('/api/v1/images', imagesRouter);
  app.use('/api/v1/routes', routesRouter);
  app.use('/api/v1/routes/:routeId/landmarks', landmarksRouter);
  app.use('/api/v1/routes/:routeId/guidance', guidanceRouter);
  app.use('/api/v1/environments', environmentsRouter);
  app.use('/api/v1/vision', visionRouter);

  app.use(notFound);
  app.use(errorHandler);

  return app;
}
