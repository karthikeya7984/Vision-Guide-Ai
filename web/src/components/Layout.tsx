import { Link, NavLink } from 'react-router-dom';
import type { ReactNode } from 'react';

const links = [
  { to: '/', label: 'Home' },
  { to: '/guide', label: 'Guide mode' },
  { to: '/assist', label: 'Live assist' },
  { to: '/routes', label: 'Saved routes' },
  { to: '/images', label: 'Images' },
  { to: '/about', label: 'About' },
];

export function Layout({ children }: { children: ReactNode }) {
  return (
    <>
      <a className="skip-link" href="#main">
        Skip to main content
      </a>

      <header className="border-bottom bg-white">
        <nav className="navbar navbar-expand-md container py-3" aria-label="Main">
          <Link className="navbar-brand d-flex items-center gap-2 fw-bold" to="/">
            <i className="bi bi-eye-fill text-primary" aria-hidden="true" />
            VisionGuide AI
          </Link>

          <button
            className="navbar-toggler"
            type="button"
            data-bs-toggle="collapse"
            data-bs-target="#mainNav"
            aria-controls="mainNav"
            aria-expanded="false"
            aria-label="Open menu"
          >
            <span className="navbar-toggler-icon" />
          </button>

          <div className="collapse navbar-collapse" id="mainNav">
            <ul className="navbar-nav ms-auto gap-1">
              {links.map((link) => (
                <li className="nav-item" key={link.to}>
                  <NavLink
                    className={({ isActive }) =>
                      `nav-link px-3 rounded ${isActive ? 'bg-primary text-white' : ''}`
                    }
                    to={link.to}
                    end={link.to === '/'}
                  >
                    {link.label}
                  </NavLink>
                </li>
              ))}
            </ul>
          </div>
        </nav>
      </header>

      <main id="main" className="container py-4">
        {children}
      </main>

      <footer className="border-top bg-white mt-5">
        <div className="container py-4 small text-secondary">
          VisionGuide AI is a helper, not a replacement for a cane, a guide dog or
          your own attention. Detection can miss obstacles.
        </div>
      </footer>
    </>
  );
}
