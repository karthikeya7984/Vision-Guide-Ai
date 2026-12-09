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
  "time": "2026-12-09T10:00:00.000Z"
}
```

Status is 200 when the database answers, 503 when it does not.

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

`imageId` and `url` come only when image storage is on.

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

## DELETE /routes/:id

Delete a route and its points. Answers 204. A missing route gives 404
`ROUTE_NOT_FOUND`. An id that is not a valid id gives 400 `BAD_ID`.
