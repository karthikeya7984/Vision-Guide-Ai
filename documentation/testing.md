# Testing

## Local model check

`npm run check:model` loads COCO-SSD and runs it on a sample picture with people
and a bus. It needs no database and no Docker.

```bash
cd server
npm run check:model
```

A good result prints the model state `ready`, the time taken, and lines such as
`person 92% at x=54 y=61`.

Result on the development computer: model `ready`, 4 objects found in the
sample picture:

```
person at 11 O'clock, close. (99%, front-left)
bus at 12 O'clock, close. (93%, straight ahead)
person at 12 O'clock, close. (62%, straight ahead)
person at 1 O'clock, close. (61%, front-right)
```

The run took 4.3 seconds on the CPU after the first load. The clock hours match
the people and bus in the picture.

The smoke script uses this picture for its `/vision/frame` check, so the check
expects at least one detection.

`/vision/frame` was called over HTTP on a temporary server without a database.
It answered 200 in 3.8 seconds with 4 detections: person at 11 O'clock, bus at
12, person at 12 and person at 1. `scene` was null, as expected, because the
request did not ask for a summary. The full script was not run here, because
Docker is not installed on this computer.

Guidance maths was checked in a temporary script: 0.001 degree north is 111 m
at bearing 0, east is bearing 90, and the turn signs are correct (right +90,
left -90).

## End-to-end script

`server/scripts/api-smoke.mjs` starts the API against a real PostgreSQL and
MinIO, then calls the endpoints:

```bash
cd server
npm run test:api
```

The script:

1. Starts `docker compose up -d` (PostgreSQL and MinIO). Use
   `npm run test:api -- --no-docker` when they already run.
2. Makes the `S3_BUCKET` bucket when it is missing.
3. Starts the built server on port 4100.
4. Calls `GET /health`, `POST /routes`, `POST /routes/:id/points` (also one bad
   heading), `GET /routes/:id`, `POST /images`, `GET /images/:id`, opens the
   image link and runs `DELETE /routes/:id`.
5. Waits up to 2 minutes for the local model, then posts the sample picture to
   `POST /vision/frame`. It checks that the answer is 200, that there is at
   least one detection, that the first detection has a clock hour, a direction
   and a phrase, and that the cloud scene model is not called without a
   request. The sample is the same `bus.jpg` as `npm run check:model`. Set
   `SAMPLE_IMAGE` or `SAMPLE_IMAGE_URL` to use another picture. When
   `LOCAL_VISION=off` or the model failed, the script prints SKIP for this part.
6. Prints one PASS or FAIL line per check and a total. Exit code 1 on failure.

Docker services stay up after the script. Stop them with
`docker compose down`.

## What was checked

| Check | Command | Result |
| --- | --- | --- |
| Server types | `cd server && npm run typecheck` | Passed |
| Server build | `cd server && npm run build` | Passed |
| Web types | `cd web && npm run typecheck` | Passed |
| Web build | `cd web && npm run build` | **Blocked**: the Windows Application Control policy blocks Rollup's native file. Run it in GitHub Actions. |

## Guide mode

Guide mode needs a real camera and a secure page. It was not run here.

To test it:

1. Follow "Guide mode on a phone" in [setup](setup.md). Start the web app with
   `npm run dev:phone`.
2. Open the `https` Network address on the phone and accept the certificate
   warning. The page must load, and `/api/v1/health` style calls must answer
   through the dev proxy.
3. Start the guide. The Detection box must show `loading`, then `ready`, then a
   time per picture. Turn off the network and check that detection still
   works; only the scene summary needs the server.
3. Open the guide page and tap **Start guide**. Allow the camera.
4. The preview must show the back camera. After a few seconds the Obstacles box
   lists objects with a clock hour.
5. Point the camera at a chair or a person nearby. The phone must speak the
   nearest close object once, not at every picture. An object on the left must
   play one low tone first, and an object on the right two high tones.
6. Move the chair or walk toward it. The next warning must add "Moving closer".
7. Wave the phone so an object appears in only one picture. That object must
   not be reported.
8. Tap **Describe scene**. With no provider the page must show that the summary
   is off. With a provider it must show and speak the summary.
9. Allow location, walk a few steps, then tap **Save path**. Check that the path
   appears under Saved routes.
10. Choose the path and tap **Guide me back**. Check the spoken instruction.
11. Ask for a scene summary, then step near an object during the speech. The
    summary must stop, the warning must speak, and the summary must speak again
    from the start after it.
12. Tap **Voice commands**, allow the microphone, and say "describe". Say
    "faster" and check that the picture timing changes.
13. Tap **Set phone angle**. Allow motion access when asked. The phone must
    speak step 1 of 2. Tap **Ready**, then hear step 2, and tap **Ready** again.
    The phone must speak the saved angle, for example "30 degrees to the
    right". The same value must appear in the Phone angle box and in
    `localStorage` under `vg.headingOffset`.
14. Say "set phone angle" with voice commands on. The spoken steps must start
    again. Say "ready" twice instead of tapping.
15. On a phone without compass events, the app must say that the compass did
    not answer and keep the old value.

The speech queue was checked with a temporary script and a fake speaker: two
answers stay in order, a danger jumps the queue, the interrupted answer speaks
again, the newest danger replaces an older waiting one, and clear stops the
speech. The beeps were not heard on a phone; the audio needs a real device.

## Phone detection speed

Measured in Chromium on the development computer, with the same model
(`lite_mobilenet_v2`) and the sample `bus.jpg` at 240 by 320 pixels:

| Path | Load | Per picture |
| --- | --- | --- |
| Background worker (CPU) | 2.4 to 3.7 s | 1,729 ms average, 6 pictures |
| Screen thread with WebGL | same model | 85 ms average, 6 pictures (34 to 64 ms after the first) |
| Server `/vision/frame` | model loaded at server start | 3,755 ms round trip |

The worker has no WebGL, so it uses the CPU. It is about 2 seconds faster than
the server and sends no picture, but WebGL on the screen thread is about 20
times faster than the worker. Both runs found the same 4 objects.

Not measured: a real phone. Phone speed depends on the processor and the
browser. The page shows its own measurement in the Detection box, so read the
numbers there on the phone.

The phone angle setup was not tried on a phone: the compass, the iOS motion
permission and the spoken steps need a real device. The angle arithmetic was
reviewed by hand: a 30 degree right turn saves +30, and an angle across north
(for example 350 to 10) gives +20, not -340. The page type-checks.

The 3-picture rule was checked with a temporary script and made-up detections:
one picture reports nothing, two pictures report the object, a missing newest
picture drops it, two of three still report it across a gap, a bigger box and a
nearer band both say "moving closer", a small change does not, and the newest
picture gives the clock hour. The rule was not tried with the real camera.

The local HTTPS server was checked on the development computer:

* `npm run dev` made a certificate in `node_modules/.vite/basic-ssl` and served
the app on `https://127.0.0.1:5173`. `/guide` answered 200.
* A test server on `127.0.0.1:4000` answered through the dev proxy at
  `https://127.0.0.1:5173/api/v1/health` with the expected JSON.
* `npm run dev:phone` printed a `Network` address.

Not checked: a phone was not tried, and this computer did not accept a
connection to its own network address. Allow Node.js in the Windows firewall,
then check the `https` Network link on the phone.

## What was not checked

* **No live database.** Docker and PostgreSQL are not installed on the
  development computer. The API was not started against a real database, so
  route creation, point saving and reading were not run.
* **No live image store.** MinIO was not started. Image upload and temporary
  links were not run.
* **No scene provider.** No key was available. `/vision/describe` was not
  called. Its error path for a missing provider is covered by the code only.
* **No Google search key.** The search service and its result check were not
  called against the real API.
* **No guidance over HTTP.** `/routes/:id/guidance` needs a database. Only its
  maths helpers were run.
* **No browser test.** The pages were not opened. Camera, speech and location
  were not tried.
* **No phone test.** Camera, microphone, compass and location were not tried on
  a phone. The installable manifest and the icons were made but not installed.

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
