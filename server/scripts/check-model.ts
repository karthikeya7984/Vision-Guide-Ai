// Loads the local detection model and runs it on one picture.
//
// Run from server/:  npm run check:model
// Use your own picture:  SAMPLE_IMAGE=path/to.jpg npm run check:model
// Use a URL:             SAMPLE_IMAGE_URL=https://... npm run check:model

import 'dotenv/config';
import { readFile } from 'node:fs/promises';
import { detectObjects, localVisionStatus, startLocalVision } from '../src/services/local-vision.js';

const SAMPLE_URL =
  process.env.SAMPLE_IMAGE_URL ??
  'https://raw.githubusercontent.com/ultralytics/assets/main/im/bus.jpg';

async function loadSample(): Promise<{ bytes: Buffer; type: string; name: string }> {
  const localPath = process.env.SAMPLE_IMAGE;
  if (localPath) {
    const bytes = await readFile(localPath);
    const type = localPath.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
    return { bytes, type, name: localPath };
  }

  const response = await fetch(SAMPLE_URL);
  if (!response.ok) {
    throw new Error(`The sample picture returned ${response.status}.`);
  }
  return {
    bytes: Buffer.from(await response.arrayBuffer()),
    type: 'image/jpeg',
    name: SAMPLE_URL,
  };
}

async function main(): Promise<void> {
  await startLocalVision();
  const status = localVisionStatus();
  if (status.state !== 'ready') {
    console.error(`The model is not ready (${status.state}). ${status.error ?? ''}`.trim());
    process.exitCode = 1;
    return;
  }

  const sample = await loadSample();
  const started = Date.now();
  const detections = await detectObjects(sample.bytes, sample.type);
  const took = Date.now() - started;

  console.log(`\nPicture: ${sample.name}`);
  console.log(`Took ${took} ms. ${detections.length} object(s) found at or above the minimum score.`);
  for (const item of detections) {
    const percent = Math.round(item.score * 100);
    console.log(`  ${item.phrase} (${percent}%, ${item.direction}, x=${item.box.x})`);
  }

  if (detections.length === 0) {
    console.log('No objects were found. Try a picture with a clear object.');
  }
}

void main().catch((error: unknown) => {
  console.error('Model check failed:', error instanceof Error ? error.message : error);
  process.exitCode = 1;
});
