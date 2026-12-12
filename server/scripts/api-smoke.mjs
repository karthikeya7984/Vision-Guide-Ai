#!/usr/bin/env node
// End-to-end check for the real API.
//
// 1. Starts PostgreSQL and MinIO with docker compose (unless --no-docker).
// 2. Makes the image bucket.
// 3. Starts the built server on port 4100.
// 4. Calls health, create route, add points, get route, image upload and one
//    picture through /vision/frame (guide mode).
// 5. Stops the server. Docker services stay up.
//
// Run from server/:  npm run test:api
// Skip Docker start:  npm run test:api -- --no-docker

import 'dotenv/config';
import { spawn, execFileSync } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';
import net from 'node:net';
import { readFile } from 'node:fs/promises';
import { basename } from 'node:path';
import { fileURLToPath } from 'node:url';
import { CreateBucketCommand, S3Client } from '@aws-sdk/client-s3';

const PORT = Number(process.env.SMOKE_PORT ?? 4100);
const BASE = `http://127.0.0.1:${PORT}/api/v1`;
const API_KEY = process.env.API_KEY;
const useDocker = !process.argv.includes('--no-docker');
const rootDir = fileURLToPath(new URL('../../', import.meta.url));

let passed = 0;
let failed = 0;

function ok(label, detail = '') {
  passed += 1;
  console.log(`PASS  ${label}${detail ? ` (${detail})` : ''}`);
}

function bad(label, detail) {
  failed += 1;
  console.error(`FAIL  ${label}: ${detail}`);
}

function check(condition, label, detail) {
  if (condition) ok(label, detail);
  else bad(label, detail);
}

function hasDocker() {
  try {
    execFileSync('docker', ['--version'], { stdio: 'ignore' });
    return true;
  } catch {
    return false;
  }
}

function waitForPort(host, port, timeoutMs = 90_000) {
  const deadline = Date.now() + timeoutMs;
  return new Promise((resolve, reject) => {
    const tryOnce = () => {
      const socket = net.connect({ host, port });
      socket.once('connect', () => {
        socket.destroy();
        resolve();
      });
      socket.once('error', () => {
        socket.destroy();
        if (Date.now() > deadline) {
          reject(new Error(`Port ${host}:${port} did not open in time.`));
          return;
        }
        setTimeout(tryOnce, 1000);
      });
    };
    tryOnce();
  });
}

async function call(path, init = {}) {
  const headers = new Headers(init.headers ?? {});
  if (API_KEY) headers.set('x-api-key', API_KEY);

  const response = await fetch(`${BASE}${path}`, { ...init, headers });
  const text = await response.text();
  let body = null;
  if (text) {
    try {
      body = JSON.parse(text);
    } catch {
      body = text;
    }
  }
  return { status: response.status, body };
}

function jsonBody(value) {
  return {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify(value),
  };
}

async function createBucket() {
  const bucket = process.env.S3_BUCKET;
  if (!bucket) {
    console.log('SKIP  image upload: S3_BUCKET is empty, so image storage is off.');
    return false;
  }

  const client = new S3Client({
    region: process.env.S3_REGION || 'us-east-1',
    endpoint: process.env.S3_ENDPOINT || 'http://127.0.0.1:9000',
    forcePathStyle: process.env.S3_FORCE_PATH_STYLE === 'true',
    credentials: {
      accessKeyId: process.env.S3_ACCESS_KEY_ID || '',
      secretAccessKey: process.env.S3_SECRET_ACCESS_KEY || '',
    },
  });

  try {
    await client.send(new CreateBucketCommand({ Bucket: bucket }));
    console.log(`Made bucket ${bucket}.`);
  } catch (error) {
    const name = error instanceof Error ? error.name : '';
    if (name !== 'BucketAlreadyOwnedByYou' && name !== 'BucketAlreadyExists') {
      throw error;
    }
    console.log(`Bucket ${bucket} already exists.`);
  }

  return true;
}

// The same sample picture as `npm run check:model`: people and a bus.
const SAMPLE_URL =
  process.env.SAMPLE_IMAGE_URL ??
  'https://raw.githubusercontent.com/ultralytics/assets/main/im/bus.jpg';

async function loadSamplePicture() {
  const localPath = process.env.SAMPLE_IMAGE;
  if (localPath) {
    const bytes = await readFile(localPath);
    return {
      bytes,
      type: localPath.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg',
      name: basename(localPath),
    };
  }

  const response = await fetch(SAMPLE_URL);
  if (!response.ok) {
    throw new Error(`The sample picture returned ${response.status}.`);
  }
  return {
    bytes: Buffer.from(await response.arrayBuffer()),
    type: 'image/jpeg',
    name: 'bus.jpg',
  };
}

/** Wait until the local model is ready, failed or off. */
async function waitForModel(timeoutMs = 120_000) {
  const deadline = Date.now() + timeoutMs;
  let state = 'loading';
  let error = null;

  while (Date.now() < deadline) {
    const answer = await call('/health').catch(() => null);
    state = answer?.body?.localDetection ?? state;
    error = answer?.body?.localDetectionError ?? null;
    if (state === 'ready' || state === 'failed' || state === 'off') {
      return { state, error };
    }
    await sleep(1000);
  }

  return { state, error: error ?? 'The model did not finish loading in time.' };
}

// A 1x1 PNG, so the upload test needs no file on disk.
const PNG = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  'base64',
);

async function main() {
  if (useDocker) {
    if (!hasDocker()) {
      console.error('Docker is not installed. Start PostgreSQL and MinIO yourself, then');
      console.error('run: npm run test:api -- --no-docker');
      process.exitCode = 1;
      return;
    }
    console.log('Starting PostgreSQL and MinIO with docker compose...');
    execFileSync('docker', ['compose', 'up', '-d'], { cwd: rootDir, stdio: 'inherit' });
  }

  if (useDocker) {
    await waitForPort('127.0.0.1', 5432);
    await waitForPort('127.0.0.1', 9000);
  }
  const storageOn = await createBucket();

  console.log(`Starting the server on port ${PORT}...`);
  const server = spawn(process.execPath, ['dist/index.js'], {
    env: { ...process.env, PORT: String(PORT) },
    stdio: ['ignore', 'pipe', 'pipe'],
  });

  let serverLog = '';
  server.stdout.on('data', (chunk) => {
    serverLog += chunk.toString();
  });
  server.stderr.on('data', (chunk) => {
    serverLog += chunk.toString();
  });

  const stopServer = () => {
    if (!server.killed) server.kill('SIGTERM');
  };
  process.on('SIGINT', () => {
    stopServer();
    process.exit(130);
  });

  try {
    let health = null;
    for (let attempt = 0; attempt < 30; attempt += 1) {
      if (server.exitCode !== null) {
        console.error('The server stopped before it answered:');
        console.error(serverLog.trim());
        process.exitCode = 1;
        return;
      }
      try {
        health = await call('/health');
        if (health.status === 200) break;
      } catch {
        // Not ready yet.
      }
      await sleep(1000);
    }

    if (!health || health.status !== 200) {
      console.error('The server did not become healthy.');
      console.error(serverLog.trim());
      process.exitCode = 1;
      return;
    }

    check(health.body?.database === 'up', 'GET /health reports database up');
    check(
      health.body?.imageStorage === (storageOn ? 'configured' : 'off'),
      'GET /health reports image storage',
      String(health.body?.imageStorage),
    );

    const created = await call('/routes', jsonBody({ name: 'Smoke test route' }));
    check(created.status === 201, 'POST /routes makes a route', `status ${created.status}`);
    const routeId = created.body?.id;
    if (!routeId) {
      console.error('No route id came back. Stop here.');
      process.exitCode = 1;
      return;
    }

    const points = await call(
      `/routes/${routeId}/points`,
      jsonBody({
        points: [
          { latitude: 12.9716, longitude: 77.5946, heading: 90 },
          { latitude: 12.9717, longitude: 77.5947, heading: null },
        ],
      }),
    );
    check(points.status === 201, 'POST /routes/:id/points saves points', `status ${points.status}`);

    const badPoint = await call(
      `/routes/${routeId}/points`,
      jsonBody({ points: [{ latitude: 12.9716, longitude: 77.5946, heading: 'north' }] }),
    );
    check(
      badPoint.status === 400 && badPoint.body?.error?.code === 'BAD_POINT',
      'POST /routes/:id/points rejects a text heading',
      `status ${badPoint.status}`,
    );

    const read = await call(`/routes/${routeId}`);
    check(read.status === 200, 'GET /routes/:id reads the route', `status ${read.status}`);
    check(read.body?.pointCount === 2, 'Route has 2 points', String(read.body?.pointCount));
    check(
      typeof read.body?.distanceMeters === 'number' && read.body.distanceMeters > 0,
      'Route length is a number above 0',
      `${read.body?.distanceMeters} m`,
    );

    // Guide mode: one picture must return object directions (brain 1).
    const model = await waitForModel();
    if (model.state !== 'ready') {
      const reason = model.state === 'off' ? 'LOCAL_VISION=off' : model.error;
      console.log(`SKIP  POST /vision/frame: the local model is ${model.state}. ${reason ?? ''}`.trim());
    } else {
      const sample = await loadSamplePicture();
      const form = new FormData();
      form.append('image', new Blob([sample.bytes], { type: sample.type }), sample.name);
      form.append('headingOffsetDeg', '0');

      const frame = await call('/vision/frame', { method: 'POST', body: form });
      check(frame.status === 200, 'POST /vision/frame answers', `status ${frame.status}`);

      const found = frame.body?.detections;
      check(
        Array.isArray(found) && found.length > 0,
        'POST /vision/frame finds objects',
        `${Array.isArray(found) ? found.length : 'no'} object(s) in ${sample.name}`,
      );

      const first = Array.isArray(found) ? found[0] : null;
      check(
        Boolean(
          first &&
            typeof first.phrase === 'string' &&
            first.phrase.length > 0 &&
            first.clock >= 1 &&
            first.clock <= 12 &&
            typeof first.direction === 'string' &&
            first.direction.length > 0,
        ),
        'Frame detection has a clock hour, a direction and a phrase',
        first ? first.phrase : 'none',
      );

      check(
        frame.body?.scene === null && frame.body?.sceneError === null,
        'Frame skips the cloud scene model unless it is asked',
      );
    }

    if (storageOn) {
      const form = new FormData();
      form.append('image', new Blob([PNG], { type: 'image/png' }), 'smoke.png');
      const upload = await call('/images', { method: 'POST', body: form });
      check(upload.status === 201, 'POST /images stores an image', `status ${upload.status}`);
      check(Boolean(upload.body?.url), 'Image answer has a link');

      if (upload.body?.id) {
        const image = await call(`/images/${upload.body.id}`);
        check(image.status === 200, 'GET /images/:id reads the record', `status ${image.status}`);

        if (image.body?.url) {
          const file = await fetch(image.body.url);
          check(file.status === 200, 'The image link opens the file', `status ${file.status}`);
        }
      }
    }

    const removed = await call(`/routes/${routeId}`, { method: 'DELETE' });
    check(removed.status === 204, 'DELETE /routes/:id removes the route', `status ${removed.status}`);
  } catch (error) {
    bad('Unexpected error', error instanceof Error ? error.message : String(error));
  } finally {
    stopServer();
    await sleep(500);
  }
}

main()
  .catch((error) => {
    console.error('Smoke test stopped:', error instanceof Error ? error.message : error);
    process.exitCode = 1;
  })
  .finally(() => {
    if (passed + failed === 0) {
      console.log('\nNo checks ran.');
    } else {
      console.log(`\n${passed} passed, ${failed} failed.`);
    }
    if (failed > 0) process.exitCode = 1;
  });
