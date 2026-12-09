import { createApp } from './app.js';
import { config } from './config.js';
import { initSchema, pool } from './db.js';

async function start(): Promise<void> {
  try {
    await initSchema();
    console.log('Database schema is ready.');
  } catch (error) {
    console.error('Cannot reach the database. Check DATABASE_URL and start PostgreSQL.');
    console.error(error instanceof Error ? error.message : error);
    process.exitCode = 1;
    return;
  }

  const app = createApp();
  const server = app.listen(config.port, '127.0.0.1', () => {
    console.log(`VisionGuide server on http://127.0.0.1:${config.port}`);
    console.log(`Health: http://127.0.0.1:${config.port}/api/v1/health`);
  });

  const shutdown = (): void => {
    server.close(() => {
      void pool.end();
    });
  };

  process.on('SIGINT', shutdown);
  process.on('SIGTERM', shutdown);
}

void start();
