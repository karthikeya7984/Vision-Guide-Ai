import type { LocalDetection } from './types';

export type PhoneVisionStatus = 'off' | 'loading' | 'ready' | 'failed';

export type WorkerRequest =
  | { type: 'load' }
  | {
      type: 'detect';
      id: number;
      width: number;
      height: number;
      rgb: ArrayBuffer;
      offsetDeg: number;
    };

export type WorkerResponse =
  | { type: 'ready'; loadMs: number }
  | { type: 'failed'; message: string }
  | { type: 'result'; id: number; ms: number; detections: LocalDetection[] };

type Waiting = {
  resolve: (value: { detections: LocalDetection[]; ms: number }) => void;
  reject: (error: Error) => void;
  timer: number;
};

const DETECT_TIMEOUT_MS = 15_000;
const LOAD_TIMEOUT_MS = 60_000;

/**
 * The phone detection model, managed through a background worker. The page
 * starts it when the guide starts. If it cannot load or fails twice, the page
 * falls back to POST /vision/frame on the server.
 */
export class PhoneVision {
  status: PhoneVisionStatus = 'off';
  loadMs: number | null = null;

  private worker: Worker | null = null;
  private waiting = new Map<number, Waiting>();
  private nextId = 1;
  private loadTimer: number | null = null;
  private readonly onStatus: (status: PhoneVisionStatus, detail: string | null) => void;

  constructor(onStatus: (status: PhoneVisionStatus, detail: string | null) => void) {
    this.onStatus = onStatus;
  }

  get ready(): boolean {
    return this.status === 'ready';
  }

  start(): void {
    if (this.worker) return;

    if (typeof Worker === 'undefined') {
      this.fail('This browser has no background worker. The server checks the pictures.');
      return;
    }

    this.status = 'loading';
    this.onStatus('loading', 'Loading the phone model...');

    try {
      this.worker = new Worker(new URL('./vision-worker.ts', import.meta.url), {
        type: 'module',
      });
    } catch {
      this.fail('The phone model did not start. The server checks the pictures.');
      return;
    }

    this.worker.onmessage = (event: MessageEvent<WorkerResponse>) => this.receive(event.data);
    this.worker.onerror = () => this.fail('The phone model stopped. The server checks the pictures.');

    this.worker.postMessage({ type: 'load' } satisfies WorkerRequest);
    this.loadTimer = window.setTimeout(
      () => this.fail('The phone model did not load in 60 seconds. The server checks the pictures.'),
      LOAD_TIMEOUT_MS,
    );
  }

  /** Check one small picture. Returns the detections and the time taken. */
  detect(
    rgb: ArrayBuffer,
    width: number,
    height: number,
    offsetDeg: number,
  ): Promise<{ detections: LocalDetection[]; ms: number }> {
    if (!this.worker || this.status !== 'ready') {
      return Promise.reject(new Error('The phone model is not ready.'));
    }

    const id = this.nextId;
    this.nextId += 1;

    return new Promise((resolve, reject) => {
      const timer = window.setTimeout(() => {
        this.waiting.delete(id);
        reject(new Error('The picture took too long.'));
      }, DETECT_TIMEOUT_MS);

      this.waiting.set(id, { resolve, reject, timer });
      this.worker?.postMessage(
        { type: 'detect', id, width, height, rgb, offsetDeg } satisfies WorkerRequest,
        [rgb],
      );
    });
  }

  stop(): void {
    this.clearLoadTimer();
    for (const item of this.waiting.values()) {
      window.clearTimeout(item.timer);
      item.reject(new Error('The phone model stopped.'));
    }
    this.waiting.clear();

    this.worker?.terminate();
    this.worker = null;
    this.status = 'off';
    this.onStatus('off', null);
  }

  private receive(message: WorkerResponse): void {
    if (message.type === 'ready') {
      this.clearLoadTimer();
      this.status = 'ready';
      this.loadMs = message.loadMs;
      this.onStatus('ready', `Phone model ready in ${message.loadMs} ms.`);
      return;
    }

    if (message.type === 'failed') {
      this.fail(message.message);
      return;
    }

    const item = this.waiting.get(message.id);
    if (!item) return;

    window.clearTimeout(item.timer);
    this.waiting.delete(message.id);
    item.resolve({ detections: message.detections, ms: message.ms });
  }

  private fail(detail: string): void {
    this.clearLoadTimer();
    this.worker?.terminate();
    this.worker = null;
    this.status = 'failed';

    for (const item of this.waiting.values()) {
      window.clearTimeout(item.timer);
      item.reject(new Error(detail));
    }
    this.waiting.clear();

    this.onStatus('failed', detail);
  }

  private clearLoadTimer(): void {
    if (this.loadTimer !== null) {
      window.clearTimeout(this.loadTimer);
      this.loadTimer = null;
    }
  }
}
