import { useEffect, useState } from 'react';
import { api, ApiError } from '../api';
import type { ImageDetail, ImageRecord } from '../types';

function sizeLabel(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${Math.round(bytes / 1024)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
}

export function GalleryPage() {
  const [images, setImages] = useState<ImageRecord[]>([]);
  const [selected, setSelected] = useState<ImageDetail | null>(null);
  const [loading, setLoading] = useState(true);
  const [openingId, setOpeningId] = useState<string | null>(null);
  const [storageOff, setStorageOff] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    let active = true;

    async function load() {
      try {
        const health = await api.health();
        if (!active) return;
        if (health.imageStorage === 'off') {
          setStorageOff(true);
          setLoading(false);
          return;
        }

        const result = await api.listImages();
        if (!active) return;
        setImages(result.images);
      } catch (caught) {
        if (!active) return;
        setError(caught instanceof ApiError ? caught.message : 'The images did not load.');
      } finally {
        if (active) setLoading(false);
      }
    }

    void load();
    return () => {
      active = false;
    };
  }, []);

  async function openImage(id: string) {
    setOpeningId(id);
    setError(null);
    try {
      setSelected(await api.getImage(id));
    } catch (caught) {
      if (caught instanceof ApiError && caught.code === 'STORAGE_NOT_CONFIGURED') {
        setStorageOff(true);
      } else {
        setError(caught instanceof ApiError ? caught.message : 'The image did not open.');
      }
    } finally {
      setOpeningId(null);
    }
  }

  return (
    <div>
      <h1 className="h3">Images</h1>
      <p className="text-secondary">
        Pictures that Live assist sent to the server. The server keeps the record;
        the bytes stay in the image store.
      </p>

      {storageOff && (
        <div className="alert alert-warning" role="alert">
          <strong>Image storage is off.</strong> The server has no image store
          configured. Set <code>S3_BUCKET</code> and the S3 credentials in
          <code> server/.env</code>, then restart the server.
        </div>
      )}

      {error && (
        <div className="alert alert-warning" role="alert">
          {error}
        </div>
      )}

      {!storageOff && loading && <p className="text-secondary">Loading images...</p>}

      {!storageOff && !loading && images.length === 0 && !error && (
        <p className="text-secondary">
          No images yet. Turn on Live assist, take a picture and the server keeps it
          here when storage is on.
        </p>
      )}

      {selected && (
        <div className="vg-card p-3 mb-4">
          <div className="d-flex justify-content-between align-items-start gap-2">
            <h2 className="h5 mb-1">Stored image</h2>
            <button
              className="btn btn-sm btn-outline-secondary"
              type="button"
              onClick={() => setSelected(null)}
            >
              Close
            </button>
          </div>

          <img
            src={selected.url}
            alt={selected.description ?? 'Stored image'}
            className="img-fluid rounded my-3"
          />

          {selected.description && <p className="mb-2">{selected.description}</p>}
          <p className="small text-secondary mb-0">
            {selected.contentType}, {sizeLabel(selected.byteSize)}, saved{' '}
            {new Date(selected.createdAt).toLocaleString()}
          </p>
        </div>
      )}

      {images.length > 0 && (
        <div className="row g-3">
          {images.map((image) => (
            <div className="col-12 col-sm-6 col-lg-4" key={image.id}>
              <button
                type="button"
                className="vg-card p-3 w-100 text-start h-100"
                onClick={() => void openImage(image.id)}
                disabled={openingId !== null}
              >
                <i className="bi bi-image fs-4 text-primary" aria-hidden="true" />
                <span className="d-block fw-semibold mt-2">
                  {image.description ? image.description.slice(0, 60) : 'Untitled image'}
                </span>
                <span className="d-block small text-secondary mt-1">
                  {sizeLabel(image.byteSize)} · {new Date(image.createdAt).toLocaleString()}
                </span>
                <span className="d-block small text-primary mt-2">
                  {openingId === image.id ? 'Opening...' : 'Open image'}
                </span>
              </button>
            </div>
          ))}
        </div>
      )}
    </div>
  );
}
