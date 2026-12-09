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
* `web/src/pages/` holds four pages: Home, Live assist, Saved routes, About.
* `web/src/components/Layout.tsx` holds the navigation and the safety footer.
* Styling uses Bootstrap components and Tailwind utility classes. Tailwind is
  imported without its reset, so it does not change Bootstrap styles.
* The camera uses `getUserMedia`, a canvas captures one frame, and the frame
  goes to the server as a JPEG.
* Voice uses `speechSynthesis` in the browser. The text stays on the device.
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
| 3. Scene understanding | `services/vlm.ts`, `services/web-search.ts`, `routes/vision.ts` `/describe` | What is this, and what do public sources say? |

The pages call each brain directly. A failure in Brain 3 (no key, provider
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
* There is no route guidance engine. A saved route is a list of points; the app
  shows the start point and the length only.
