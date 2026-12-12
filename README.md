# VisionGuide AI

**See Beyond Limits. Navigate with Confidence.**

A voice-first helper for blind and low-vision users. Guide mode runs on the
phone back camera: it takes pictures by itself, says where close objects are,
summarises the scene and remembers your path. You can also take a picture by
hand, ask for a description, and keep routes on a server.

> **Safety notice.** This app is a helper, not a replacement for a cane, a guide
> dog, a sighted assistant or your own attention. It cannot detect obstacles by
> itself. Positions and distances are estimates. It is not a certified medical
> or mobility device.

## Technology

| Part | Technology |
| --- | --- |
| Frontend | React, TypeScript, Tailwind CSS, Bootstrap |
| Backend | Express.js on Node.js, TypeScript |
| Phone access | Local `https` dev server (self-signed certificate) with an `/api` proxy |
| Data | PostgreSQL |
| Images | S3-compatible object storage (AWS S3, MinIO, Cloudflare R2) |
| Local AI model | COCO-SSD object detection (TensorFlow.js): on the phone in a background worker, and on the server as the fallback |
| Voice | Browser speech synthesis and speech recognition (Chrome on Android), on the device |

TypeScript is used for both apps. It compiles to JavaScript, so no separate
JavaScript files are needed.

## Three brains

| Brain | Question it answers | In this project |
| --- | --- | --- |
| 1. Directional object intelligence | Where is the object? | `POST /vision/detect`: local COCO-SSD model, clock hour relative to your forward direction, proximity band, spoken phrase, nearest first |
| 2. Intelligent route memory | Where am I, and where do I go? | Places, routes with points and landmarks, and `GET /routes/:id/guidance` for return guidance |
| 3. Scene understanding | What am I looking at? | `POST /vision/describe` and `/vision/frame`: scene summary, Google search of public information, checked sources, spoken answer |

The brains are separate. If Brain 3 (cloud AI or search) is off, Brain 1 still
works. Brain 2 needs a database and browser location.

In guide mode the three brains run together. The phone sends one automatic
picture to `POST /vision/frame`. That call always returns Brain 1, and returns
Brain 3 when the page asks for a summary. Brain 2 runs on the phone at the same
time: it records location points and asks for guidance. You are not asked to
take a picture.

## Features

* **Guide mode.** A phone page with the back camera. It takes a picture every
  2 to 8 seconds by itself and speaks the nearest close objects. It can give an
  automatic scene summary every 5 pictures. It records your path and guides you
  back on a saved one. Voice commands work while it runs. Danger warnings
  speak before answers, and a beep tells left from right. An object is
  reported only when 2 of the last 3 pictures show it, and the app says when
  it moves closer. The phone angle is set by a spoken two-step compass check,
  so no number field is needed.
* **Live assist.** Show the camera feed, take a picture, hear a short scene
  description. You can also choose a photo from the device.
* **Object detection.** Guide mode loads COCO-SSD in the phone browser and
  checks small pictures in a background worker. It needs no cloud provider and
  sends no picture. The server loads the same model at start and takes over when
  the phone model cannot run. Results are spoken by the page.
* **Saved routes.** Record a path with the browser location, save the points to
  PostgreSQL, list them, view the start point and the estimated length, and
  delete them.
* **Image store.** Pictures go to S3-compatible storage. The database keeps the
  record, size, type and description. Images come back through temporary links.
* **Images page.** Lists the stored images and opens one. When storage is off,
  the page says so and shows the setting to change.
* **Clear errors.** When image storage or the scene provider is off, the API
  answers with a clear message. The app never invents a result.

## Project layout

```
visionguide_ai/
  server/            Express + TypeScript API
    src/routes/      health, routes, images, vision
    src/services/    scene description provider
  web/               React + TypeScript client (Vite)
    src/pages/       Home, Guide mode, Live assist, Saved routes, Images, About
    src/speech.ts    speech output, speech queue and speech recognition wrappers
    src/beeps.ts     short left and right tones for danger warnings
    src/tracking.ts  the 3-picture history that confirms objects
  documentation/     architecture, setup, API, testing
  docker-compose.yml local PostgreSQL and MinIO
```

## Run the app

You need Node.js 20 or newer. For the local database and image store you also
need Docker. Without Docker, use any PostgreSQL server and any S3 service.

### 1. Start PostgreSQL and image storage

```bash
cd visionguide_ai
docker compose up -d
```

This starts PostgreSQL on `127.0.0.1:5432` and MinIO on `127.0.0.1:9000`.
MinIO console: http://127.0.0.1:9001 (user `visionguide`, password
`visionguide123`). In the console, make a bucket named `visionguide-images`.

### 2. Start the server

```bash
cd visionguide_ai/server
cp .env.example .env
npm install
npm run dev
```

The API starts on http://127.0.0.1:4000. Check it:
http://127.0.0.1:4000/api/v1/health

The server creates the database tables on the first start.

### 3. Start the web app

Open a second terminal:

```bash
cd visionguide_ai/web
cp .env.example .env.local
npm install
npm run dev
```

Open http://127.0.0.1:5173.

### 4. Use guide mode on a phone

The camera, the microphone and location need a secure page. A plain `http`
address on the local network is not secure, so the phone blocks them. The dev
server makes its own `https` page, so no tunnel is needed.

1. Keep the API running on `127.0.0.1:4000` (step 2).
2. Start the web app for the local network:

```bash
cd visionguide_ai/web
npm run dev:phone
```

3. Note the `Network` address in the output, for example
   `https://192.168.1.20:5173`.
4. Open that `https` address on the phone. The certificate is self-signed, so
   the browser warns. Tap **Advanced**, then **Proceed**.
5. Open the guide page, then use the browser menu and tap **Add to home
   screen**. The app then opens in full screen.

Keep `VITE_API_URL` empty in `web/.env.local`. The page then calls `/api/v1` on
its own https address. The dev server sends those calls to the API on this
computer, so there is no mixed content and no CORS problem.

If the phone refuses the self-signed certificate, use a tunnel instead:
`cloudflared tunnel --url http://127.0.0.1:5173` or `ngrok http 5173`, and open
the `https` link it prints.

Guide mode needs Chrome on Android for voice commands. On a computer, open
https://127.0.0.1:5173/guide in Chrome, accept the warning, and try it with the
built-in camera.

### Build for production

```bash
cd visionguide_ai/server
npm run build
npm start

cd visionguide_ai/web
npm run build
npm run preview
```

## Scene description is optional

Scene description is off until you set a provider in `server/.env`:

```dotenv
VLM_PROVIDER=openai
VLM_API_KEY=your-key
VLM_MODEL=gpt-4o-mini
```

Use `VLM_PROVIDER=gemini` for Google Gemini. With `VLM_PROVIDER=none` the app
still runs, but the Live assist page shows a clear "Cloud scene description is
off" message.

Never commit a key. `server/.env` is in `.gitignore`.

## Clock directions

Brain 1 gives each object a clock hour. 12 O'clock is your forward direction.

* The hour comes from the object's place in the picture, the camera view width
  (`LOCAL_VISION_FOV_DEG`, default 62) and a calibration angle.
* In guide mode, tap **Set phone angle** or say "set phone angle". The app
  speaks two steps: hold the phone flat and ahead, then hold it the way you
  walk with it. Tap **Ready** or say "ready" after each step. The app reads the
  compass twice and saves the difference. The value is kept in the browser as
  `vg.headingOffset`.
* The Live assist page still has a number field for a computer test. A blind
  user should use the guide mode setup, or the value from a previous setup.
* Distance is a band from the object's size in the picture: very close, close,
  medium or far. It is not a metre measurement.

## Web search for Brain 3

Scene description can add public information from Google Programmable Search.
Set these in `server/.env`:

```dotenv
GOOGLE_SEARCH_API_KEY=your-key
GOOGLE_SEARCH_CX=your-search-engine-id
```

When they are empty, the app says that web information is off. It never invents
history or names. Results are kept only when a result shares a word with the
search phrase, and the AI must say when the results do not confirm a place.

## Local AI model

The server loads the COCO-SSD object detection model when it starts. The model
files come from the TensorFlow.js model host on the first start. After that the
model stays in memory until the server stops.

* `LOCAL_VISION=on` (default) turns it on. `off` turns it off.
* `LOCAL_VISION_MIN_SCORE` is the lowest score to report (default `0.4`).
* `LOCAL_VISION_BASE` is `mobilenet_v2` (default) or `lite_mobilenet_v2` (faster,
  less accurate).
* `GET /api/v1/health` shows `localDetection` as `loading`, `ready`, `failed` or
  `off`.
* `POST /api/v1/vision/detect` returns the objects it finds.

Check the model without a database:

```bash
cd server
npm run check:model
```

This loads the model and runs it on a sample picture with people and a bus.
Set `SAMPLE_IMAGE` to use your own file, or `SAMPLE_IMAGE_URL` for a link.

## Documentation

* [Architecture](documentation/architecture.md) - layers, request flow, data
  model, limits of a web app.
* [Setup](documentation/setup.md) - every tool, variable and command.
* [API](documentation/api_documentation.md) - every endpoint with payloads.
* [Testing](documentation/testing.md) - what was checked, what was not.

## Status

* Server: `npm run typecheck` and `npm run build` pass.
* Guide mode: the page, the voice commands and the app manifest are written and
  type-checked. They were not run on a phone: no camera, microphone, location or
  compass test was done here.
* Phone detection: measured in Chromium on this computer. The worker took
  1,729 ms per picture (CPU, 6 pictures) and loaded in 2.4 s. The same model on
  the screen thread with WebGL took 85 ms. No phone was measured.
* Local HTTPS: `https://127.0.0.1:5173/guide` answered, and the `/api` proxy
  answered a test server on port 4000. The network link on a phone was not
  checked.
* Local model: `npm run check:model` loads COCO-SSD, finds objects in a sample
  picture and prints clock directions.
* Guidance math: checked in a temporary script (distance 111 m and bearing 0
  degrees for 0.001 degree north; 90 for east; turn left/right signs correct).
* `/vision/frame` over HTTP: answered 200 with 4 detections (person at 11
  O'clock, bus at 12, person at 12, person at 1) and `scene: null`. The smoke
  script now checks this call on every run.
* Not checked: the search call (no Google key), the full smoke script (no
  Docker here) and the guidance endpoint over HTTP (no database).
* Server start without a database gives the clear message "Cannot reach the
  database" and exit code 1.
* Web: `npm run typecheck` passes. `vite build` could not run on the development
  computer: the Windows Application Control policy blocks the native file of
  Rollup. The GitHub `Build` workflow runs the web build on every push.
* Not checked: the API did not run against a live PostgreSQL or MinIO, scene
  description was not called (no key), and no browser or phone test was done.
