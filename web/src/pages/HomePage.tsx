import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { api } from '../api';
import type { Health } from '../types';

const cards = [
  {
    to: '/guide',
    icon: 'bi-phone',
    title: 'Guide mode',
    text: 'Use the phone back camera. Hear obstacles, a scene summary and your way back.',
  },
  {
    to: '/assist',
    icon: 'bi-camera-video',
    title: 'Live assist',
    text: 'Point the camera at a scene and hear a short description.',
  },
  {
    to: '/routes',
    icon: 'bi-signpost-split',
    title: 'Saved routes',
    text: 'Record a path with your phone location and keep it for later.',
  },
  {
    to: '/images',
    icon: 'bi-images',
    title: 'Images',
    text: 'See the pictures the server stored, and open one.',
  },
  {
    to: '/about',
    icon: 'bi-info-circle',
    title: 'About',
    text: 'What this app can do, and what it cannot do.',
  },
];

export function HomePage() {
  const [health, setHealth] = useState<Health | null>(null);
  const [healthError, setHealthError] = useState<string | null>(null);

  useEffect(() => {
    let active = true;
    api
      .health()
      .then((result) => {
        if (active) setHealth(result);
      })
      .catch((error: unknown) => {
        if (!active) return;
        setHealthError(error instanceof Error ? error.message : 'The server did not answer.');
      });
    return () => {
      active = false;
    };
  }, []);

  return (
    <div>
      <section className="py-4">
        <h1 className="display-6 fw-bold">See beyond limits.</h1>
        <p className="lead text-secondary">
          A voice-first helper for blind and low-vision users. Open guide mode
          on your phone, describe a scene, save a route and listen to the result.
        </p>

        <div className="alert alert-warning" role="note">
          <strong>Safety notice.</strong> This app is a helper, not a replacement
          for a cane, a guide dog or your own attention. It can miss obstacles.
          Distances and positions are estimates.
        </div>
      </section>

      <section className="row g-3" aria-label="Main actions">
        {cards.map((card) => (
          <div className="col-md-4" key={card.to}>
            <Link to={card.to} className="vg-card d-block h-100 p-3 text-decoration-none text-dark">
              <i className={`bi ${card.icon} fs-3 text-primary`} aria-hidden="true" />
              <h2 className="h5 mt-2">{card.title}</h2>
              <p className="text-secondary mb-0">{card.text}</p>
            </Link>
          </div>
        ))}
      </section>

      <section className="vg-card p-3 mt-4" aria-label="Server status">
        <h2 className="h6 text-uppercase text-secondary">Server status</h2>

        {healthError && <p className="text-danger mb-0">{healthError}</p>}
        {!healthError && !health && <p className="text-secondary mb-0">Checking...</p>}

        {health && (
          <ul className="list-unstyled row row-cols-1 row-cols-md-2 g-2 mb-0">
            <li className="col">
              Database:{' '}
              <span className={`badge ${health.database === 'up' ? 'text-bg-success' : 'text-bg-danger'}`}>
                {health.database}
              </span>
            </li>
            <li className="col">
              Image storage: <span className="badge text-bg-secondary">{health.imageStorage}</span>
            </li>
            <li className="col">
              Scene description:{' '}
              <span className="badge text-bg-secondary">{health.sceneDescription}</span>
            </li>
            <li className="col">
              Web search:{' '}
              <span className="badge text-bg-secondary">{health.webSearch}</span>
            </li>
            <li className="col">
              Local detection:{' '}
              <span
                className={`badge ${
                  health.localDetection === 'ready'
                    ? 'text-bg-success'
                    : health.localDetection === 'failed'
                      ? 'text-bg-danger'
                      : 'text-bg-secondary'
                }`}
              >
                {health.localDetection}
              </span>
            </li>
            <li className="col small text-secondary">Checked {new Date(health.time).toLocaleString()}</li>
          </ul>
        )}
      </section>
    </div>
  );
}
