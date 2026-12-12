import type { LocalDetection, Proximity } from './types';

/** How many pictures the tracker remembers. */
const HISTORY_SIZE = 3;

/** An object must appear in this many of the remembered pictures. */
const MIN_SEEN = 2;

/** A box that grows by this much means the object is moving closer. */
const CLOSER_RATIO = 1.25;

const RANK: Record<Proximity, number> = {
  very_close: 0,
  close: 1,
  medium: 2,
  far: 3,
};

export type TrackedDetection = LocalDetection & { movingCloser: boolean };

/**
 * Keeps the last three pictures. One picture alone causes flicker and false
 * alarms, so an object is reported only when it appears in two of the three.
 * Boxes are compared by label; a bigger box or a nearer band means the object
 * is moving closer.
 */
export class FrameHistory {
  private frames: LocalDetection[][] = [];

  reset(): void {
    this.frames = [];
  }

  /** Add one picture. Returns the objects that are seen often enough. */
  push(frame: LocalDetection[]): TrackedDetection[] {
    this.frames.push(frame);
    while (this.frames.length > HISTORY_SIZE) this.frames.shift();

    const previous = this.frames.slice(0, -1);
    const seen = new Map<string, number>();

    for (const older of previous) {
      const labels = new Set(older.map((item) => item.label));
      for (const label of labels) seen.set(label, (seen.get(label) ?? 0) + 1);
    }

    return frame
      .filter((item) => (seen.get(item.label) ?? 0) + 1 >= MIN_SEEN)
      .map((item) => ({ ...item, movingCloser: this.isMovingCloser(item) }));
  }

  /** Compare the newest picture with the last older picture that has it. */
  private isMovingCloser(item: LocalDetection): boolean {
    const previous = this.frames.slice(0, -1);

    for (let index = previous.length - 1; index >= 0; index -= 1) {
      const older = previous[index].find((candidate) => candidate.label === item.label);
      if (!older) continue;

      if (item.box.height >= older.box.height * CLOSER_RATIO) return true;
      return RANK[item.proximity] < RANK[older.proximity];
    }

    return false;
  }
}
