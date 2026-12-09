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

## Web environment

Copy `web/.env.example` to `web/.env.local`.

| Variable | Meaning |
| --- | --- |
| `VITE_API_URL` | API address, default `http://127.0.0.1:4000/api/v1` |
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
| `npm run dev` | `web/` | Start Vite on port 5173 |
| `npm run build` | `web/` | Type check and make `dist/` |
| `npm run preview` | `web/` | Serve the built web app |
| `docker compose up -d` | project root | Start PostgreSQL and MinIO |
| `docker compose down` | project root | Stop them |

## Camera and location

The browser gives camera and location access only on `localhost` or on an
HTTPS page. On a phone, open the site through HTTPS, not through a plain IP
address.

## Problems

| Message | Cause | Fix |
| --- | --- | --- |
| `Cannot reach the database` | PostgreSQL is not running | Start it and check `DATABASE_URL` |
| `STORAGE_NOT_CONFIGURED` | `S3_BUCKET` is empty | Start MinIO and set the bucket |
| `VLM_NOT_CONFIGURED` | No scene provider | Set `VLM_PROVIDER` and `VLM_API_KEY` |
| `UNAUTHORIZED` | `API_KEY` is set on the server | Put the same value in `VITE_API_KEY` |
| Camera message | Permission denied | Allow camera access in the browser |
