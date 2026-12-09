import * as cocoSsd from '@tensorflow-models/coco-ssd';
import * as tf from '@tensorflow/tfjs';
import { config } from '../config.js';
import { AppError } from '../errors.js';
import { decodeImage } from '../image-decode.js';

export type Proximity = 'very_close' | 'close' | 'medium' | 'far';

export type LocalDetection = {
  label: string;
  score: number;
  box: { x: number; y: number; width: number; height: number };
  /** Clock hour relative to the user's forward direction. 12 is straight ahead. */
  clock: number;
  /** Direction word for the clock hour, e.g. "front-left". */
  direction: string;
  /** Rough distance band from the object's size in the picture. */
  proximity: Proximity;
  /** Short spoken sentence for this object. */
  phrase: string;
};

const DIRECTION_WORDS: Record<number, string> = {
  12: 'straight ahead',
  1: 'front-right',
  2: 'right-front',
  3: 'directly right',
  4: 'right-rear',
  5: 'rear-right',
  6: 'directly behind',
  7: 'rear-left',
  8: 'left-rear',
  9: 'directly left',
  10: 'left-front',
  11: 'front-left',
};

const PROXIMITY_RANK: Record<Proximity, number> = {
  very_close: 0,
  close: 1,
  medium: 2,
  far: 3,
};

function proximityFromHeight(ratio: number): Proximity {
  if (ratio >= 0.55) return 'very_close';
  if (ratio >= 0.3) return 'close';
  if (ratio >= 0.15) return 'medium';
  return 'far';
}

function proximityWords(proximity: Proximity): string {
  if (proximity === 'very_close') return 'very close';
  if (proximity === 'close') return 'close';
  if (proximity === 'medium') return 'at medium distance';
  return 'far away';
}

/** Clock hour from the horizontal angle to the object centre. */
function clockFromAngle(angleDeg: number): number {
  const normalised = ((angleDeg % 360) + 360) % 360;
  const hour = Math.round(normalised / 30) % 12;
  return hour === 0 ? 12 : hour;
}

export type LocalVisionState = 'off' | 'loading' | 'ready' | 'failed';

let state: LocalVisionState = 'off';
let model: cocoSsd.ObjectDetection | null = null;
let loadError: string | null = null;

export function localVisionStatus(): { state: LocalVisionState; error: string | null } {
  return { state, error: loadError };
}

/**
 * Load the model once, when the server starts. The server keeps answering
 * health checks while the download runs.
 */
export async function startLocalVision(): Promise<void> {
  if (!config.localVision.enabled) {
    state = 'off';
    loadError = null;
    console.log('Local object detection is off (LOCAL_VISION=off).');
    return;
  }

  state = 'loading';
  loadError = null;
  console.log('Loading the local object detection model (COCO-SSD)...');

  try {
    await tf.ready();
    console.log(`TensorFlow.js backend: ${tf.getBackend()}`);
    model = await cocoSsd.load({ base: config.localVision.base });
    state = 'ready';
    console.log('Local object detection model is ready.');
  } catch (error) {
    state = 'failed';
    loadError = error instanceof Error ? error.message : String(error);
    model = null;
    console.error('Local object detection model failed to load:', loadError);
  }
}

/** Detect objects in one picture. Uses the model loaded at start. */
export async function detectObjects(
  bytes: Buffer,
  contentType: string,
  options: { headingOffsetDeg?: number } = {},
): Promise<LocalDetection[]> {
  if (state === 'off') {
    throw new AppError(
      503,
      'LOCAL_VISION_OFF',
      'Local object detection is off. Set LOCAL_VISION=on and restart the server.',
    );
  }
  if (state !== 'ready' || !model) {
    throw new AppError(
      503,
      'LOCAL_MODEL_UNAVAILABLE',
      state === 'loading'
        ? 'The local detection model is still loading. Try again in a moment.'
        : `The local detection model did not load. ${loadError ?? ''}`.trim(),
    );
  }

  const image = decodeImage(bytes, contentType);
  const pixels = tf.tensor3d(
    Int32Array.from(image.data),
    [image.height, image.width, 3],
    'int32',
  );

  const offset = options.headingOffsetDeg ?? 0;
  const focal = image.width / 2 / Math.tan((config.localVision.horizontalFovDeg * Math.PI) / 360);

  try {
    const found = await model.detect(pixels, 20, config.localVision.minScore);

    const detections = found.map((item) => {
      const [left, top, width, height] = item.bbox;
      const centreX = left + width / 2;
      const angleDeg =
        (Math.atan2(centreX - image.width / 2, focal) * 180) / Math.PI + offset;
      const clock = clockFromAngle(angleDeg);
      const proximity = proximityFromHeight(height / image.height);
      const box = {
        x: Math.round(left),
        y: Math.round(top),
        width: Math.round(width),
        height: Math.round(height),
      };

      return {
        label: item.class,
        score: Math.round(item.score * 100) / 100,
        box,
        clock,
        direction: DIRECTION_WORDS[clock] ?? 'unknown',
        proximity,
        phrase: `${item.class} at ${clock} O'clock, ${proximityWords(proximity)}.`,
      };
    });

    // Nearest first, then the strongest match, so the first sentence matters most.
    detections.sort(
      (a, b) =>
        PROXIMITY_RANK[a.proximity] - PROXIMITY_RANK[b.proximity] || b.score - a.score,
    );

    return detections;
  } finally {
    pixels.dispose();
  }
}
