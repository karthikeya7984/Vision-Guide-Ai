# Architecture

## Layers

```
Browser (React, TypeScript)
  pages -> api client -> fetch
        |
        v
Express API (TypeScript)
  routes -> services -> PostgreSQL
                    \-> S3 image store
                    \-> cloud scene model (optional)
```

## Frontend

* `web/src/api.ts` is the only place that calls the server. It adds the API key
  header when `VITE_API_KEY` is set, and turns error bodies into `ApiError`.
* `web/src/pages/` holds six pages: Home, Guide mode, Live assist, Saved routes,
  Images, About.
* `web/src/components/Layout.tsx` holds the navigation and the safety footer.
* Styling uses Bootstrap components and Tailwind utility classes. Tailwind is
  imported without its reset, so it does not change Bootstrap styles.
* The camera uses `getUserMedia`, a canvas captures one frame, and the frame
  goes to the server as a JPEG.
* Voice output uses `speechSynthesis` in the browser. Voice commands use
  `SpeechRecognition` (Chrome on Android). Both stay on the device; the text is
  not sent to this server.
* `web/src/speech.ts` wraps both with small types, so the pages can check for
  missing support instead of failing. It also holds `SpeechQueue`, which guide
  mode uses. A danger warning speaks before answers. When a warning arrives
  during a summary, the summary stops and speaks again after the warning. The
  newest warning replaces older waiting warnings, so old news is not read late.
* The guide page sets the phone-to-body angle with the compass, not a number
  field. Two spoken steps read the heading: phone flat and ahead, then phone
  held for walking. The difference, rounded to 5 degrees, is saved as
  `vg.headingOffset`, the same key as before. Each reading averages about one
  second of heading samples with a circular mean, so hand shake does not spoil
  it. iOS motion permission is asked on the button tap. Without compass events
  the app says so and keeps the saved value.
* `web/src/beeps.ts` plays a short tone before a danger warning: one low tone
  for the left side and two high tones for the right side. 12 O'clock needs no
  tone, because the words say "straight ahead". The browser only allows sound
  after a tap, so the Start guide button unlocks the audio.
* `web/src/phone-vision.ts` and `web/src/vision-worker.ts` run COCO-SSD in a
  background worker on the phone. The page sends one small RGB picture
  (320 pixels on the long side) and the worker answers with detections and the
  time taken. `web/src/clock.ts` gives the clock hour, the proximity band and
  the phrase, with the same rules as the server. When the worker cannot load or
  fails twice, the page falls back to `POST /vision/frame` on the server.
  `detect=false` on that call makes the server skip its own detection when the
  phone only needs the scene summary.
* A worker has no WebGL, so the phone model runs on the CPU. On the development
  computer this took about 1.7 seconds per picture. The same model on the screen
  thread with WebGL took about 0.085 seconds. The worker is still faster than
  the server round trip (about 3.8 seconds) and sends no picture.
* `web/src/tracking.ts` keeps the last three pictures by label. An object is
  reported only when it appears in two of the three. The newest picture gives
  the clock hour, so the direction is current. A box that grows by 25 percent,
  or a nearer proximity band, marks the object as moving closer, and the
  warning adds "Moving closer". The first warning for a new object waits for
  the second picture.
* `web/src/pages/GuidePage.tsx` is the phone page. It chains one timer after
  another, so a slow picture never piles up. Each tick makes one small JPEG
  (longest side 640 px) and posts it to `/vision/frame`. Brain 2 runs beside it:
  `watchPosition` keeps the path points, and a 4 second timer asks for guidance
  when the user starts it.
* `web/public/manifest.webmanifest` makes the app installable on the phone
  home screen. `/guide` is the start page.
* `web/vite.config.ts` turns on a local `https` dev server with a self-signed
  certificate (`@vitejs/plugin-basic-ssl`), so a phone can use the camera and
  the microphone without a tunnel. It also sends `/api` calls to the API on
  this computer, so the `https` page never calls a plain `http` link.
* On an `https` page `web/src/api.ts` uses `/api/v1` on the same origin. A
  `VITE_API_URL` that points at `localhost` is ignored there, because a phone
  cannot reach it.
* Location uses `watchPosition`. The page collects points and sends them in
  groups of 100.

## Backend

* `server/src/app.ts` builds the app: CORS, JSON body, optional API key,
  routers, 404, error handler.
* `server/src/routes/health.ts` reports database, image storage and scene
  provider state. It answers 503 when the database is down.
* `server/src/routes/routes.ts` stores routes and their points. Length uses the
  haversine formula.
* `server/src/routes/images.ts` stores one image and returns a temporary link.
* `server/src/routes/vision.ts` sends one image to the scene provider. It saves
  the image only when storage is configured.
* `server/src/services/local-vision.ts` loads COCO-SSD with TensorFlow.js when
  the server starts. It keeps the state (`loading`, `ready`, `failed`, `off`)
  and answers `/vision/detect`. The server does not wait for the download, so
  health answers while the model loads.
* `server/src/image-decode.ts` turns JPEG and PNG pictures into raw pixels for
  the model. Large pictures are refused.
* `server/src/services/vlm.ts` speaks two provider formats: OpenAI-compatible
  chat completions and Google Gemini `generateContent`. Without a key it
  returns `VLM_NOT_CONFIGURED` and never a made-up description.
* Errors use one shape: `{ "error": { "code": "...", "message": "..." } }`.

## Three brains

| Brain | Server modules | Answer |
| --- | --- | --- |
| 1. Directional object intelligence | `services/local-vision.ts`, `image-decode.ts`, `routes/vision.ts` `/detect` | Where is the object? Clock hour, direction word, proximity band and a short phrase |
| 2. Route memory | `routes/environments.ts`, `routes/landmarks.ts`, `routes/guidance.ts`, `geometry.ts` | Where am I, and which way next? Saved points plus position and heading |
| 3. Scene understanding | `services/vlm.ts`, `services/web-search.ts`, `routes/vision.ts` `/describe`, `/frame` | What is this, and what do public sources say? |

In guide mode, one automatic picture goes to `/vision/frame`. That route runs
Brain 1 on every frame and Brain 3 only when asked. Brain 2 runs on the phone at
the same time, so no brain waits for another. The automatic summary runs every
5 frames by default to keep provider cost and speech time low.

The other pages call each brain directly. A failure in Brain 3 (no key, provider
down, search error) returns a description or a clear message and leaves Brain 1
and Brain 2 alone.

### Clock directions

The clock hour is the horizontal angle from the picture centre to the object
centre, using the camera view width and the client calibration angle. 12 is
straight ahead. Proximity comes from the object's height in the picture, not
from a depth model, so it is a band and not a distance in metres.

### Route guidance

Guidance finds the nearest saved point, picks the next point at least 2 metres
away, and returns one instruction. A turn is reported when the next segment
differs by 25 degrees or more. More than 30 metres from the route is
`off_route`, so the app asks the user to return to the start instead of guessing.

### Search check

A search result is kept only when it shares a word of four letters or more with
the search phrase. The summary step must then use only those results and say
when they do not confirm the place.

## Data model

```
environments 1 --- n routes 1 --- n route_points
                            \--- n landmarks
images (storage_key points to the object store)
```

`route_points` keeps latitude, longitude and an optional heading. The order is
kept by `seq`, so a route can be read back in the recorded direction.

## Images

Images are not kept in PostgreSQL. The database keeps a storage key, the type,
the size and a description. The object store keeps the bytes. This keeps the
database small and fast, and image links can expire.

## Limits of a web app

The earlier mobile app ran YOLOv8 in the phone with TensorFlow Lite and worked
offline. A browser version cannot do that in the same way:

* Object detection runs on the server, not in the browser, and only near the
  server. The pure JavaScript TensorFlow.js build uses the CPU: one picture can
  take several seconds. A phone browser cannot run this model offline here.
* The scene description comes from a cloud model, so it needs a network
  connection. Object detection does not.
* Camera and location need `localhost` or HTTPS.
* Location accuracy depends on the device and the browser.
* Route guidance now exists (`/routes/:id/guidance`), but it is based on saved
  points and the browser position, not on a room map. Indoor position can drift.
* Voice recognition and camera need Chrome on Android or Chrome on a computer,
  plus an HTTPS page.
* The phone sends each picture to the server, so guide mode needs a network
  connection to that server. Detection does not run in the phone.
