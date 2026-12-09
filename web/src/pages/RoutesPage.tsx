import { useCallback, useEffect, useRef, useState } from 'react';
import { api, ApiError } from '../api';
import type { Environment, Guidance, RouteDetail, RouteSummary } from '../types';

type DraftPoint = { latitude: number; longitude: number; heading: number | null };

export function RoutesPage() {
  const [routes, setRoutes] = useState<RouteSummary[]>([]);
  const [environments, setEnvironments] = useState<Environment[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const [name, setName] = useState('');
  const [environmentId, setEnvironmentId] = useState('');
  const [newEnvironment, setNewEnvironment] = useState('');

  const [recording, setRecording] = useState(false);
  const [pointCount, setPointCount] = useState(0);
  const [saving, setSaving] = useState(false);

  const [detail, setDetail] = useState<RouteDetail | null>(null);
  const [confirmId, setConfirmId] = useState<string | null>(null);

  const [landmarkName, setLandmarkName] = useState('');
  const [landmarkNote, setLandmarkNote] = useState('');

  const [guidance, setGuidance] = useState<Guidance | null>(null);
  const [guidingId, setGuidingId] = useState<string | null>(null);

  const watchIdRef = useRef<number | null>(null);
  const guideWatchRef = useRef<number | null>(null);
  const pointsRef = useRef<DraftPoint[]>([]);
  const headingRef = useRef<number | null>(null);
  const lastInstructionRef = useRef('');

  const speak = useCallback((text: string) => {
    if (!('speechSynthesis' in window)) return;
    window.speechSynthesis.cancel();
    window.speechSynthesis.speak(new SpeechSynthesisUtterance(text));
  }, []);

  const refresh = useCallback(async () => {
    setLoading(true);
    try {
      const [routeList, placeList] = await Promise.all([
        api.listRoutes(),
        api.listEnvironments(),
      ]);
      setRoutes(routeList.routes);
      setEnvironments(placeList.environments);
      setError(null);
    } catch (caught) {
      setError(caught instanceof ApiError ? caught.message : 'The routes did not load.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void refresh();
    return () => {
      if (watchIdRef.current !== null) navigator.geolocation.clearWatch(watchIdRef.current);
      if (guideWatchRef.current !== null) {
        navigator.geolocation.clearWatch(guideWatchRef.current);
      }
      window.speechSynthesis?.cancel();
    };
  }, [refresh]);

  // Compass heading for the guidance calls. Not every browser gives it.
  useEffect(() => {
    const onOrientation = (event: Event) => {
      const orientation = event as DeviceOrientationEvent & {
        webkitCompassHeading?: number;
      };
      if (typeof orientation.webkitCompassHeading === 'number') {
        headingRef.current = orientation.webkitCompassHeading;
        return;
      }
      if (orientation.absolute && orientation.alpha !== null) {
        headingRef.current = (360 - orientation.alpha) % 360;
      }
    };

    window.addEventListener('deviceorientationabsolute', onOrientation);
    window.addEventListener('deviceorientation', onOrientation);
    return () => {
      window.removeEventListener('deviceorientationabsolute', onOrientation);
      window.removeEventListener('deviceorientation', onOrientation);
    };
  }, []);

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
      const created = await api.createRoute(
        routeName,
        '',
        environmentId || null,
      );
      for (let start = 0; start < points.length; start += 100) {
        await api.addPoints(created.id, points.slice(start, start + 100));
      }
      setName('');
      pointsRef.current = [];
      setPointCount(0);
      await refresh();
    } catch (caught) {
      setError(caught instanceof ApiError ? caught.message : 'The route was not saved.');
    } finally {
      setSaving(false);
    }
  }

  async function addPlace() {
    const placeName = newEnvironment.trim();
    if (!placeName) {
      setError('Give the place a name first.');
      return;
    }
    try {
      const place = await api.createEnvironment(placeName);
      setNewEnvironment('');
      setEnvironmentId(place.id);
      await refresh();
    } catch (caught) {
      setError(caught instanceof ApiError ? caught.message : 'The place was not saved.');
    }
  }

  async function openRoute(id: string) {
    try {
      setDetail(await api.getRoute(id));
    } catch (caught) {
      setError(caught instanceof ApiError ? caught.message : 'The route did not load.');
    }
  }

  async function removeRoute(id: string) {
    setError(null);
    try {
      if (guidingId === id) stopGuidance();
      await api.deleteRoute(id);
      if (detail?.id === id) setDetail(null);
      setConfirmId(null);
      await refresh();
    } catch (caught) {
      setError(caught instanceof ApiError ? caught.message : 'The route was not deleted.');
    }
  }

  async function addLandmark() {
    if (!detail) return;
    const landmark = landmarkName.trim();
    if (!landmark) {
      setError('Give the landmark a name.');
      return;
    }
    if (landmark.length > 120) {
      setError('Keep the landmark name to 120 characters or fewer.');
      return;
    }

    let position: { latitude: number; longitude: number } | undefined;
    try {
      const current = await new Promise<GeolocationPosition>((resolve, reject) =>
        navigator.geolocation.getCurrentPosition(resolve, reject, { timeout: 8000 }),
      );
      position = {
        latitude: current.coords.latitude,
        longitude: current.coords.longitude,
      };
    } catch {
      position = undefined;
    }

    try {
      await api.addLandmark(detail.id, {
        name: landmark,
        note: landmarkNote.trim(),
        ...position,
      });
      setLandmarkName('');
      setLandmarkNote('');
      await openRoute(detail.id);
    } catch (caught) {
      setError(caught instanceof ApiError ? caught.message : 'The landmark was not saved.');
    }
  }

  function stopGuidance() {
    if (guideWatchRef.current !== null) {
      navigator.geolocation.clearWatch(guideWatchRef.current);
      guideWatchRef.current = null;
    }
    setGuidingId(null);
    setGuidance(null);
    lastInstructionRef.current = '';
    window.speechSynthesis?.cancel();
  }

  function startGuidance(routeId: string) {
    setError(null);
    if (!navigator.geolocation) {
      setError('This browser has no location support, so guidance cannot start.');
      return;
    }

    stopGuidance();
    setGuidingId(routeId);

    guideWatchRef.current = navigator.geolocation.watchPosition(
      (position) => {
        void (async () => {
          try {
            const result = await api.guidance(
              routeId,
              position.coords.latitude,
              position.coords.longitude,
              headingRef.current,
            );
            setGuidance(result);
            if (result.instruction !== lastInstructionRef.current) {
              lastInstructionRef.current = result.instruction;
              speak(result.instruction);
            }
            if (result.status === 'arrived') {
              if (guideWatchRef.current !== null) {
                navigator.geolocation.clearWatch(guideWatchRef.current);
                guideWatchRef.current = null;
              }
              setGuidingId(null);
            }
          } catch (caught) {
            setError(caught instanceof ApiError ? caught.message : 'Guidance stopped.');
            stopGuidance();
          }
        })();
      },
      () => {
        setError('Location is not available, so guidance stopped.');
        stopGuidance();
      },
      { enableHighAccuracy: true, maximumAge: 2000, timeout: 15000 },
    );
  }

  const placeName = (id: string | null) =>
    environments.find((place) => place.id === id)?.name ?? null;

  return (
    <div>
      <h1 className="h3">Route memory</h1>
      <p className="text-secondary">
        Save a walk as a place with a path and landmarks, then ask for return
        guidance. Guidance uses saved points and the browser position. Indoor
        position can drift, so stop and check when unsure.
      </p>

      <div className="vg-card p-3 mb-4">
        <div className="row g-3">
          <div className="col-md-4">
            <label className="form-label" htmlFor="place-select">
              Place
            </label>
            <select
              id="place-select"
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
          </div>
          <div className="col-md-4">
            <label className="form-label" htmlFor="new-place">
              New place name
            </label>
            <div className="d-flex gap-2">
              <input
                id="new-place"
                className="form-control"
                value={newEnvironment}
                maxLength={120}
                onChange={(event) => setNewEnvironment(event.target.value)}
                placeholder="For example: My home"
              />
              <button className="btn btn-outline-secondary" type="button" onClick={() => void addPlace()}>
                Add
              </button>
            </div>
          </div>
          <div className="col-md-4">
            <label className="form-label" htmlFor="route-name">
              Route name
            </label>
            <input
              id="route-name"
              className="form-control"
              value={name}
              maxLength={120}
              onChange={(event) => setName(event.target.value)}
              placeholder="For example: Entrance to kitchen"
            />
          </div>
        </div>

        <div className="d-flex flex-wrap gap-2 mt-3">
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
          <button className="btn btn-outline-secondary" type="button" onClick={() => void refresh()}>
            Refresh
          </button>
          {pointCount > 0 && !saving && (
            <span className="align-self-center small text-secondary">
              {pointCount} point(s) recorded
            </span>
          )}
        </div>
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
                <th scope="col">Place</th>
                <th scope="col">Points</th>
                <th scope="col">Actions</th>
              </tr>
            </thead>
            <tbody>
              {routes.map((route) => (
                <tr key={route.id}>
                  <td>{route.name}</td>
                  <td className="small text-secondary">{placeName(route.environmentId) ?? '-'}</td>
                  <td>{route.pointCount}</td>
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
          <div className="d-flex justify-content-between align-items-start gap-2">
            <h2 className="h5 mb-1">{detail.name}</h2>
            <button
              className="btn btn-sm btn-outline-secondary"
              type="button"
              onClick={() => {
                if (guidingId === detail.id) stopGuidance();
                setDetail(null);
              }}
            >
              Close
            </button>
          </div>

          <p className="text-secondary mb-2">
            {detail.pointCount} points, about {detail.distanceMeters} metres.
            {detail.environmentId && placeName(detail.environmentId)
              ? ` Place: ${placeName(detail.environmentId)}.`
              : ''}
          </p>

          <div className="d-flex flex-wrap gap-2 mb-3">
            {guidingId === detail.id ? (
              <button className="btn btn-danger" type="button" onClick={stopGuidance}>
                Stop guidance
              </button>
            ) : (
              <button
                className="btn btn-primary"
                type="button"
                onClick={() => startGuidance(detail.id)}
                disabled={detail.points.length < 2}
              >
                <i className="bi bi-compass me-1" aria-hidden="true" />
                Guide me back
              </button>
            )}
            <span className="align-self-center small text-secondary">
              Needs location access. Compass heading is used when the browser gives it.
            </span>
          </div>

          {guidance && (
            <div className={`alert ${guidance.status === 'off_route' ? 'alert-warning' : 'alert-info'}`}>
              <p className="fw-semibold mb-1">{guidance.instruction}</p>
              <p className="small mb-1">
                {guidance.status === 'go' && guidance.distanceToNextMeters !== null
                  ? `Next point: ${guidance.distanceToNextMeters} m. `
                  : ''}
                {guidance.remainingMeters !== null
                  ? `About ${guidance.remainingMeters} m left. `
                  : ''}
                {guidance.turn ? `Turn: ${guidance.turn}.` : ''}
              </p>
              <p className="small mb-0">{guidance.note}</p>
            </div>
          )}

          <h3 className="h6 text-uppercase text-secondary mt-3">Landmarks</h3>
          {detail.landmarks.length === 0 ? (
            <p className="small text-secondary">No landmarks yet.</p>
          ) : (
            <ul className="small ps-3">
              {detail.landmarks.map((landmark) => (
                <li key={landmark.id}>
                  {landmark.name}
                  {landmark.note ? `: ${landmark.note}` : ''}
                </li>
              ))}
            </ul>
          )}

          <div className="row g-2 mt-2">
            <div className="col-md-5">
              <label className="form-label" htmlFor="landmark-name">
                Landmark name
              </label>
              <input
                id="landmark-name"
                className="form-control"
                value={landmarkName}
                maxLength={120}
                onChange={(event) => setLandmarkName(event.target.value)}
                placeholder="For example: blue door"
              />
            </div>
            <div className="col-md-5">
              <label className="form-label" htmlFor="landmark-note">
                Note (optional)
              </label>
              <input
                id="landmark-note"
                className="form-control"
                value={landmarkNote}
                maxLength={300}
                onChange={(event) => setLandmarkNote(event.target.value)}
                placeholder="For example: turn right here"
              />
            </div>
            <div className="col-md-2 d-flex align-items-end">
              <button className="btn btn-outline-primary w-100" type="button" onClick={() => void addLandmark()}>
                Add
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
