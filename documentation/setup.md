# Setup

## Tools

| Tool | Version | Use |
| --- | --- | --- |
| Node.js | 20 or newer | Server and web app |
| npm | 10 or newer | Packages and scripts |
| Docker | any recent | Optional: local PostgreSQL and MinIO |
| PostgreSQL | 16 | Data store |
| S3 service | any | Image store |

## Install

```bash
cd server
npm install

cd ../web
npm install
```

## Server environment

Copy `server/.env.example` to `server/.env` and change the values.

| Variable | Default | Meaning |
| --- | --- | --- |
| `PORT` | `4000` | HTTP port |
| `CORS_ORIGIN` | `http://127.0.0.1:5173` | Allowed web origin |
| `API_KEY` | empty | When set, every `/api` call needs `x-api-key` |
| `DATABASE_URL` | local PostgreSQL | Connection string |
| `S3_BUCKET` | `visionguide-images` | Image bucket. Empty turns image storage off |
| `S3_REGION` | `us-east-1` | Region |
| `S3_ENDPOINT` | `http://127.0.0.1:9000` | MinIO or another S3 endpoint |
| `S3_ACCESS_KEY_ID` | `visionguide` | S3 user |
| `S3_SECRET_ACCESS_KEY` | `visionguide123` | S3 password |
| `S3_FORCE_PATH_STYLE` | `true` | Needed by MinIO |
| `VLM_PROVIDER` | `none` | `none`, `openai` or `gemini` |
| `VLM_API_KEY` | empty | Provider key |
| `VLM_MODEL` | provider default | For example `gpt-4o-mini` |
| `VLM_BASE_URL` | provider default | Change for a compatible server |
| `MAX_UPLOAD_MB` | `8` | Largest accepted image |
| `LOCAL_VISION` | `on` | Load the local COCO-SSD model at start |
| `LOCAL_VISION_MIN_SCORE` | `0.4` | Lowest reported detection score |
| `LOCAL_VISION_BASE` | `mobilenet_v2` | Or `lite_mobilenet_v2` for a faster, less accurate model |
| `LOCAL_VISION_FOV_DEG` | `62` | Camera view width, used for clock directions |
| `GOOGLE_SEARCH_API_KEY` | empty | Google Programmable Search key for Brain 3 |
| `GOOGLE_SEARCH_CX` | empty | Search engine id from programmablesearchengine.google.com |

## Web environment

Copy `web/.env.example` to `web/.env.local`.

| Variable | Meaning |
| --- | --- |
| `VITE_API_URL` | API address. Keep it empty on an `https` page; the app then uses `/api/v1` on its own address |
| `VITE_DEV_API_PROXY` | Shell variable: API address for the dev proxy, default `http://127.0.0.1:4000` |
| `VITE_DEV_HOST` | Shell variable: dev server bind address, default `127.0.0.1` |
| `VITE_API_KEY` | Same value as `API_KEY`, when that is set |

## Database

The server creates these tables on start:

* `routes` - id, name, notes, created_at
* `route_points` - route id, order number, latitude, longitude, heading, time
* `images` - id, storage key, type, size, description, time

No migration tool is used. The create statements run on every start and are
safe to repeat.

## Image storage

With MinIO from `docker-compose.yml`:

1. Open http://127.0.0.1:9001 and sign in.
2. Make a bucket named `visionguide-images`.
3. Keep the bucket private. The API makes a temporary link for each image.

With AWS S3, set `S3_ENDPOINT` empty, set the region, and use a user that can
put and get objects in the bucket.

## Commands

| Command | Where | What it does |
| --- | --- | --- |
| `npm run dev` | `server/` | Start the API and restart on change |
| `npm run build` | `server/` | Compile TypeScript to `dist/` |
| `npm start` | `server/` | Run the compiled API |
| `npm run typecheck` | `server/` | Check types only |
| `npm run check:model` | `server/` | Load the local model and detect objects in a sample picture |
| `npm run dev` | `web/` | Start Vite with local HTTPS on port 5173 |
| `npm run dev:phone` | `web/` | Same, and reachable from the phone on the local network |
| `npm run build` | `web/` | Type check and make `dist/` |
| `npm run preview` | `web/` | Serve the built web app |
| `docker compose up -d` | project root | Start PostgreSQL and MinIO |
| `docker compose down` | project root | Stop them |

## Local model

The server loads COCO-SSD when it starts. The first load downloads the model
from the TensorFlow.js host, so it needs a network connection once. After that
the model stays in memory. Health shows the state in `localDetection`.

If the model fails, the server keeps running and `/vision/detect` answers 503
with the reason. The cloud scene description still works.

## Google search

Brain 3 uses the official Google Programmable Search JSON API. Make a search
engine at programmablesearchengine.google.com, then copy its id to
`GOOGLE_SEARCH_CX`. Enable the Custom Search API in Google Cloud and copy its key
to `GOOGLE_SEARCH_API_KEY`.

With no key, `/vision/describe` still returns the picture description. It only
skips the web part and the page says so.

## Camera and location

The browser gives camera, microphone and location access only on `localhost` or
on an HTTPS page. On a phone, open the site through HTTPS, not through a plain
IP address.

## Guide mode on a phone

The dev server makes its own `https` page with a self-signed certificate. A
phone on the same network can open it.

1. Start the API: `cd server && npm run dev`.
2. Start the web app for the local network:

```bash
cd web
npm run dev:phone
```

3. In the output, find the `Network` address, for example
   `https://192.168.1.20:5173`.
4. Open that address in Chrome on the phone. The certificate is self-signed.
   Tap **Advanced**, then **Proceed**.
5. Allow the camera, the microphone and location.
6. Use the browser menu and tap **Add to home screen**, so the app opens in
   full screen and starts on the guide page.

Keep `VITE_API_URL` empty in `web/.env.local` or in the shell. On an `https`
page the app calls `/api/v1` on its own address, and the dev server forwards it
to `http://127.0.0.1:4000` (change this with `VITE_DEV_API_PROXY`). A tunnel is
not needed. If the phone refuses the certificate, use
`cloudflared tunnel --url http://127.0.0.1:5173` or `ngrok http 5173` instead.

Do not use a plain `http://192.168.x.x` address. The phone blocks the camera and
the microphone on it.

On Windows, the firewall may ask about Node.js the first time. Allow it on the
private network, or the phone cannot reach port 5173.

Compass heading for guidance needs the device orientation event. Some browsers
do not send it; guidance then works from position only.

## Problems

| Message | Cause | Fix |
| --- | --- | --- |
| `Cannot reach the database` | PostgreSQL is not running | Start it and check `DATABASE_URL` |
| `STORAGE_NOT_CONFIGURED` | `S3_BUCKET` is empty | Start MinIO and set the bucket |
| `VLM_NOT_CONFIGURED` | No scene provider | Set `VLM_PROVIDER` and `VLM_API_KEY` |
| `UNAUTHORIZED` | `API_KEY` is set on the server | Put the same value in `VITE_API_KEY` |
| Camera message | Permission denied | Allow camera access in the browser |
