# VisionGuide AI - Architecture

## 1. Purpose

VisionGuide AI is a voice-first assistant for blind and visually impaired
people. It has three "brains":

| Brain | Runs on | Input | Output |
| --- | --- | --- | --- |
| **Obstacle detection** | Phone (offline) | Camera frames | Spoken obstacle alerts |
| **Route memory** | Phone (offline) | Phone sensors and camera fingerprints | Step-by-step return guidance |
| **Scene understanding** | Optional cloud server | One photo and a question | A sentence or a short answer |

The app does not replace a cane, a guide dog or a person. It has no safety
certification and must not be used as the only navigation aid.

## 2. System view

```
┌───────────────────────────── Phone (Flutter) ─────────────────────────────┐
│                                                                          │
│  Screens (18) ── Providers ── Services                                   │
│                    │                                                     │
│      ┌─────────────┼──────────────┬─────────────┬──────────────┐         │
│      │             │              │             │              │         │
│  Vision         Navigation     Speech         OCR          Storage      │
│  YOLOv8n        Dead reckoning TTS + STT    ML Kit       SQLite         │
│  tflite         + dHash        + commands   (offline)    (sqflite)      │
│                                                                          │
└───────────────────────────────┬──────────────────────────────────────────┘
                                │ HTTPS (optional, user enabled)
                                ▼
                  ┌───────────────────────────┐
                  │ FastAPI backend           │
                  │ /ai /ocr /routes /health  │
                  │ OpenAI-compatible / Gemini│
                  │ SQLite + SQLAlchemy       │
                  └───────────────────────────┘
```

Everything except the cloud AI call works with no network connection.

## 3. Mobile layers

```
lib/
  main.dart              App entry: portrait only, crash guard
  app.dart               MultiProvider composition, routes
  config/                Build-time settings and asset paths
  core/                  Service container, errors, geometry, fingerprint
  models/                Detection, route, runtime profile, settings, message
  database/              SQLite schema and repositories
  services/
    vision/              YOLO detector, post-processing, distance, alerts
    runtime/             Model manager, adaptive runtime
    navigation/          Localization, route recorder, return guidance
    speech/              Text to speech, speech to text, command parser
    ai/                  Backend client
    capabilities/        Device report (memory, NNAPI, ARCore/ARKit)
  providers/             ChangeNotifier state for each screen
  screens/               User interface
  widgets/               Shared UI parts
```

### 3.1 Provider graph

`SettingsProvider` and `RuntimeProvider` share one `AdaptiveRuntime`, which
owns the `ModelManager`. `VisionProvider`, `AssistantProvider`,
`OcrProvider` and `NavigationProvider` each own one `CameraController`; only
one screen is active at a time and each provider releases its camera on
dispose. `VoiceProvider` owns the shared TTS and STT services.

### 3.2 Obstacle detection pipeline

1. `CameraController` with `ImageFormatGroup.nv21` (Android) or `bgra8888`
   (iOS); `FrameConverter` makes a packed RGB buffer (`dart:isolate`).
2. `AdaptiveRuntime` gives the frame interval. Frames that arrive early are
   dropped. At most one frame waits for inference.
3. `YoloDetector` letterboxes the frame to 320 or 640 px, fills the tensor as
   float32 or int8 (type read from the model), runs the interpreter and
   dequantises int8 output.
4. `decodeYoloOutput` supports `[1,84,8400]` and `[1,8400,84]` layouts, maps
   boxes back through the letterbox and runs class-wise NMS.
5. `DistanceEstimator` gives a rough distance from the box height and the
   assumed vertical field of view. It is labelled as an estimate in the UI.
6. `AlertPolicy` picks one obstacle per cycle, uses cool-downs per object and
   zone, and never says that the path is clear.
7. `TtsService` speaks the alert. An urgent alert interrupts lower priority
   speech.

### 3.3 Adaptive runtime

`selectRuntimeProfile` (in `core/platform/device_capability.dart`) chooses a
profile from RAM, CPU cores and platform flags:

| Mode | Model | Input | Interval | Camera | Depth |
| --- | --- | --- | --- | --- | --- |
| LITE | `yolov8n_int8.tflite` | 320 | 700 ms | 640 px | off |
| BALANCED | `yolov8n_float16.tflite` | 640 | 400 ms | 960 px | off |
| ADVANCED | `yolov8n_float16.tflite` | 640 | 250 ms | 1280 px | on |

Rules:

* A device with too little RAM is forced to LITE mode, and the app says why.
* NNAPI (Android) and Metal (iOS) are used only outside LITE mode.
* `AdaptiveRuntime` watches the average latency of the last 10 frames. Above
  600 ms it slows the interval (up to 2000 ms). Below 180 ms it speeds up
  again, never faster than the profile allows.
* `ModelManager` unloads the model on low memory and after three inference
  failures in a row.

### 3.4 Indoor navigation (honest limits)

* The phone has no indoor positioning system that this app can trust. The
  app uses **dead reckoning**: step detection from the accelerometer and
  heading from the magnetometer, with the gyroscope as a fallback.
* Each step adds `stepLength` metres (default 0.68 m) along the heading.
  Error grows with distance and with magnetic interference.
* During recording, the app saves landmarks: a short name, the estimated
  position and heading, and a **dHash** fingerprint of the camera frame.
* During return, the current fingerprint is compared with saved fingerprints
  by Hamming distance. A match corrects the position estimate. Without a
  match the guidance says that confidence is low instead of guessing.
* ARCore and ARKit availability is reported (native method channel
  `com.visionguide/device`) but their pose is **not** used.
* No GPS permission is requested.

### 3.5 Storage

SQLite database `visionguide.db`, schema version 1:

* `users` - name, language, voice preferences.
* `saved_routes` - route name, start point, distance, timestamps.
* `route_landmarks` - position, heading, fingerprint, notes (cascade delete).
* `user_settings` - single row with speech, mode, privacy and emergency flags.

Settings are read and written through `SettingsRepository`; routes through
`RouteRepository`. The API key for the backend is stored in
`flutter_secure_storage`, never in SQLite.

### 3.6 Permissions

| Platform | Permission | Why |
| --- | --- | --- |
| Android | `CAMERA` | Detection, OCR, landmarks |
| Android | `RECORD_AUDIO` | Voice commands |
| Android | `INTERNET` | Optional cloud AI |
| iOS | `NSCameraUsageDescription` | Same as camera |
| iOS | `NSMicrophoneUsageDescription` | Voice commands |
| iOS | `NSSpeechRecognitionUsageDescription` | Voice commands |

No location permission is declared.

## 4. Backend

`create_app(provider=None, settings=None)` builds the FastAPI app so tests
can inject a fake provider and an in-memory database.

* `app/core/` - settings, API-key check, error types, logging.
* `app/models/` - Pydantic request and response models.
* `app/database/` - SQLAlchemy engine, session, table creation.
* `app/services/` - VLM providers, OCR, image checks, route storage.
* `app/api/routes/` - health, auth, ai, ocr, routes.

The VLM layer is provider-agnostic: `openai` works with any
OpenAI-compatible chat endpoint, `gemini` uses the Gemini REST API, and
`none` returns a clear "not configured" error. The server never invents an
answer when no provider is configured.

## 5. Error handling

* `AppFailure` carries a stable code and a spoken-friendly message.
* The UI shows the spoken message and offers the next step (for example:
  "Model file missing. See the setup guide.").
* Network, timeout, 401, 422 and 5xx responses map to distinct failures.
* Silent failures are logged with `AppLog`, never shown as success.
