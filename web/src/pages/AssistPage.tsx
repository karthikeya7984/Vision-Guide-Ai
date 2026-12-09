import { useEffect, useRef, useState } from 'react';
import { api, ApiError } from '../api';
import type { LocalDetection, SearchResult } from '../types';

export function AssistPage() {
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const streamRef = useRef<MediaStream | null>(null);
  const previewUrlRef = useRef<string | null>(null);

  const [cameraOn, setCameraOn] = useState(false);
  const [cameraError, setCameraError] = useState<string | null>(null);
  const [preview, setPreview] = useState<string | null>(null);
  const [description, setDescription] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [prompt, setPrompt] = useState('');
  const [speechOff, setSpeechOff] = useState(false);
  const [detecting, setDetecting] = useState(false);
  const [detections, setDetections] = useState<LocalDetection[] | null>(null);
  const [context, setContext] = useState<string | null>(null);
  const [sources, setSources] = useState<SearchResult[] | null>(null);
  const [searchNote, setSearchNote] = useState<string | null>(null);
  const [headingOffset, setHeadingOffset] = useState(() => {
    const saved = Number(window.localStorage.getItem('vg.headingOffset'));
    return Number.isFinite(saved) ? saved : 0;
  });

  function stopCamera() {
    streamRef.current?.getTracks().forEach((track) => track.stop());
    streamRef.current = null;
    setCameraOn(false);
  }

  useEffect(() => {
    return () => {
      streamRef.current?.getTracks().forEach((track) => track.stop());
      if (previewUrlRef.current) URL.revokeObjectURL(previewUrlRef.current);
      window.speechSynthesis?.cancel();
    };
  }, []);

  async function startCamera() {
    setCameraError(null);
    if (!navigator.mediaDevices?.getUserMedia) {
      setCameraError('This browser has no camera access. Open the site on localhost or https.');
      return;
    }

    try {
      const stream = await navigator.mediaDevices.getUserMedia({
        video: { facingMode: 'environment' },
        audio: false,
      });
      streamRef.current = stream;
      if (videoRef.current) {
        videoRef.current.srcObject = stream;
        await videoRef.current.play();
      }
      setCameraOn(true);
    } catch {
      setCameraError(
        'The browser did not allow the camera. Allow camera access, or choose a photo file below.',
      );
    }
  }

  function speak(text: string) {
    if (!('speechSynthesis' in window)) {
      setSpeechOff(true);
      return;
    }
    window.speechSynthesis.cancel();
    window.speechSynthesis.speak(new SpeechSynthesisUtterance(text));
    setSpeechOff(false);
  }

  function showPreview(image: Blob) {
    if (previewUrlRef.current) URL.revokeObjectURL(previewUrlRef.current);
    const url = URL.createObjectURL(image);
    previewUrlRef.current = url;
    setPreview(url);
  }

  async function describe(image: Blob) {
    setBusy(true);
    setError(null);
    setDescription(null);
    setDetections(null);
    showPreview(image);

    try {
      const result = await api.describeScene(image, prompt.trim());
      setDescription(result.description);
      setContext(result.context);
      setSources(result.search?.results ?? null);
      setSearchNote(
        result.searchError ??
          (result.search === null ? 'Web information is off on the server.' : null),
      );
      speak(result.context ?? result.description);
    } catch (caught) {
      setError(
        caught instanceof ApiError
          ? caught.message
          : 'The picture could not be analysed. Try again.',
      );
    } finally {
      setBusy(false);
    }
  }

  async function makePicture(): Promise<Blob | null> {
    const video = videoRef.current;
    if (!video || video.videoWidth === 0) {
      setError('The camera is not ready yet. Wait a second and try again.');
      return null;
    }

    const canvas = document.createElement('canvas');
    canvas.width = video.videoWidth;
    canvas.height = video.videoHeight;
    const context = canvas.getContext('2d');
    if (!context) {
      setError('The browser could not make a picture.');
      return null;
    }
    context.drawImage(video, 0, 0);

    const blob = await new Promise<Blob | null>((resolve) =>
      canvas.toBlob(resolve, 'image/jpeg', 0.9),
    );
    if (!blob) {
      setError('The browser could not make a picture.');
      return null;
    }
    return blob;
  }

  async function capture() {
    const blob = await makePicture();
    if (blob) await describe(blob);
  }

  async function detectObjects() {
    const blob = await makePicture();
    if (!blob) return;

    setDetecting(true);
    setError(null);
    setDescription(null);
    setContext(null);
    setSources(null);
    setSearchNote(null);
    setDetections(null);
    showPreview(blob);

    try {
      const result = await api.detectObjects(blob, headingOffset);
      setDetections(result.detections);
      speak(
        result.detections.length === 0
          ? 'No objects found.'
          : result.detections
              .slice(0, 4)
              .map((item) => item.phrase)
              .join(' '),
      );
    } catch (caught) {
      setError(
        caught instanceof ApiError
          ? caught.message
          : 'The objects could not be found. Try again.',
      );
    } finally {
      setDetecting(false);
    }
  }

  function onFileChosen(event: React.ChangeEvent<HTMLInputElement>) {
    const file = event.target.files?.[0];
    if (file) void describe(file);
    event.target.value = '';
  }

  return (
    <div>
      <h1 className="h3">Live assist</h1>
      <p className="text-secondary">
        Take a picture and send it to the server. The server returns a short
        spoken description. Scene description needs a provider key on the server.
      </p>

      <div className="row g-4">
        <div className="col-lg-7">
          <div className="vg-card p-3">
            <div className="ratio ratio-4x3 bg-dark rounded overflow-hidden">
              <video
                ref={videoRef}
                muted
                playsInline
                aria-label="Camera preview"
                className="object-cover"
              />
            </div>

            <div className="d-flex flex-wrap gap-2 mt-3">
              {!cameraOn ? (
                <button className="btn btn-primary" type="button" onClick={() => void startCamera()}>
                  <i className="bi bi-camera-video me-1" aria-hidden="true" />
                  Start camera
                </button>
              ) : (
                <>
                  <button
                    className="btn btn-primary"
                    type="button"
                    onClick={() => void capture()}
                    disabled={busy || detecting}
                  >
                    Take picture
                  </button>
                  <button
                    className="btn btn-outline-primary"
                    type="button"
                    onClick={() => void detectObjects()}
                    disabled={busy || detecting}
                  >
                    {detecting ? 'Finding objects...' : 'Detect objects'}
                  </button>
                  <button className="btn btn-outline-secondary" type="button" onClick={stopCamera}>
                    Stop camera
                  </button>
                </>
              )}

              <label className="btn btn-outline-primary mb-0">
                Choose a photo
                <input
                  className="visually-hidden"
                  type="file"
                  accept="image/*"
                  onChange={onFileChosen}
                  disabled={busy}
                />
              </label>
            </div>

            {cameraError && <p className="text-danger small mt-3 mb-0">{cameraError}</p>}

            {preview && (
              <img
                src={preview}
                alt="Last picture sent to the server"
                className="img-fluid rounded mt-3"
              />
            )}
          </div>
        </div>

        <div className="col-lg-5">
          <div className="vg-card p-3">
            <label className="form-label" htmlFor="heading-offset">
              Phone to body direction (degrees)
            </label>
            <input
              id="heading-offset"
              className="form-control mb-1"
              type="number"
              min={-180}
              max={180}
              step={5}
              value={headingOffset}
              onChange={(event) => {
                const value = Number(event.target.value);
                if (!Number.isFinite(value)) return;
                setHeadingOffset(value);
                window.localStorage.setItem('vg.headingOffset', String(value));
              }}
            />
            <p className="small text-secondary">
              0 means the camera faces the same way as your body. If the phone is
              turned to one side, set the angle. Clock directions use this value.
            </p>

            <label className="form-label" htmlFor="prompt">
              Ask about the scene (optional)
            </label>
            <input
              id="prompt"
              className="form-control"
              value={prompt}
              onChange={(event) => setPrompt(event.target.value)}
              placeholder="For example: what blocks the path?"
              maxLength={300}
            />

            <div className="d-flex gap-2 mt-3">
              <button
                className="btn btn-outline-secondary"
                type="button"
                onClick={() => description && speak(description)}
                disabled={!description}
              >
                <i className="bi bi-volume-up me-1" aria-hidden="true" />
                Read again
              </button>
              <button
                className="btn btn-outline-secondary"
                type="button"
                onClick={() => window.speechSynthesis?.cancel()}
              >
                Stop voice
              </button>
            </div>

            {busy && (
              <p className="text-secondary mt-3 mb-0" role="status">
                Sending the picture...
              </p>
            )}

            {error && (
              <div className="alert alert-warning mt-3 mb-0" role="alert">
                {error}
              </div>
            )}

            {detections && !detecting && (
              <div className="mt-3" aria-live="polite">
                <h2 className="h6 text-uppercase text-secondary">Objects found</h2>
                {detections.length === 0 ? (
                  <p className="mb-0">No objects were found in this picture.</p>
                ) : (
                  <ul className="mb-0 ps-3">
                    {detections.map((item, index) => (
                      <li key={`${item.label}-${index}`}>
                        {item.phrase} ({Math.round(item.score * 100)} percent,{' '}
                        {item.direction})
                      </li>
                    ))}
                  </ul>
                )}
                <p className="small text-secondary mt-1 mb-0">
                  Detection runs on the server with the local model. It works without
                  a cloud provider.
                </p>
              </div>
            )}

            {description && !busy && (
              <div className="mt-3" aria-live="polite">
                <h2 className="h6 text-uppercase text-secondary">Description</h2>
                <p className="mb-2">{description}</p>

                {context && (
                  <>
                    <h3 className="h6 text-uppercase text-secondary">Web information</h3>
                    <p className="mb-2">{context}</p>
                  </>
                )}

                {searchNote && (
                  <p className="small text-secondary mb-2">{searchNote}</p>
                )}

                {sources && sources.length > 0 && (
                  <>
                    <h3 className="h6 text-uppercase text-secondary">Sources</h3>
                    <ul className="small mb-0 ps-3">
                      {sources.map((source) => (
                        <li key={source.link} className="mb-1">
                          <a href={source.link} target="_blank" rel="noreferrer">
                            {source.title}
                          </a>
                          {source.source && (
                            <span className="text-secondary"> ({source.source})</span>
                          )}
                        </li>
                      ))}
                    </ul>
                  </>
                )}
              </div>
            )}

            {speechOff && (
              <p className="small text-secondary mt-3 mb-0">
                This browser cannot speak. Read the text on the screen.
              </p>
            )}
          </div>
        </div>
      </div>
    </div>
  );
}
