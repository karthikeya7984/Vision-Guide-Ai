import { useCallback, useEffect, useRef, useState } from 'react';
import { api, ApiError } from '../api';
import { beep, sideForClock, unlockAudio } from '../beeps';
import { createRecognition, SpeechQueue } from '../speech';
import { FrameHistory } from '../tracking';
import type { TrackedDetection } from '../tracking';
import { PhoneVision } from '../phone-vision';
import type { PhoneVisionStatus } from '../phone-vision';
import type {
  Environment,
  Guidance,
  LocalDetection,
  RouteSummary,
  SceneResult,
} from '../types';

type TrackPoint = { latitude: number; longitude: number; heading: number | null };

const INTERVAL_CHOICES = [2, 3, 4, 6, 8];
const AUTO_SUMMARY_EVERY = 5;

const COMMAND_HELP = [
  'start guide or stop guide',
  'describe or what is in front',
  'where am I',
  'guide me back',
  'save path',
  'set phone angle',
  'faster or slower',
  'repeat',
  'help',
];

function isClose(detection: LocalDetection): boolean {
  return detection.proximity === 'very_close' || detection.proximity === 'close';
}

type CompassEvent = DeviceOrientationEvent & { webkitCompassHeading?: number };

/** Compass heading in degrees, or null when the phone does not give one. */
function headingFrom(event: Event): number | null {
  const orientation = event as CompassEvent;
  if (typeof orientation.webkitCompassHeading === 'number') {
    return orientation.webkitCompassHeading;
  }
  if (orientation.absolute && orientation.alpha !== null) {
    return (360 - orientation.alpha) % 360;
  }
  return null;
}

/** Average of compass headings, which wrap from 359 to 0. */
function circularMean(headings: number[]): number {
  let sine = 0;
  let cosine = 0;
  for (const heading of headings) {
    const radians = (heading * Math.PI) / 180;
    sine += Math.sin(radians);
    cosine += Math.cos(radians);
  }
  const mean = (Math.atan2(sine, cosine) * 180) / Math.PI;
  return (mean + 360) % 360;
}

/** Keep a difference between two headings inside -180 to 180. */
function normaliseOffset(degrees: number): number {
  return ((((degrees + 180) % 360) + 360) % 360) - 180;
}

function offsetWords(degrees: number): string {
  if (Math.abs(degrees) < 5) return 'straight ahead';
  return `${Math.abs(degrees)} degrees ${degrees > 0 ? 'to the right' : 'to the left'}`;
}

/** iOS asks for motion access first. Android does not ask. */
async function allowCompass(): Promise<boolean> {
  const builder = window.DeviceOrientationEvent as unknown as
    | { requestPermission?: () => Promise<string> }
    | undefined;
  if (!builder?.requestPermission) return true;
  try {
    return (await builder.requestPermission()) === 'granted';
  } catch {
    return false;
  }
}

export function GuidePage() {
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const streamRef = useRef<MediaStream | null>(null);
  const timerRef = useRef<number | null>(null);
  const runningRef = useRef(false);
  const busyRef = useRef(false);
  const intervalRef = useRef(4);
  const autoSummaryRef = useRef(true);
  const framesRef = useRef(0);
  const lastObstacleRef = useRef<{ text: string; at: number }>({ text: '', at: 0 });
  const trackRef = useRef<TrackPoint[]>([]);
  const watchIdRef = useRef<number | null>(null);
  const headingRef = useRef<number | null>(null);
  const guideTimerRef = useRef<number | null>(null);
  const guideRouteRef = useRef('');
  const lastGuidanceRef = useRef('');
  const voiceOnRef = useRef(false);
  const recognitionRef = useRef<ReturnType<typeof createRecognition>>(null);
  const restartTimerRef = useRef<number | null>(null);

  const [running, setRunning] = useState(false);
  const [starting, setStarting] = useState(false);
  const [cameraError, setCameraError] = useState<string | null>(null);
  const [frameError, setFrameError] = useState<string | null>(null);
  const [detections, setDetections] = useState<TrackedDetection[] | null>(null);
  const [scene, setScene] = useState<SceneResult | null>(null);
  const [sceneNote, setSceneNote] = useState<string | null>(null);
  const [intervalSec, setIntervalSec] = useState(4);
  const [autoSummary, setAutoSummary] = useState(true);
  const [frameCount, setFrameCount] = useState(0);
  const [lastSpoken, setLastSpoken] = useState<string | null>(null);
  const [voiceOn, setVoiceOn] = useState(false);
  const [voiceError, setVoiceError] = useState<string | null>(null);
  const [heard, setHeard] = useState<string | null>(null);
  const [speechUnavailable, setSpeechUnavailable] = useState(false);

  const [routes, setRoutes] = useState<RouteSummary[]>([]);
  const [environments, setEnvironments] = useState<Environment[]>([]);
  const [routeId, setRouteId] = useState('');
  const [environmentId, setEnvironmentId] = useState('');
  const [placeName, setPlaceName] = useState('');
  const [trackCount, setTrackCount] = useState(0);
  const [savingPath, setSavingPath] = useState(false);
  const [guidance, setGuidance] = useState<Guidance | null>(null);
  const [guiding, setGuiding] = useState(false);
  const [pathNote, setPathNote] = useState<string | null>(null);

  // Danger warnings speak before answers. A warning that arrives during a
  // summary stops the summary, and the summary speaks again after the warning.
  const [speech] = useState(() => new SpeechQueue());

  // One picture flickers. An object is reported only when two of the last
  // three pictures show it, and a growing box means it is moving closer.
  const [history] = useState(() => new FrameHistory());

  // The phone checks the small pictures in a background worker. When the
  // phone model is loading or has failed, the server does the detection.
  const phoneRef = useRef<PhoneVision | null>(null);
  const phoneFailuresRef = useRef(0);
  const timingRef = useRef<{ source: 'phone' | 'server' | ''; total: number; count: number }>({
    source: '',
    total: 0,
    count: 0,
  });
  // Spoken phone-angle setup. The saved value keeps the same key as before.
  const calibrateStepRef = useRef<'idle' | 'chest' | 'front'>('idle');
  const chestHeadingRef = useRef<number | null>(null);
  const [calibrateStep, setCalibrateStep] = useState<'idle' | 'chest' | 'front'>('idle');
  const [calibrateNote, setCalibrateNote] = useState<string | null>(null);
  const [offsetDeg, setOffsetDeg] = useState(() => {
    const saved = Number(window.localStorage.getItem('vg.headingOffset'));
    return Number.isFinite(saved) ? saved : 0;
  });

  const [visionStatus, setVisionStatus] = useState<PhoneVisionStatus>('off');
  const [visionNote, setVisionNote] = useState<string | null>(null);
  const [timing, setTiming] = useState<{
    source: 'phone' | 'server';
    lastMs: number;
    avgMs: number;
    count: number;
  } | null>(null);

  const say = useCallback(
    (text: string, priority: 'danger' | 'answer' = 'answer') => {
      if (priority === 'answer') setLastSpoken(text);
      if (!speech.say(text, priority)) setSpeechUnavailable(true);
    },
    [speech],
  );

  const loadMemory = useCallback(async () => {
    try {
      const [routeList, placeList] = await Promise.all([
        api.listRoutes(),
        api.listEnvironments(),
      ]);
      setRoutes(routeList.routes);
      setEnvironments(placeList.environments);
    } catch {
      // The server may be down. Guide mode still works for detection.
    }
  }, []);

  useEffect(() => {
    void loadMemory();
  }, [loadMemory]);

  /* Compass heading. Brain 2 uses it to say left and right, and the spoken
     phone angle setup reads it twice. */
  useEffect(() => {
    const onOrientation = (event: Event) => {
      const heading = headingFrom(event);
      if (heading !== null) headingRef.current = heading;
    };
    window.addEventListener('deviceorientationabsolute', onOrientation);
    window.addEventListener('deviceorientation', onOrientation);
    return () => {
      window.removeEventListener('deviceorientationabsolute', onOrientation);
      window.removeEventListener('deviceorientation', onOrientation);
    };
  }, []);

  useEffect(() => {
    intervalRef.current = intervalSec;
  }, [intervalSec]);

  useEffect(() => {
    autoSummaryRef.current = autoSummary;
  }, [autoSummary]);

  const stopTrack = useCallback(() => {
    if (watchIdRef.current !== null) {
      navigator.geolocation.clearWatch(watchIdRef.current);
      watchIdRef.current = null;
    }
  }, []);

  const stopGuidance = useCallback(() => {
    if (guideTimerRef.current !== null) {
      window.clearInterval(guideTimerRef.current);
      guideTimerRef.current = null;
    }
    guideRouteRef.current = '';
    lastGuidanceRef.current = '';
    setGuiding(false);
    setGuidance(null);
  }, []);

  const stopEverything = useCallback(() => {
    runningRef.current = false;
    setRunning(false);
    if (timerRef.current !== null) {
      window.clearTimeout(timerRef.current);
      timerRef.current = null;
    }
    stopTrack();
    stopGuidance();
    streamRef.current?.getTracks().forEach((track) => track.stop());
    streamRef.current = null;
    phoneRef.current?.stop();
    phoneRef.current = null;
    calibrateStepRef.current = 'idle';
    setCalibrateStep('idle');
    speech.clear();
  }, [speech, stopGuidance, stopTrack]);

  useEffect(() => {
    return () => {
      runningRef.current = false;
      if (timerRef.current !== null) window.clearTimeout(timerRef.current);
      if (restartTimerRef.current !== null) window.clearTimeout(restartTimerRef.current);
      if (watchIdRef.current !== null) navigator.geolocation.clearWatch(watchIdRef.current);
      if (guideTimerRef.current !== null) window.clearInterval(guideTimerRef.current);
      streamRef.current?.getTracks().forEach((track) => track.stop());
      phoneRef.current?.stop();
      recognitionRef.current?.abort();
      speech.clear();
    };
  }, [speech]);

  /* ---------- brain 1 and 3: one photo, one request ---------- */

  async function grabImage(): Promise<Blob | null> {
    const video = videoRef.current;
    if (!video || video.videoWidth === 0) return null;

    const scale = Math.min(1, 640 / Math.max(video.videoWidth, video.videoHeight));
    const canvas = document.createElement('canvas');
    canvas.width = Math.round(video.videoWidth * scale);
    canvas.height = Math.round(video.videoHeight * scale);
    const context = canvas.getContext('2d');
    if (!context) return null;
    context.drawImage(video, 0, 0, canvas.width, canvas.height);

    return new Promise<Blob | null>((resolve) =>
      canvas.toBlob(resolve, 'image/jpeg', 0.7),
    );
  }

  /** A small RGB picture for the phone model: 320 pixels on the long side. */
  function grabSmallPixels(): { rgb: ArrayBuffer; width: number; height: number } | null {
    const video = videoRef.current;
    if (!video || video.videoWidth === 0) return null;

    const scale = Math.min(1, 320 / Math.max(video.videoWidth, video.videoHeight));
    const width = Math.round(video.videoWidth * scale);
    const height = Math.round(video.videoHeight * scale);

    const canvas = document.createElement('canvas');
    canvas.width = width;
    canvas.height = height;
    const context = canvas.getContext('2d', { willReadFrequently: true });
    if (!context) return null;
    context.drawImage(video, 0, 0, width, height);

    const rgba = context.getImageData(0, 0, width, height).data;
    const rgb = new Uint8Array(width * height * 3);
    for (let source = 0, target = 0; source < rgba.length; source += 4) {
      rgb[target] = rgba[source];
      rgb[target + 1] = rgba[source + 1];
      rgb[target + 2] = rgba[source + 2];
      target += 3;
    }

    return { rgb: rgb.buffer, width, height };
  }

  function recordTiming(source: 'phone' | 'server', ms: number) {
    const sum = timingRef.current;
    if (sum.source !== source) {
      sum.source = source;
      sum.total = 0;
      sum.count = 0;
    }
    sum.total += ms;
    sum.count += 1;
    setTiming({
      source,
      lastMs: Math.round(ms),
      avgMs: Math.round(sum.total / sum.count),
      count: sum.count,
    });
  }

  /** The 3-picture rule, the beeps and the warning all live here. */
  function applyDetections(found: LocalDetection[]) {
    framesRef.current += 1;
    setFrameCount(framesRef.current);
    const tracked = history.push(found);
    setDetections(tracked);
    setFrameError(null);

    const closeOnes = tracked.filter(isClose).slice(0, 2);
    if (closeOnes.length === 0) return;

    const text = closeOnes
      .map((item) => (item.movingCloser ? `${item.phrase} Moving closer.` : item.phrase))
      .join(' ');
    const now = Date.now();
    const repeat = lastObstacleRef.current;
    if (text === repeat.text && now - repeat.at <= 8000) return;

    lastObstacleRef.current = { text, at: now };
    // A beep gives the side before the words start.
    const side = sideForClock(closeOnes[0].clock);
    if (side) beep(side);
    say(text, 'danger');
  }

  /** Brain 3 needs the server, so only summaries upload a picture. */
  async function addSummary(offset: number) {
    const blob = await grabImage();
    if (!blob) return;

    try {
      const result = await api.analyzeFrame(blob, offset, { describe: true, detect: false });
      if (result.scene) {
        setScene(result.scene);
        setSceneNote(result.scene.searchError ?? null);
        say(result.scene.context ?? result.scene.description);
      }
      if (result.sceneError) setSceneNote(result.sceneError);
    } catch (caught) {
      setSceneNote(caught instanceof ApiError ? caught.message : 'The summary failed.');
    }
  }

  async function runFrame(options: { description?: boolean } = {}) {
    if (busyRef.current) return;
    busyRef.current = true;
    const wantsDescription = options.description === true;

    try {
      const offset = Number(window.localStorage.getItem('vg.headingOffset') ?? '0') || 0;
      const phone = phoneRef.current;

      if (phone?.ready) {
        const pixels = grabSmallPixels();
        if (!pixels) return;

        try {
          const started = performance.now();
          const local = await phone.detect(pixels.rgb, pixels.width, pixels.height, offset);
          recordTiming('phone', performance.now() - started);
          applyDetections(local.detections);
          if (wantsDescription) await addSummary(offset);
          return;
        } catch (error) {
          phoneFailuresRef.current += 1;
          setVisionNote(
            error instanceof Error ? error.message : 'The phone detection failed.',
          );
          if (phoneFailuresRef.current >= 2) {
            phone.stop();
            setVisionNote('Phone detection failed twice. The server checks the pictures now.');
          }
        }
      }

      const blob = await grabImage();
      if (!blob) return;

      const started = performance.now();
      const result = await api.analyzeFrame(blob, offset, { describe: wantsDescription });
      recordTiming('server', performance.now() - started);
      applyDetections(result.detections);

      if (result.scene) {
        setScene(result.scene);
        setSceneNote(result.scene.searchError ?? null);
        say(result.scene.context ?? result.scene.description);
      }
      if (result.sceneError) setSceneNote(result.sceneError);
    } catch (caught) {
      setFrameError(
        caught instanceof ApiError ? caught.message : 'The picture could not be analysed.',
      );
    } finally {
      busyRef.current = false;
    }
  }

  async function autoSummaryDue(): Promise<boolean> {
    return autoSummaryRef.current && framesRef.current % AUTO_SUMMARY_EVERY === 0;
  }

  function scheduleNext() {
    if (!runningRef.current) return;
    timerRef.current = window.setTimeout(() => {
      void (async () => {
        const withSummary = await autoSummaryDue();
        await runFrame({ description: withSummary });
        scheduleNext();
      })();
    }, intervalRef.current * 1000);
  }

  async function startGuide() {
    if (runningRef.current) return;
    setCameraError(null);
    setFrameError(null);
    setStarting(true);
    // The click lets the browser play beeps later.
    unlockAudio();
    speech.dropAnswers();

    phoneFailuresRef.current = 0;
    if (!phoneRef.current) {
      phoneRef.current = new PhoneVision((status, detail) => {
        setVisionStatus(status);
        setVisionNote(detail);
      });
    }
    phoneRef.current.start();

    if (!navigator.mediaDevices?.getUserMedia) {
      setCameraError('This browser has no camera access. Open the app with https or on localhost.');
      setStarting(false);
      return;
    }

    try {
      const stream = await navigator.mediaDevices.getUserMedia({
        video: { facingMode: { ideal: 'environment' }, width: { ideal: 1280 } },
        audio: false,
      });
      streamRef.current = stream;
      if (videoRef.current) {
        videoRef.current.srcObject = stream;
        await videoRef.current.play();
      }
    } catch {
      setCameraError('The browser did not allow the camera. Allow camera access and try again.');
      setStarting(false);
      return;
    }

    runningRef.current = true;
    setRunning(true);
    setStarting(false);
    framesRef.current = 0;
    setFrameCount(0);
    history.reset();
    say('Guide mode is on. The camera takes a picture every few seconds.');

    startTrack();
    await runFrame({ description: false });
    scheduleNext();
  }

  /* ---------- brain 2: indoor spatial memory ---------- */

  function startTrack() {
    if (!navigator.geolocation) {
      setPathNote('This browser has no location support. Path memory is off.');
      return;
    }
    if (watchIdRef.current !== null) return;

    watchIdRef.current = navigator.geolocation.watchPosition(
      (position) => {
        const point: TrackPoint = {
          latitude: position.coords.latitude,
          longitude: position.coords.longitude,
          heading:
            position.coords.heading !== null && Number.isFinite(position.coords.heading)
              ? position.coords.heading
              : null,
        };
        const last = trackRef.current[trackRef.current.length - 1];
        if (
          !last ||
          Math.abs(last.latitude - point.latitude) > 0.00002 ||
          Math.abs(last.longitude - point.longitude) > 0.00002
        ) {
          trackRef.current.push(point);
          setTrackCount(trackRef.current.length);
        }
      },
      () => {
        setPathNote('Location is not available. Allow location to save paths and guide back.');
      },
      { enableHighAccuracy: true, maximumAge: 2000, timeout: 15000 },
    );
  }

  async function savePath() {
    const name = placeName.trim() || `Walk ${new Date().toLocaleString()}`;
    const points = trackRef.current;
    if (points.length < 2) {
      say('Walk a few steps first. Then save the path.');
      setPathNote('A path needs at least two location points.');
      return;
    }

    setSavingPath(true);
    setPathNote(null);
    try {
      const created = await api.createRoute(name, '', environmentId || null);
      for (let start = 0; start < points.length; start += 100) {
        await api.addPoints(created.id, points.slice(start, start + 100));
      }
      trackRef.current = [];
      setTrackCount(0);
      setPlaceName('');
      await loadMemory();
      setRouteId(created.id);
      say(`Path saved as ${name}.`);
      setPathNote(`Path saved as ${name} with ${points.length} points.`);
    } catch (caught) {
      const message = caught instanceof ApiError ? caught.message : 'The path was not saved.';
      setPathNote(message);
      say(message);
    } finally {
      setSavingPath(false);
    }
  }

  function guideBack() {
    const chosen = guideRouteRef.current || routeId;
    if (!chosen) {
      say('Choose a saved path first.');
      setPathNote('Choose a saved path, then ask for guidance.');
      return;
    }
    if (!navigator.geolocation) {
      say('This browser has no location support, so guidance cannot start.');
      return;
    }

    stopGuidance();
    guideRouteRef.current = chosen;
    setGuiding(true);

    const ask = async () => {
      navigator.geolocation.getCurrentPosition(
        (position) => {
          void (async () => {
            try {
              const result = await api.guidance(
                chosen,
                position.coords.latitude,
                position.coords.longitude,
                headingRef.current,
              );
              setGuidance(result);
              if (result.instruction !== lastGuidanceRef.current) {
                lastGuidanceRef.current = result.instruction;
                say(result.instruction);
              }
              if (result.status === 'arrived') stopGuidance();
            } catch (caught) {
              const message =
                caught instanceof ApiError ? caught.message : 'Guidance stopped.';
              setPathNote(message);
              say(message);
              stopGuidance();
            }
          })();
        },
        () => {
          setPathNote('Location is not available, so guidance stopped.');
          stopGuidance();
        },
        { enableHighAccuracy: true, maximumAge: 2000, timeout: 15000 },
      );
    };

    void ask();
    guideTimerRef.current = window.setInterval(() => void ask(), 4000);
  }

  /* ---------- voice commands ---------- */

  const handleCommand = useCallback(
    (raw: string) => {
      const text = raw.toLowerCase().trim();
      setHeard(raw);

      // While the phone angle setup runs, a short answer moves to the next step.
      if (calibrateStepRef.current !== 'idle') {
        if (/(ready|yes|done|next|ok)\b/.test(text)) {
          void calibrationReady();
          return;
        }
        if (/(cancel|never mind)/.test(text)) {
          cancelCalibration();
          return;
        }
      }

      if (/(set phone angle|phone angle|calibrate)/.test(text)) {
        void startCalibration();
        return;
      }

      if (/\b(stop|stop guide|stop camera)\b/.test(text)) {
        stopEverything();
        say('Guide mode stopped.');
        return;
      }
      if (/\b(start|start guide)\b/.test(text)) {
        if (!runningRef.current) void startGuide();
        return;
      }
      if (/(describe|what is in front|what is around|scene)/.test(text)) {
        void runFrame({ description: true });
        return;
      }
      if (/(where am i|where am i right now)/.test(text)) {
        navigator.geolocation?.getCurrentPosition(
          (position) => {
            const name = placeName.trim();
            say(
              `${name ? `You are in ${name}. ` : ''}Position ${position.coords.latitude.toFixed(5)}, ${position.coords.longitude.toFixed(5)}. I cannot measure rooms.`,
            );
          },
          () => say('Location is not available, so I cannot say where you are.'),
        );
        return;
      }
      if (/(guide me back|guide back|take me back|find my path)/.test(text)) {
        guideBack();
        return;
      }
      if (/(save path|save this path|remember this path)/.test(text)) {
        void savePath();
        return;
      }
      if (/(faster|quicker)/.test(text)) {
        const next = Math.max(2, intervalSec - 1);
        setIntervalSec(next);
        say(`A picture every ${next} seconds.`);
        return;
      }
      if (/(slower|fewer pictures)/.test(text)) {
        const next = Math.min(8, intervalSec + 1);
        setIntervalSec(next);
        say(`A picture every ${next} seconds.`);
        return;
      }
      if (/(repeat|again)/.test(text)) {
        if (lastSpoken) say(lastSpoken);
        return;
      }
      if (/(help|commands)/.test(text)) {
        say(`You can say: ${COMMAND_HELP.join(', ')}.`);
        return;
      }

      say('I did not understand that. Say help for the commands.');
    },
    [environmentId, intervalSec, lastSpoken, placeName, routeId, say, stopEverything],
  );

  /* ---------- spoken phone angle setup ---------- */

  function setCalibrate(step: 'idle' | 'chest' | 'front') {
    calibrateStepRef.current = step;
    setCalibrateStep(step);
  }

  /** Wait about a second and average the compass, to cut out hand shake. */
  function readCompass(): Promise<number | null> {
    return new Promise((resolve) => {
      const samples: number[] = [];
      if (headingRef.current !== null) samples.push(headingRef.current);

      const collect = (event: Event) => {
        const heading = headingFrom(event);
        if (heading !== null) samples.push(heading);
      };
      window.addEventListener('deviceorientationabsolute', collect);
      window.addEventListener('deviceorientation', collect);

      window.setTimeout(() => {
        window.removeEventListener('deviceorientationabsolute', collect);
        window.removeEventListener('deviceorientation', collect);
        resolve(samples.length === 0 ? null : circularMean(samples));
      }, 1200);
    });
  }

  async function startCalibration() {
    setCalibrateNote(null);
    const allowed = await allowCompass();
    if (!allowed) {
      const note = 'The compass is not allowed. Allow motion access, then try again.';
      setCalibrateNote(note);
      say(note);
      return;
    }

    setCalibrate('chest');
    say(
      'Hold the phone flat in front of you, pointing straight ahead. Keep your body still. Then tap Ready.',
    );
  }

  async function calibrationReady() {
    const step = calibrateStepRef.current;

    if (step === 'chest') {
      const chest = await readCompass();
      if (chest === null) {
        setCalibrate('idle');
        const note = 'The compass did not answer. Move the phone in a figure of eight, then try again.';
        setCalibrateNote(note);
        say(note);
        return;
      }

      chestHeadingRef.current = chest;
      setCalibrate('front');
      say(
        'Now hold the phone the way you walk with it, pointing where the camera looks. Keep your body still, then tap Ready.',
      );
      return;
    }

    if (step === 'front') {
      const front = await readCompass();
      const chest = chestHeadingRef.current;

      if (front === null || chest === null) {
        setCalibrate('idle');
        const note = 'The compass did not answer. The phone angle did not change.';
        setCalibrateNote(note);
        say(note);
        return;
      }

      const offset = Math.round(normaliseOffset(front - chest) / 5) * 5;
      window.localStorage.setItem('vg.headingOffset', String(offset));
      setOffsetDeg(offset);
      setCalibrate('idle');
      setCalibrateNote(`Saved. Clock directions use ${offsetWords(offset)}.`);
      say(`The phone angle is saved. ${offsetWords(offset)}.`);
    }
  }

  function cancelCalibration() {
    setCalibrate('idle');
    setCalibrateNote('The phone angle did not change.');
    say('The phone angle did not change.');
  }

  const startListening = useCallback(() => {
    const recognition = createRecognition();
    if (!recognition) {
      setVoiceError('This browser has no speech recognition. Use Chrome on Android.');
      setVoiceOn(false);
      voiceOnRef.current = false;
      return;
    }

    recognitionRef.current = recognition;
    recognition.onresult = (event) => {
      let transcript = '';
      for (let index = event.resultIndex; index < event.results.length; index += 1) {
        const part = event.results[index];
        if (part?.[0]?.transcript) transcript += part[0].transcript;
      }
      if (transcript.trim()) handleCommand(transcript);
    };
    recognition.onerror = (event) => {
      if (event.error === 'not-allowed' || event.error === 'service-not-allowed') {
        setVoiceError('The browser did not allow the microphone. Allow it and try again.');
        setVoiceOn(false);
        voiceOnRef.current = false;
      }
    };
    recognition.onend = () => {
      if (!voiceOnRef.current) return;
      restartTimerRef.current = window.setTimeout(() => {
        try {
          recognition.start();
        } catch {
          // Already running.
        }
      }, 400);
    };

    try {
      recognition.start();
      setVoiceError(null);
      setVoiceOn(true);
      voiceOnRef.current = true;
      say('Voice commands are on. Say help to hear the commands.');
    } catch {
      setVoiceError('The microphone did not start. Try again.');
    }
  }, [handleCommand, say]);

  function stopListening() {
    voiceOnRef.current = false;
    setVoiceOn(false);
    if (restartTimerRef.current !== null) {
      window.clearTimeout(restartTimerRef.current);
      restartTimerRef.current = null;
    }
    recognitionRef.current?.stop();
    recognitionRef.current = null;
    speech.clear();
  }

  const nearest = detections?.[0] ?? null;

  return (
    <div>
      <h1 className="h3">Guide mode</h1>
      <p className="text-secondary">
        Use the back camera on your phone. The app takes a picture every few
        seconds by itself. Three helpers work at the same time: obstacle
        directions, path memory, and a scene summary. Speak a command to ask
        for more.
      </p>

      <div className="alert alert-warning" role="note">
        <strong>Safety notice.</strong> These helpers can miss obstacles. Keep
        your cane and your attention. Distances are estimates from the picture.
      </div>

      <div className="row g-4">
        <div className="col-lg-7">
          <div className="vg-card p-3">
            <div className="ratio ratio-4x3 bg-dark rounded overflow-hidden">
              <video
                ref={videoRef}
                muted
                playsInline
                aria-label="Back camera preview"
                style={{ objectFit: 'cover' }}
              />
            </div>

            <div className="d-flex flex-wrap gap-2 mt-3">
              {!running ? (
                <button
                  className="btn btn-primary btn-lg"
                  type="button"
                  onClick={() => void startGuide()}
                  disabled={starting}
                >
                  <i className="bi bi-camera-video me-1" aria-hidden="true" />
                  {starting ? 'Starting...' : 'Start guide'}
                </button>
              ) : (
                <button className="btn btn-danger btn-lg" type="button" onClick={stopEverything}>
                  Stop guide
                </button>
              )}

              <button
                className="btn btn-outline-primary"
                type="button"
                onClick={() => void runFrame({ description: true })}
                disabled={!running}
              >
                Describe scene
              </button>

              {voiceOn ? (
                <button className="btn btn-outline-secondary" type="button" onClick={stopListening}>
                  Voice commands on, stop
                </button>
              ) : (
                <button
                  className="btn btn-outline-primary"
                  type="button"
                  onClick={startListening}
                >
                  <i className="bi bi-mic me-1" aria-hidden="true" />
                  Voice commands
                </button>
              )}
            </div>

            {cameraError && <p className="text-danger small mt-3 mb-0">{cameraError}</p>}
            {voiceError && <p className="text-danger small mt-2 mb-0">{voiceError}</p>}
            <p className="small text-secondary mt-2 mb-0">
              Danger warnings speak before answers. Left is one low beep. Right is
              two high beeps.
            </p>
            {speechUnavailable && (
              <p className="small text-secondary mt-2 mb-0">
                This browser cannot speak. Read the text on the screen.
              </p>
            )}

            <dl className="row small text-secondary mt-3 mb-0">
              <dt className="col-6">Pictures taken</dt>
              <dd className="col-6 text-end mb-1">{frameCount}</dd>
              <dt className="col-6">Path points</dt>
              <dd className="col-6 text-end mb-1">{trackCount}</dd>
              <dt className="col-6">Heard command</dt>
              <dd className="col-6 text-end mb-0">{heard ?? '-'}</dd>
            </dl>
          </div>

          <div className="vg-card p-3 mt-3" aria-live="polite">
            <h2 className="h6 text-uppercase text-secondary">Obstacles</h2>
            {!detections && <p className="text-secondary mb-0">Start the guide to see objects.</p>}
            {detections && detections.length === 0 && (
              <p className="mb-0">
                No object was seen in 2 of the last 3 pictures.
              </p>
            )}
            {nearest && (
              <p className="fw-semibold mb-2">
                Nearest: {nearest.label}, {nearest.direction}, {nearest.clock} O&apos;clock.
                {nearest.movingCloser ? ' Moving closer.' : ''}
              </p>
            )}
            {detections && detections.length > 0 && (
              <ul className="mb-0 ps-3">
                {detections.slice(0, 8).map((item, index) => (
                  <li key={`${item.label}-${index}`}>
                    {item.phrase}
                    {item.movingCloser ? ' Moving closer.' : ''} ({Math.round(item.score * 100)}{' '}
                    percent)
                  </li>
                ))}
              </ul>
            )}
            <p className="small text-secondary mt-2 mb-0">
              An object is reported only when 2 of the last 3 pictures show it.
              The newest picture gives the direction.
            </p>
            {frameError && <p className="text-danger small mt-2 mb-0">{frameError}</p>}
          </div>

          <div className="vg-card p-3 mt-3" aria-live="polite">
            <h2 className="h6 text-uppercase text-secondary">Scene summary</h2>
            {scene ? (
              <>
                <p className="mb-2">{scene.description}</p>
                {scene.context && <p className="mb-2">{scene.context}</p>}
              </>
            ) : (
              <p className="text-secondary mb-0">
                No summary yet. It appears when you say describe, or every few
                pictures when the automatic summary is on.
              </p>
            )}
            {sceneNote && <p className="small text-secondary mb-0">{sceneNote}</p>}
          </div>
        </div>

        <div className="col-lg-5">
          <div className="vg-card p-3">
            <h2 className="h6 text-uppercase text-secondary">Detection</h2>
            <p className="small mb-1">
              Phone model:{' '}
              <span
                className={`badge ${
                  visionStatus === 'ready'
                    ? 'text-bg-success'
                    : visionStatus === 'failed'
                      ? 'text-bg-warning'
                      : 'text-bg-secondary'
                }`}
              >
                {visionStatus}
              </span>
            </p>
            {timing && (
              <p className="small mb-1">
                Last {timing.lastMs} ms, average {timing.avgMs} ms over {timing.count}{' '}
                picture(s) on the {timing.source === 'phone' ? 'phone' : 'server'}.
              </p>
            )}
            <p className="small text-secondary mb-3">
              {visionNote ??
                'The phone checks pictures in a background worker. The server is the fallback. Pictures go to the server only for a scene summary.'}
            </p>

            <h2 className="h6 text-uppercase text-secondary">Picture timing</h2>
            <label className="form-label" htmlFor="guide-interval">
              Take a picture every
            </label>
            <select
              id="guide-interval"
              className="form-select"
              value={intervalSec}
              onChange={(event) => setIntervalSec(Number(event.target.value))}
            >
              {INTERVAL_CHOICES.map((seconds) => (
                <option key={seconds} value={seconds}>
                  {seconds} seconds
                </option>
              ))}
            </select>

            <div className="form-check form-switch mt-3">
              <input
                className="form-check-input"
                type="checkbox"
                role="switch"
                id="auto-summary"
                checked={autoSummary}
                onChange={(event) => setAutoSummary(event.target.checked)}
              />
              <label className="form-check-label" htmlFor="auto-summary">
                Automatic scene summary every {AUTO_SUMMARY_EVERY} pictures
              </label>
            </div>

            <h2 className="h6 text-uppercase text-secondary mt-3">Phone angle</h2>
            <p className="small mb-1" aria-live="polite">
              Saved: {offsetWords(offsetDeg)}. Clock directions use this angle.
            </p>

            {calibrateStep === 'idle' ? (
              <button
                className="btn btn-outline-primary"
                type="button"
                onClick={() => void startCalibration()}
              >
                <i className="bi bi-compass me-1" aria-hidden="true" />
                Set phone angle
              </button>
            ) : (
              <div className="vg-card p-2">
                <p className="small mb-2">
                  {calibrateStep === 'chest'
                    ? 'Step 1 of 2. Hold the phone flat in front of you, pointing straight ahead. Keep your body still.'
                    : 'Step 2 of 2. Hold the phone the way you walk with it, pointing where the camera looks.'}
                </p>
                <div className="d-flex flex-wrap gap-2">
                  <button
                    className="btn btn-primary"
                    type="button"
                    onClick={() => void calibrationReady()}
                  >
                    Ready
                  </button>
                  <button
                    className="btn btn-outline-secondary"
                    type="button"
                    onClick={cancelCalibration}
                  >
                    Cancel
                  </button>
                </div>
              </div>
            )}

            <p className="small text-secondary mt-2 mb-0" aria-live="polite">
              {calibrateNote ??
                'You can say set phone angle. The app reads the compass twice and saves the difference. No number is needed.'}
            </p>

            <button
              className="btn btn-outline-secondary btn-sm mt-2"
              type="button"
              onClick={() => lastSpoken && say(lastSpoken)}
              disabled={!lastSpoken}
            >
              Repeat last message
            </button>
          </div>

          <div className="vg-card p-3 mt-3">
            <h2 className="h6 text-uppercase text-secondary">Saved path</h2>
            <p className="small text-secondary">
              Guide mode records your location while it runs. Save it to find
              your way back later.
            </p>

            <label className="form-label" htmlFor="guide-place">
              Place (optional)
            </label>
            <select
              id="guide-place"
              className="form-select"
              value={environmentId}
              onChange={(event) => setEnvironmentId(event.target.value)}
            >
              <option value="">No place</option>
              {environments.map((place) => (
                <option key={place.id} value={place.id}>
                  {place.name}
                </option>
              ))}
            </select>

            <label className="form-label mt-2" htmlFor="guide-path-name">
              Path name
            </label>
            <input
              id="guide-path-name"
              className="form-control"
              value={placeName}
              maxLength={120}
              onChange={(event) => setPlaceName(event.target.value)}
              placeholder="For example: Door to desk"
            />

            <button
              className="btn btn-outline-primary mt-3"
              type="button"
              onClick={() => void savePath()}
              disabled={savingPath}
            >
              {savingPath ? 'Saving...' : `Save path (${trackCount} points)`}
            </button>

            <hr />

            <label className="form-label" htmlFor="guide-route">
              Saved path to follow
            </label>
            <select
              id="guide-route"
              className="form-select"
              value={routeId}
              onChange={(event) => setRouteId(event.target.value)}
            >
              <option value="">Choose a path</option>
              {routes.map((route) => (
                <option key={route.id} value={route.id}>
                  {route.name} ({route.pointCount} points)
                </option>
              ))}
            </select>

            <div className="d-flex gap-2 mt-3">
              {guiding ? (
                <button className="btn btn-danger" type="button" onClick={stopGuidance}>
                  Stop guidance
                </button>
              ) : (
                <button className="btn btn-primary" type="button" onClick={guideBack}>
                  <i className="bi bi-compass me-1" aria-hidden="true" />
                  Guide me back
                </button>
              )}
            </div>

            {guidance && (
              <div
                className={`alert mt-3 mb-0 ${
                  guidance.status === 'off_route' ? 'alert-warning' : 'alert-info'
                }`}
              >
                <p className="fw-semibold mb-1">{guidance.instruction}</p>
                <p className="small mb-0">{guidance.note}</p>
              </div>
            )}

            {pathNote && <p className="small text-secondary mt-2 mb-0">{pathNote}</p>}
          </div>

          <div className="vg-card p-3 mt-3">
            <h2 className="h6 text-uppercase text-secondary">Voice commands</h2>
            <ul className="small mb-0 ps-3">
              {COMMAND_HELP.map((command) => (
                <li key={command}>{command}</li>
              ))}
            </ul>
            <p className="small text-secondary mt-2 mb-0">
              Voice commands need Chrome on Android, or Chrome on a computer.
              The microphone needs https or localhost.
            </p>
          </div>
        </div>
      </div>
    </div>
  );
}
