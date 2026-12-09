import { useCallback, useEffect, useRef, useState } from 'react';
import { api, ApiError } from '../api';
import type { RouteDetail, RouteSummary } from '../types';

type DraftPoint = { latitude: number; longitude: number; heading: number | null };

export function RoutesPage() {
  const [routes, setRoutes] = useState<RouteSummary[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [name, setName] = useState('');
  const [recording, setRecording] = useState(false);
  const [pointCount, setPointCount] = useState(0);
  const [saving, setSaving] = useState(false);
  const [detail, setDetail] = useState<RouteDetail | null>(null);
  const [confirmId, setConfirmId] = useState<string | null>(null);

  const watchIdRef = useRef<number | null>(null);
  const pointsRef = useRef<DraftPoint[]>([]);

  const loadRoutes = useCallback(async () => {
    setLoading(true);
    try {
      const result = await api.listRoutes();
      setRoutes(result.routes);
      setError(null);
    } catch (caught) {
      setError(caught instanceof ApiError ? caught.message : 'The routes did not load.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void loadRoutes();
    return () => {
      if (watchIdRef.current !== null) navigator.geolocation.clearWatch(watchIdRef.current);
    };
  }, [loadRoutes]);

  function startRecording() {
    setError(null);
    if (!navigator.geolocation) {
      setError('This browser has no location support.');
      return;
    }

    pointsRef.current = [];
    setPointCount(0);
    setRecording(true);

    watchIdRef.current = navigator.geolocation.watchPosition(
      (position) => {
        const heading = position.coords.heading;
        pointsRef.current.push({
          latitude: position.coords.latitude,
          longitude: position.coords.longitude,
          heading: heading !== null && Number.isFinite(heading) ? heading : null,
        });
        setPointCount(pointsRef.current.length);
      },
      () => {
        setError('Location is not available. Allow location access, then try again.');
        setRecording(false);
        if (watchIdRef.current !== null) {
          navigator.geolocation.clearWatch(watchIdRef.current);
          watchIdRef.current = null;
        }
      },
      { enableHighAccuracy: true, maximumAge: 2000, timeout: 15000 },
    );
  }

  async function stopAndSave() {
    if (watchIdRef.current !== null) {
      navigator.geolocation.clearWatch(watchIdRef.current);
      watchIdRef.current = null;
    }
    setRecording(false);

    const points = pointsRef.current;
    if (points.length === 0) {
      setError('No location points were recorded. Check location access and try again.');
      return;
    }

    const routeName = name.trim() || `Route ${new Date().toLocaleString()}`;
    setSaving(true);

    try {
      const created = await api.createRoute(routeName, '');
      for (let start = 0; start < points.length; start += 100) {
        await api.addPoints(created.id, points.slice(start, start + 100));
      }
      setName('');
      pointsRef.current = [];
      setPointCount(0);
      await loadRoutes();
    } catch (caught) {
      setError(caught instanceof ApiError ? caught.message : 'The route was not saved.');
    } finally {
      setSaving(false);
    }
  }

  async function removeRoute(id: string) {
    setError(null);
    try {
      await api.deleteRoute(id);
      if (detail?.id === id) setDetail(null);
      setConfirmId(null);
      await loadRoutes();
    } catch (caught) {
      setError(caught instanceof ApiError ? caught.message : 'The route was not deleted.');
    }
  }

  async function openRoute(id: string) {
    try {
      setDetail(await api.getRoute(id));
    } catch (caught) {
      setError(caught instanceof ApiError ? caught.message : 'The route did not load.');
    }
  }

  return (
    <div>
      <h1 className="h3">Saved routes</h1>
      <p className="text-secondary">
        Record a path with your phone location, then keep it on the server. A
        route stores latitude, longitude and heading points. Position from a
        browser is approximate.
      </p>

      <div className="vg-card p-3 mb-4">
        <label className="form-label" htmlFor="route-name">
          Route name
        </label>
        <div className="row g-2">
          <div className="col-md-6">
            <input
              id="route-name"
              className="form-control"
              value={name}
              maxLength={120}
              onChange={(event) => setName(event.target.value)}
              placeholder="For example: front door to kitchen"
            />
          </div>
          <div className="col-md-6 d-flex gap-2">
            {!recording ? (
              <button className="btn btn-primary" type="button" onClick={startRecording}>
                <i className="bi bi-record-circle me-1" aria-hidden="true" />
                Start recording
              </button>
            ) : (
              <button
                className="btn btn-danger"
                type="button"
                onClick={() => void stopAndSave()}
                disabled={saving}
              >
                {saving ? 'Saving...' : `Stop and save (${pointCount} points)`}
              </button>
            )}
            <button className="btn btn-outline-secondary" type="button" onClick={() => void loadRoutes()}>
              Refresh
            </button>
          </div>
        </div>
        {recording && (
          <p className="small text-secondary mt-2 mb-0" role="status">
            Recording. Points saved so far: {pointCount}.
          </p>
        )}
      </div>

      {error && (
        <div className="alert alert-warning" role="alert">
          {error}
        </div>
      )}

      {loading && <p className="text-secondary">Loading routes...</p>}

      {!loading && routes.length === 0 && !error && (
        <p className="text-secondary">No routes yet. Record one above.</p>
      )}

      {routes.length > 0 && (
        <div className="table-responsive vg-card">
          <table className="table mb-0 align-middle">
            <caption className="px-3">Saved routes on the server</caption>
            <thead>
              <tr>
                <th scope="col">Name</th>
                <th scope="col">Points</th>
                <th scope="col">Created</th>
                <th scope="col">Actions</th>
              </tr>
            </thead>
            <tbody>
              {routes.map((route) => (
                <tr key={route.id}>
                  <td>{route.name}</td>
                  <td>{route.pointCount}</td>
                  <td className="small text-secondary">
                    {new Date(route.createdAt).toLocaleString()}
                  </td>
                  <td>
                    {confirmId === route.id ? (
                      <div className="d-flex flex-wrap align-items-center gap-2">
                        <span className="small">Delete this route?</span>
                        <button
                          className="btn btn-sm btn-danger"
                          type="button"
                          onClick={() => void removeRoute(route.id)}
                        >
                          Yes, delete
                        </button>
                        <button
                          className="btn btn-sm btn-outline-secondary"
                          type="button"
                          onClick={() => setConfirmId(null)}
                        >
                          Cancel
                        </button>
                      </div>
                    ) : (
                      <div className="d-flex gap-2">
                        <button
                          className="btn btn-sm btn-outline-primary"
                          type="button"
                          onClick={() => void openRoute(route.id)}
                        >
                          View
                        </button>
                        <button
                          className="btn btn-sm btn-outline-danger"
                          type="button"
                          onClick={() => setConfirmId(route.id)}
                        >
                          Delete
                        </button>
                      </div>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}

      {detail && (
        <div className="vg-card p-3 mt-4" aria-live="polite">
          <h2 className="h5">{detail.name}</h2>
          <p className="text-secondary mb-2">
            {detail.pointCount} points, about {detail.distanceMeters} metres.
          </p>
          <p className="small text-secondary mb-0">
            Start: {detail.points[0]?.latitude.toFixed(5) ?? '-'},{' '}
            {detail.points[0]?.longitude.toFixed(5) ?? '-'}
          </p>
        </div>
      )}
    </div>
  );
}
