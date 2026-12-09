export type Health = {
  status: string;
  service: string;
  database: 'up' | 'down';
  imageStorage: string;
  sceneDescription: string;
  time: string;
};

export type RouteSummary = {
  id: string;
  name: string;
  notes: string | null;
  createdAt: string;
  pointCount: number;
};

export type RoutePoint = {
  seq: number;
  latitude: number;
  longitude: number;
  heading: number | null;
  recordedAt: string;
};

export type RouteDetail = RouteSummary & {
  distanceMeters: number;
  points: RoutePoint[];
};

export type SceneResult = {
  description: string;
  imageId?: string;
  url?: string;
};
