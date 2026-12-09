# VisionGuide AI

**See Beyond Limits. Navigate with Confidence.**

A voice-first web helper for blind and low-vision users. It takes a picture,
asks a cloud model for a short scene description, speaks the answer, and keeps
recorded routes on a server.

> **Safety notice.** This app is a helper, not a replacement for a cane, a guide
> dog, a sighted assistant or your own attention. It cannot detect obstacles by
> itself. Positions and distances are estimates. It is not a certified medical
> or mobility device.

## Technology

| Part | Technology |
| --- | --- |
| Frontend | React, TypeScript, Tailwind CSS, Bootstrap |
| Backend | Express.js on Node.js, TypeScript |
| Data | PostgreSQL |
| Images | S3-compatible object storage (AWS S3, MinIO, Cloudflare R2) |
| Voice | Browser speech API (speech synthesis), on the device |

TypeScript is used for both apps. It compiles to JavaScript, so no separate
JavaScript files are needed.

## Features

* **Live assist.** Show the camera feed, take a picture, hear a short scene
  description. You can also choose a photo from the device.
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
    src/pages/       Home, Live assist, Saved routes, About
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

## Documentation

* [Architecture](documentation/architecture.md) - layers, request flow, data
  model, limits of a web app.
* [Setup](documentation/setup.md) - every tool, variable and command.
* [API](documentation/api_documentation.md) - every endpoint with payloads.
* [Testing](documentation/testing.md) - what was checked, what was not.

## Status

* Server: `npm run typecheck` and `npm run build` pass.
* Server start without a database gives the clear message "Cannot reach the
  database" and exit code 1.
* Web: `npm run typecheck` passes. `vite build` could not run on the development
  computer: the Windows Application Control policy blocks the native file of
  Rollup. The GitHub `Build` workflow runs the web build on every push.
* Not checked: the API did not run against a live PostgreSQL or MinIO, scene
  description was not called (no key), and no browser or phone test was done.
