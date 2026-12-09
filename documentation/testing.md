# Testing

## What was checked

| Check | Command | Result |
| --- | --- | --- |
| Server types | `cd server && npm run typecheck` | Passed |
| Server build | `cd server && npm run build` | Passed |
| Web types | `cd web && npm run typecheck` | Passed |
| Web build | `cd web && npm run build` | **Blocked**: the Windows Application Control policy blocks Rollup's native file. Run it in GitHub Actions. |

## What was not checked

* **No live database.** Docker and PostgreSQL are not installed on the
  development computer. The API was not started against a real database, so
  route creation, point saving and reading were not run.
* **No live image store.** MinIO was not started. Image upload and temporary
  links were not run.
* **No scene provider.** No key was available. `/vision/describe` was not
  called. Its error path for a missing provider is covered by the code only.
* **No browser test.** The pages were not opened. Camera, speech and location
  were not tried.
* **No phone test.**

## How to test by hand

1. Start the services: `docker compose up -d`.
2. Make the bucket `visionguide-images` in the MinIO console.
3. Start the server and the web app (see [setup](setup.md)).
4. Open http://127.0.0.1:4000/api/v1/health and check `database: up`.
5. Open http://127.0.0.1:5173/assist and allow the camera. Take a picture. With
   no provider, the page must show the "Cloud scene description is off" message.
   With a provider, it must show and speak a description.
6. Open http://127.0.0.1:5173/routes, allow location, record for a few seconds,
   stop, and check the route in the list.
7. Delete the route and check that it is gone.

## API checks with curl

```bash
curl http://127.0.0.1:4000/api/v1/health

curl -X POST http://127.0.0.1:4000/api/v1/routes \
  -H "content-type: application/json" \
  -d '{"name":"Test route"}'

curl -X POST http://127.0.0.1:4000/api/v1/routes/<id>/points \
  -H "content-type: application/json" \
  -d '{"points":[{"latitude":12.9716,"longitude":77.5946,"heading":90}]}'

curl http://127.0.0.1:4000/api/v1/routes/<id>

curl -X POST http://127.0.0.1:4000/api/v1/images \
  -F "image=@scene.jpg"

curl -X POST http://127.0.0.1:4000/api/v1/vision/describe \
  -F "image=@scene.jpg"
```

With `API_KEY` set, add `-H "x-api-key: <value>"` to every call except health.
