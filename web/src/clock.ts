import type { LocalDetection, Proximity } from './types';

/** Same default as LOCAL_VISION_FOV_DEG on the server. */
const FOV_DEG = 62;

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

/** An object from the model, before the clock and the proximity are added. */
export type FoundObject = {
  label: string;
  score: number;
  box: { x: number; y: number; width: number; height: number };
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

function clockFromAngle(angleDeg: number): number {
  const normalised = ((angleDeg % 360) + 360) % 360;
  const hour = Math.round(normalised / 30) % 12;
  return hour === 0 ? 12 : hour;
}

/**
 * Add the clock hour, the direction word, the proximity band and the phrase,
 * with the same rules as the server model. Nearest first.
 */
export function buildDetections(
  found: FoundObject[],
  width: number,
  height: number,
  offsetDeg: number,
): LocalDetection[] {
  const focal = width / 2 / Math.tan((FOV_DEG * Math.PI) / 360);

  const detections = found.map((item) => {
    const centreX = item.box.x + item.box.width / 2;
    const angleDeg =
      (Math.atan2(centreX - width / 2, focal) * 180) / Math.PI + offsetDeg;
    const clock = clockFromAngle(angleDeg);
    const proximity = proximityFromHeight(item.box.height / height);

    return {
      label: item.label,
      score: Math.round(item.score * 100) / 100,
      box: {
        x: Math.round(item.box.x),
        y: Math.round(item.box.y),
        width: Math.round(item.box.width),
        height: Math.round(item.box.height),
      },
      clock,
      direction: DIRECTION_WORDS[clock] ?? 'unknown',
      proximity,
      phrase: `${item.label} at ${clock} O'clock, ${proximityWords(proximity)}.`,
    };
  });

  detections.sort(
    (a, b) => PROXIMITY_RANK[a.proximity] - PROXIMITY_RANK[b.proximity] || b.score - a.score,
  );

  return detections;
}
