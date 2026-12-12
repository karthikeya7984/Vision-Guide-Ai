import { BrowserRouter, Route, Routes } from 'react-router-dom';
import { Layout } from './components/Layout';
import { HomePage } from './pages/HomePage';
import { AssistPage } from './pages/AssistPage';
import { GuidePage } from './pages/GuidePage';
import { RoutesPage } from './pages/RoutesPage';
import { GalleryPage } from './pages/GalleryPage';
import { AboutPage } from './pages/AboutPage';

export function App() {
  return (
    <BrowserRouter>
      <Layout>
        <Routes>
          <Route path="/" element={<HomePage />} />
          <Route path="/guide" element={<GuidePage />} />
          <Route path="/assist" element={<AssistPage />} />
          <Route path="/routes" element={<RoutesPage />} />
          <Route path="/images" element={<GalleryPage />} />
          <Route path="/about" element={<AboutPage />} />
          <Route
            path="*"
            element={
              <div className="alert alert-warning">This page does not exist.</div>
            }
          />
        </Routes>
      </Layout>
    </BrowserRouter>
  );
}
