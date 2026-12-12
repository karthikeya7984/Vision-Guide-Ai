# API

Base path: `/api/v1`
Default address: `http://127.0.0.1:4000`

## Common rules

* The body is JSON, except image uploads, which use `multipart/form-data` with
  the field name `image`.
* When `API_KEY` is set on the server, send the header `x-api-key: <value>`.
  `/health` needs no key.
* Errors always look like this:

```json
{ "error": { "code": "ROUTE_NOT_FOUND", "message": "There is no route with this id." } }
```

## GET /health

No key needed.

```json
{
  "status": "ok",
  "service": "visionguide-server",
  "database": "up",
  "imageStorage": "configured",
  "sceneDescription": "openai",
  "localDetection": "ready",
  "localDetectionError": null,
  "webSearch": "configured",
  "time": "2026-12-09T10:00:00.000Z"
}
```

Status is 200 when the database answers, 503 when it does not.

## POST /vision/detect

Find objects with the local model. Needs no cloud provider and no API key of
its own.

* Body: `image` (JPEG or PNG file), field name `image`.

```json
{
  "model": "coco-ssd",
  "headingOffsetDeg": 0,
  "detections": [
    {
      "label": "person",
      "score": 0.92,
      "box": { "x": 54, "y": 61, "width": 180, "height": 340 },
      "clock": 11,
      "direction": "front-left",
      "proximity": "very_close",
      "phrase": "person at 11 O'clock, very close."
    }
  ]
}
```

`box` is in pixels of the picture: left, top, width and height. `clock` is the
hour relative to your forward direction (12 is straight ahead). `proximity` is
`very_close`, `close`, `medium` or `far`, judged from the object's height in the
picture. The list is empty when nothing reaches the minimum score, and it is
sorted nearest first.

Optional form field `headingOffsetDeg` (number, -180 to 180) turns the clock
when the phone is not held straight in front of the body. A bad value gives 400
`BAD_OFFSET`.

| Status | Code | Meaning |
| --- | --- | --- |
| 400 | `IMAGE_REQUIRED` | No image in the request |
| 413 | `IMAGE_TOO_LARGE` | More than 25 megapixels |
| 415 | `UNSUPPORTED_MEDIA` | Not a JPEG or PNG picture |
| 503 | `LOCAL_MODEL_UNAVAILABLE` | The model is loading or failed |
| 503 | `LOCAL_VISION_OFF` | `LOCAL_VISION=off` on the server |

## POST /vision/frame

The call that guide mode uses for each automatic picture. It returns Brain 1
always and Brain 3 when asked, from one upload.

* Body: `image` (JPEG or PNG file), field name `image`.
* Optional fields: `headingOffsetDeg` (number, -180 to 180), `describe`
  (`true` to add the scene summary), `search` (`true` to also search the web),
  `detect` (`false` to skip the server detection), `prompt` (text for the
  summary).

```json
{
  "model": "coco-ssd",
  "headingOffsetDeg": 0,
  "detections": [
    { "label": "chair", "score": 0.71, "box": { "x": 210, "y": 240, "width": 140, "height": 210 },
      "clock": 1, "direction": "front-right", "proximity": "close",
      "phrase": "chair at 1 O'clock, close." }
  ],
  "scene": null,
  "sceneError": null
}
```

With `describe=true` and a provider set, `scene` holds the same fields as
`POST /vision/describe` (`description`, `context`, `search`, `searchError`).

* The image is not stored, so no database row is made for each frame.
* With no provider, `scene` is null and `sceneError` says the summary is off.
  The detections are still returned.
* Web search runs only when `search=true`, because each search costs money.
* Guide mode detects objects in the phone. It sends `detect=false` when it
  only needs the summary, so the server skips its own detection. The answer
  then has `detected: false` and an empty `detections` list.

| Status | Code | Meaning |
| --- | --- | --- |
| 400 | `IMAGE_REQUIRED` | No image in the request |
| 400 | `BAD_OFFSET` | `headingOffsetDeg` is not a number from -180 to 180 |
| 413 | `LIMIT_FILE_SIZE` | Image is larger than `MAX_UPLOAD_MB` |
| 415 | `UNSUPPORTED_MEDIA` | File is not an image |
| 503 | `LOCAL_MODEL_UNAVAILABLE` | The model is loading or failed |

## POST /vision/describe

Ask for a scene description.

* Body: `image` (file), `prompt` (text, optional).
* Needs `VLM_PROVIDER` and `VLM_API_KEY` on the server.

```json
{
  "description": "A narrow corridor. A box stands on the left. The path ahead is clear.",
  "imageId": "8a4c...",
  "url": "https://...temporary-link..."
}
```

The answer also carries Brain 3 fields when web search is configured:

```json
{
  "description": "A stone hall with a large statue in the centre.",
  "context": "The search results suggest this may be a temple hall, but they do not confirm the name.",
  "search": { "query": "stone temple hall statue", "results": [ { "title": "...", "link": "...", "source": "example.org", "snippet": "..." } ] },
  "searchError": "optional message when the search call failed"
}
```

`context` is null when no search ran. Send `search=false` in the form to skip
web search for one picture. `imageId` and `url` come only when image storage is
on.

| Status | Code | Meaning |
| --- | --- | --- |
| 400 | `IMAGE_REQUIRED` | No image in the request |
| 413 | `LIMIT_FILE_SIZE` | Image is larger than `MAX_UPLOAD_MB` |
| 415 | `UNSUPPORTED_MEDIA` | File is not an image |
| 502 | `VLM_FAILED` | The provider refused or failed |
| 503 | `VLM_NOT_CONFIGURED` | No provider is set |

## POST /images

Store one image.

* Body: `image` (file).
* Needs image storage.

```json
{ "id": "6f1d...", "contentType": "image/jpeg", "byteSize": 184233, "url": "https://..." }
```

## GET /images

Return the last 24 image records, newest first.

```json
{ "images": [ { "id": "...", "contentType": "image/jpeg", "byteSize": 184233,
  "description": null, "createdAt": "2026-12-09T10:00:00.000Z" } ] }
```

## GET /images/:id

One image record with a temporary link.

## GET /routes

List routes with a point count.

```json
{ "routes": [ { "id": "...", "name": "Front door to kitchen", "notes": null,
  "createdAt": "2026-12-09T10:00:00.000Z", "pointCount": 42 } ] }
```

## POST /routes

Make a route.

```json
{ "name": "Front door to kitchen", "notes": "optional text" }
```

Answers 201 with the new route. A wrong name gives 400 `BAD_NAME`. More than
500 characters of notes gives 400 `BAD_NOTES`.

## GET /routes/:id

One route with its points and length.

```json
{
  "id": "...",
  "name": "Front door to kitchen",
  "notes": null,
  "createdAt": "2026-12-09T10:00:00.000Z",
  "pointCount": 2,
  "distanceMeters": 14,
  "points": [
    { "seq": 1, "latitude": 12.9716, "longitude": 77.5946, "heading": 90,
      "recordedAt": "2026-12-09T10:00:00.000Z" }
  ]
}
```

## POST /routes/:id/points

Add points to a route. Send 1 to 500 points.

```json
{ "points": [ { "latitude": 12.9716, "longitude": 77.5946, "heading": 90 } ] }
```

Answers 201 `{ "inserted": 1 }`.

Each point must be an object with a number `latitude` from -90 to 90, a number
`longitude` from -180 to 180, and an optional `heading`. A heading must be a
number from 0 to 360, or `null` when the direction is unknown. A bad point
gives 400 `BAD_POINT`, and the message names the point number. An id that is not
a valid id gives 400 `BAD_ID`.

## GET /environments

List saved places.

```json
{ "environments": [ { "id": "...", "name": "My home", "notes": null,
  "createdAt": "2026-12-09T10:00:00.000Z", "routeCount": 3 } ] }
```

## POST /environments

```json
{ "name": "My home" }
```

Answers 201. A bad name gives 400 `BAD_NAME`.

## DELETE /environments/:id

Answers 204. A missing place gives 404 `ENVIRONMENT_NOT_FOUND`.

## GET /routes/:id/landmarks

List the landmarks of a route, in order.

## POST /routes/:id/landmarks

```json
{ "name": "blue door", "note": "turn right here", "latitude": 12.9716, "longitude": 77.5946 }
```

`note`, `latitude` and `longitude` are optional. Send both numbers or neither.
Answers 201 with the landmark.

## GET /routes/:id/guidance

Ask for one instruction to walk back along a saved route.

Query: `lat` and `lng` (required), `heading` (optional compass degrees).

```json
{
  "status": "go",
  "instruction": "Turn right to face the path. Move 12 metres forward. The path then turns left.",
  "distanceToNextMeters": 12,
  "bearingToNextDeg": 84,
  "nextBearingDeg": 120,
  "turn": "left",
  "remainingMeters": 40,
  "note": "This uses saved points and the browser position. Indoor position can drift."
}
```

`status` is `go`, `arrived` (within 8 m of the last point) or `off_route` (more
than 30 m from the nearest saved point). A route with fewer than two points
gives 400 `ROUTE_TOO_SHORT`. Bad coordinates give 400 `BAD_POSITION`.

## DELETE /routes/:id

Delete a route and its points. Answers 204. A missing route gives 404
`ROUTE_NOT_FOUND`. An id that is not a valid id gives 400 `BAD_ID`.
