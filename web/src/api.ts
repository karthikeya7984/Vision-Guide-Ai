import type {
  Health,
  ImageDetail,
  ImageRecord,
  RouteDetail,
  RouteSummary,
  SceneResult,
} from './types';

const baseUrl =
  (import.meta.env.VITE_API_URL as string | undefined) ??
  'http://127.0.0.1:4000/api/v1';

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

  createRoute: (name: string, notes: string) =>
    request<RouteSummary>('/routes', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ name, notes }),
    }),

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
