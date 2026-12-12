import type {
  Environment,
  FrameResult,
  Guidance,
  Health,
  ImageDetail,
  ImageRecord,
  Landmark,
  LocalDetection,
  RouteDetail,
  RouteSummary,
  SceneResult,
} from './types';

const configuredApiUrl = import.meta.env.VITE_API_URL as string | undefined;

// On an https page, a plain http API link is blocked as mixed content, and a
// phone cannot reach this computer's 127.0.0.1. Use the same origin then;
// Vite (dev) and any reverse proxy forward /api to the API.
function resolveBaseUrl(): string {
  const sameOrigin = '/api/v1';
  const localApi = 'http://127.0.0.1:4000/api/v1';
  const isHttps = window.location.protocol === 'https:';

  if (!configuredApiUrl) return isHttps ? sameOrigin : localApi;
  if (isHttps && /^https?:\/\/(127\.0\.0\.1|localhost)\b/.test(configuredApiUrl)) {
    return sameOrigin;
  }
  return configuredApiUrl;
}

const baseUrl = resolveBaseUrl();

const apiKey = import.meta.env.VITE_API_KEY as string | undefined;

export class ApiError extends Error {
  readonly status: number;
  readonly code: string;

  constructor(status: number, code: string, message: string) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

async function request<T>(path: string, init: RequestInit = {}): Promise<T> {
  const headers = new Headers(init.headers);
  if (apiKey) headers.set('x-api-key', apiKey);

  let response: Response;
  try {
    response = await fetch(`${baseUrl}${path}`, { ...init, headers });
  } catch {
    throw new ApiError(
      0,
      'NETWORK_ERROR',
      'The server did not answer. Start the API server and check VITE_API_URL.',
    );
  }

  if (response.status === 204) {
    return undefined as T;
  }

  const text = await response.text();
  const payload = text ? (JSON.parse(text) as unknown) : null;

  if (!response.ok) {
    const error = (payload as { error?: { code?: string; message?: string } } | null)?.error;
    throw new ApiError(
      response.status,
      error?.code ?? 'REQUEST_FAILED',
      error?.message ?? `The server returned ${response.status}.`,
    );
  }

  return payload as T;
}

export const api = {
  health: () => request<Health>('/health'),

  detectObjects: (file: Blob, headingOffsetDeg = 0) => {
    const body = new FormData();
    body.append('image', file, 'scene.jpg');
    body.append('headingOffsetDeg', String(headingOffsetDeg));
    return request<{
      model: string;
      headingOffsetDeg: number;
      detections: LocalDetection[];
    }>('/vision/detect', { method: 'POST', body });
  },

  /** One picture for object directions and, when asked, the scene summary. */
  analyzeFrame: (
    file: Blob,
    headingOffsetDeg = 0,
    options: { describe?: boolean; search?: boolean; detect?: boolean; prompt?: string } = {},
  ) => {
    const body = new FormData();
    body.append('image', file, 'scene.jpg');
    body.append('headingOffsetDeg', String(headingOffsetDeg));
    body.append('describe', options.describe ? 'true' : 'false');
    body.append('search', options.search ? 'true' : 'false');
    // The phone can detect objects itself, so a summary needs no server detection.
    body.append('detect', options.detect === false ? 'false' : 'true');
    if (options.prompt) body.append('prompt', options.prompt);
    return request<FrameResult>('/vision/frame', { method: 'POST', body });
  },

  describeScene: (file: Blob, prompt = '') => {
    const body = new FormData();
    body.append('image', file, 'scene.jpg');
    if (prompt) body.append('prompt', prompt);
    return request<SceneResult>('/vision/describe', { method: 'POST', body });
  },

  listImages: () => request<{ images: ImageRecord[] }>('/images'),

  getImage: (id: string) => request<ImageDetail>(`/images/${id}`),

  listRoutes: () => request<{ routes: RouteSummary[] }>('/routes'),

  getRoute: (id: string) => request<RouteDetail>(`/routes/${id}`),

  createRoute: (name: string, notes: string, environmentId?: string | null) =>
    request<RouteSummary>('/routes', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ name, notes, environmentId: environmentId ?? null }),
    }),

  listEnvironments: () => request<{ environments: Environment[] }>('/environments'),

  createEnvironment: (name: string) =>
    request<Environment>('/environments', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ name }),
    }),

  addLandmark: (
    routeId: string,
    landmark: { name: string; note: string; latitude?: number; longitude?: number },
  ) =>
    request<Landmark>(`/routes/${routeId}/landmarks`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify(landmark),
    }),

  guidance: (routeId: string, latitude: number, longitude: number, heading: number | null) => {
    const params = new URLSearchParams({ lat: String(latitude), lng: String(longitude) });
    if (heading !== null) params.set('heading', String(heading));
    return request<Guidance>(`/routes/${routeId}/guidance?${params.toString()}`);
  },

  addPoints: (
    id: string,
    points: Array<{ latitude: number; longitude: number; heading: number | null }>,
  ) =>
    request<{ inserted: number }>(`/routes/${id}/points`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ points }),
    }),

  deleteRoute: (id: string) => request<void>(`/routes/${id}`, { method: 'DELETE' }),
};
