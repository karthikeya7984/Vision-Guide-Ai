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
* `server/src/services/vlm.ts` speaks two provider formats: OpenAI-compatible
  chat completions and Google Gemini `generateContent`. Without a key it
  returns `VLM_NOT_CONFIGURED` and never a made-up description.
* Errors use one shape: `{ "error": { "code": "...", "message": "..." } }`.

## Data model

```
routes 1 --- n route_points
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

* There is no offline object detection in this version. The scene description
  comes from a cloud model, so it needs a network connection.
* Camera and location need `localhost` or HTTPS.
* Location accuracy depends on the device and the browser.
* There is no route guidance engine. A saved route is a list of points; the app
  shows the start point and the length only.
