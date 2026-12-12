/// <reference lib="webworker" />
import * as tf from '@tensorflow/tfjs';
import * as cocoSsd from '@tensorflow-models/coco-ssd';
import { buildDetections } from './clock';
import type { WorkerRequest, WorkerResponse } from './phone-vision';

/**
 * This worker keeps the detection model off the screen thread, so the camera
 * preview and the speech keep running while a picture is checked. A worker
 * has no WebGL, so the model runs on the CPU. The small picture keeps it fast.
 */

const MIN_SCORE = 0.4;
const MAX_OBJECTS = 20;

let model: cocoSsd.ObjectDetection | null = null;

function send(message: WorkerResponse): void {
  (self as unknown as DedicatedWorkerGlobalScope).postMessage(message);
}

async function loadModel(): Promise<void> {
  const started = performance.now();
  try {
    // A worker has no WebGL, so use the CPU backend on purpose.
    await tf.setBackend('cpu');
    await tf.ready();
    model = await cocoSsd.load({ base: 'lite_mobilenet_v2' });
    send({ type: 'ready', loadMs: Math.round(performance.now() - started) });
  } catch (error) {
    send({
      type: 'failed',
      message: error instanceof Error ? error.message : 'The model did not load.',
    });
  }
}

self.onmessage = (event: MessageEvent<WorkerRequest>) => {
  void (async () => {
    const message = event.data;

    if (message.type === 'load') {
      await loadModel();
      return;
    }

    if (!model) {
      send({ type: 'failed', message: 'The model is not ready.' });
      return;
    }

    const started = performance.now();
    const pixels = new Uint8Array(message.rgb);
    const tensor = tf.tensor3d(Int32Array.from(pixels), [message.height, message.width, 3], 'int32');

    try {
      const found = await model.detect(tensor, MAX_OBJECTS, MIN_SCORE);
      const detections = buildDetections(
        found.map((item) => ({
          label: item.class,
          score: item.score,
          box: {
            x: item.bbox[0],
            y: item.bbox[1],
            width: item.bbox[2],
            height: item.bbox[3],
          },
        })),
        message.width,
        message.height,
        message.offsetDeg,
      );

      send({
        type: 'result',
        id: message.id,
        ms: Math.round(performance.now() - started),
        detections,
      });
    } catch (error) {
      send({
        type: 'failed',
        message: error instanceof Error ? error.message : 'The picture could not be analysed.',
      });
    } finally {
      tensor.dispose();
    }
  })();
};
