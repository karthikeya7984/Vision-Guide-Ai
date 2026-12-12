export type Health = {
  status: string;
  service: string;
  database: 'up' | 'down';
  imageStorage: string;
  sceneDescription: string;
  localDetection: 'off' | 'loading' | 'ready' | 'failed';
  localDetectionError: string | null;
  webSearch: string;
  time: string;
};

export type Proximity = 'very_close' | 'close' | 'medium' | 'far';

export type LocalDetection = {
  label: string;
  score: number;
  box: { x: number; y: number; width: number; height: number };
  clock: number;
  direction: string;
  proximity: Proximity;
  phrase: string;
};

export type RouteSummary = {
  id: string;
  name: string;
  notes: string | null;
  createdAt: string;
  environmentId: string | null;
  pointCount: number;
};

export type RoutePoint = {
  seq: number;
  latitude: number;
  longitude: number;
  heading: number | null;
  recordedAt: string;
};

export type Landmark = {
  id: string;
  seq: number;
  name: string;
  note: string | null;
  imageKey: string | null;
  latitude: number | null;
  longitude: number | null;
};

export type RouteDetail = RouteSummary & {
  distanceMeters: number;
  points: RoutePoint[];
  landmarks: Landmark[];
};

export type Environment = {
  id: string;
  name: string;
  notes: string | null;
  createdAt: string;
  routeCount: number;
};

export type Guidance = {
  status: 'go' | 'arrived' | 'off_route';
  instruction: string;
  distanceToNextMeters: number | null;
  bearingToNextDeg: number | null;
  nextBearingDeg?: number | null;
  turn: 'left' | 'right' | null;
  remainingMeters: number | null;
  note: string;
};

export type ImageRecord = {
  id: string;
  contentType: string;
  byteSize: number;
  description: string | null;
  createdAt: string;
};

export type ImageDetail = ImageRecord & {
  url: string;
};

export type SearchResult = {
  title: string;
  link: string;
  source: string;
  snippet: string;
};

export type FrameResult = {
  model: string;
  headingOffsetDeg: number;
  detections: LocalDetection[];
  scene: SceneResult | null;
  sceneError: string | null;
};

export type SceneResult = {
  description: string;
  context: string | null;
  search: { query: string; results: SearchResult[] } | null;
  searchError?: string;
  imageId?: string;
  url?: string;
};
