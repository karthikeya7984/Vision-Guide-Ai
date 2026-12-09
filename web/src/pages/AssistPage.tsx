import { useEffect, useRef, useState } from 'react';
import { api, ApiError } from '../api';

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

  async function describe(image: Blob) {
    setBusy(true);
    setError(null);
    setDescription(null);

    if (previewUrlRef.current) URL.revokeObjectURL(previewUrlRef.current);
    const url = URL.createObjectURL(image);
    previewUrlRef.current = url;
    setPreview(url);

    try {
      const result = await api.describeScene(image, prompt.trim());
      setDescription(result.description);
      speak(result.description);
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

  async function capture() {
    const video = videoRef.current;
    if (!video || video.videoWidth === 0) {
      setError('The camera is not ready yet. Wait a second and try again.');
      return;
    }

    const canvas = document.createElement('canvas');
    canvas.width = video.videoWidth;
    canvas.height = video.videoHeight;
    const context = canvas.getContext('2d');
    if (!context) {
      setError('The browser could not make a picture.');
      return;
    }
    context.drawImage(video, 0, 0);

    const blob = await new Promise<Blob | null>((resolve) =>
      canvas.toBlob(resolve, 'image/jpeg', 0.9),
    );
    if (!blob) {
      setError('The browser could not make a picture.');
      return;
    }
    await describe(blob);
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
                    disabled={busy}
                  >
                    Take picture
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

            {description && !busy && (
              <div className="mt-3" aria-live="polite">
                <h2 className="h6 text-uppercase text-secondary">Description</h2>
                <p className="mb-0">{description}</p>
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
