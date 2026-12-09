# VisionGuide AI

**See Beyond Limits. Navigate with Confidence.**

A voice-first mobile assistant for blind and visually impaired users. It
detects obstacles in real time, remembers indoor routes and gives spoken
return guidance, reads text aloud, and can describe a scene with an optional
cloud AI.

> **Safety notice.** This app is a helper, not a replacement for a cane, a
> guide dog, a sighted assistant or your own attention. Detection can miss
> obstacles. Distances are estimates. Indoor position drifts. It is not a
> certified medical or mobility device.

## What it does

| Feature | Where it runs | Notes |
| --- | --- | --- |
| Obstacle detection and spoken alerts | Phone, offline | YOLOv8n in TensorFlow Lite |
| Indoor route record and return | Phone, offline | Steps + compass + visual landmarks |
| Text reading | Phone, offline | Google ML Kit |
| Voice commands | Phone, offline | Speech to text, then TTS reply |
| Scene description and Q&A | Optional cloud server | FastAPI, OpenAI-compatible or Gemini |
| Route backup | Optional cloud server | SQLite on the server, per-client keys |

The app works with no network connection. Cloud AI is off until the user turns
it on in Settings, and it never invents an answer when no provider is set.

## Project layout

```
visionguide_ai/
  mobile/            Flutter app (18 screens)
  backend/           FastAPI server, SQLAlchemy, pytest
  documentation/     architecture, setup, API, testing
  ml_models/         model notes and export configs
```

## Quick start

```bash
# 1. Mobile app
cd visionguide_ai/mobile
flutter pub get
flutter analyze
flutter run
```

```bash
# 2. Backend (optional)
cd visionguide_ai/backend
python -m venv .venv
./.venv/Scripts/python.exe -m pip install -r requirements.txt
cp .env.example .env
./.venv/Scripts/python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000
```

The app expects two `.tflite` files in `mobile/assets/models/`. They are not
in the repository. See [ml_models/README.md](ml_models/README.md) for the
export commands, the exact file names and the licence terms.

## Documentation

* [Architecture](documentation/architecture.md) - layers, detection pipeline,
  adaptive runtime, indoor navigation limits.
* [Setup](documentation/setup.md) - tools, model files, environment variables,
  build commands.
* [API](documentation/api_documentation.md) - every endpoint with payloads.
* [Testing](documentation/testing.md) - what passed, what is unverified.

## Model licence

Ultralytics YOLOv8 is **AGPL-3.0** or a paid Ultralytics licence. Review this
before you distribute the app or a model file. The backend key and provider
keys must never be committed.

## Status

* Backend: 17 pytest tests pass.
* Mobile: `flutter analyze` reports 0 errors. Unit tests are written but the
  Windows Application Control policy blocked `impellerc.exe`, so the test
  runner did not start on the development machine.
* No Android APK or iOS build was made (no Android SDK or Xcode available).
* No real-device tests were done.

These limits are repeated in [documentation/testing.md](documentation/testing.md).
