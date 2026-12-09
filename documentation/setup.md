# VisionGuide AI - Setup

## 1. Requirements

| Tool | Version used here | Check |
| --- | --- | --- |
| Flutter | 3.50.2 stable (Dart 3.14.2) | `flutter --version` |
| Python | 3.11 or newer | `python --version` |
| Android SDK | API 21+ with a device or emulator | `flutter doctor` |
| Xcode | 14+ (iOS only, macOS only) | `flutter doctor` |

The Android build also needs `minSdk` 21 or higher. The current project uses
the Flutter default (`flutter.minSdkVersion`).

## 2. Mobile app

```bash
cd visionguide_ai/mobile
flutter pub get
flutter analyze
flutter run
```

### 2.1 Backend URL

The app talks to the backend over HTTP. Set the address at build time:

```bash
# Android emulator (10.0.2.2 is the host computer)
flutter run --dart-define=VISIONGUIDE_API_BASE_URL=http://10.0.2.2:8000

# A real phone on the same network
flutter run --dart-define=VISIONGUIDE_API_BASE_URL=http://192.168.1.20:8000
```

Default: `http://10.0.2.2:8000`.

### 2.2 Model files (required for detection)

The `.tflite` files are **not** in this repository because of their size.
Without them the app shows "model missing" and detection stays off. The app
does not fake results.

Put these files in `mobile/assets/models/`:

| File | Input | Used by |
| --- | --- | --- |
| `yolov8n_int8.tflite` | 320x320, int8 | LITE mode |
| `yolov8n_float16.tflite` | 640x640, float32 or float16 IO | BALANCED and ADVANCED |

The files must use the COCO 80-class layout that matches
`assets/models/coco_labels.txt`. See [../ml_models/README.md](../ml_models/README.md)
for the export commands and the licence.

### 2.3 Platform notes

* Camera frames: Android uses `nv21`, iOS uses `bgra8888`. The converter
  handles both.
* The app is portrait only.
* Speech output needs a TTS voice for the selected language. If no voice is
  installed, the app reports that speech is unavailable instead of pretending
  to speak.
* Android: the native `MainActivity.kt` reports ARCore, NNAPI, memory and
  camera count through the channel `com.visionguide/device`.
  iOS: `AppDelegate.swift` reports the same data with ARKit and AVFoundation.

### 2.4 Build (not verified on this machine)

```bash
cd visionguide_ai/mobile
flutter build apk --release        # needs the Android SDK
flutter build ios --release        # needs macOS and Xcode
```

No Android SDK or Xcode was available during development, so **no APK or iOS
build was made or tested**.

## 3. Backend

```bash
cd visionguide_ai/backend
python -m venv .venv
# Windows Git Bash:
./.venv/Scripts/python.exe -m pip install -r requirements.txt
# Linux/macOS:
# source .venv/bin/activate && pip install -r requirements.txt

cp .env.example .env    # then edit .env
./.venv/Scripts/python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000
```

Open `http://127.0.0.1:8000/docs` for the interactive OpenAPI page.

### 3.1 Environment variables

| Name | Default | Meaning |
| --- | --- | --- |
| `DATABASE_URL` | `sqlite:///./visionguide.db` | SQLAlchemy URL |
| `API_KEYS` | empty | Comma-separated client keys |
| `ALLOW_ANONYMOUS` | `true` | Allow requests with no key |
| `VLM_PROVIDER` | `none` | `openai`, `gemini` or `none` |
| `VLM_BASE_URL` | `https://api.openai.com/v1` | Any OpenAI-compatible URL |
| `VLM_MODEL` | `gpt-4o-mini` | Vision model name |
| `VLM_API_KEY` | empty | Key for that provider |
| `GEMINI_MODEL` | `gemini-2.0-flash` | Gemini model |
| `GEMINI_API_KEY` | empty | Gemini key |
| `OCR_ENGINE` | `none` | `pytesseract` or `none` |
| `TESSERACT_CMD` | empty | Path to the Tesseract binary |
| `REQUEST_TIMEOUT_SECONDS` | `30` | Provider timeout |
| `MAX_IMAGE_BYTES` | `8000000` | Upload limit |
| `CORS_ORIGINS` | `*` | Comma-separated origins |

Turn off anonymous access in production:

```
API_KEYS=change-me-to-a-long-random-value
ALLOW_ANONYMOUS=false
```

Then enter the same key in the app: **Settings > Privacy > Server key**.

### 3.2 Example `.env` for OpenAI

```
VLM_PROVIDER=openai
VLM_BASE_URL=https://api.openai.com/v1
VLM_MODEL=gpt-4o-mini
VLM_API_KEY=sk-...
```

The server checks `GET /api/v1/health` and reports `ai_configured: true`
only when a key is present.

### 3.3 OCR on the server (optional)

The phone already reads text offline with Google ML Kit. The server OCR
endpoint is optional and needs a local Tesseract install:

```
OCR_ENGINE=pytesseract
TESSERACT_CMD=C:\Program Files\Tesseract-OCR\tesseract.exe
```

When `OCR_ENGINE=none`, the endpoint returns HTTP 503 with code
`OCR_UNAVAILABLE`. It does not invent text.

## 4. Tests

```bash
# Backend
cd visionguide_ai/backend
./.venv/Scripts/python.exe -m pytest -q

# Mobile unit tests
cd visionguide_ai/mobile
flutter test
```

See [testing.md](testing.md) for what passed and what could not be checked on
the development machine.

## 5. Licence notes

* Ultralytics YOLOv8 is **AGPL-3.0** or a paid Ultralytics licence. Review
  this before you distribute the app or a model file.
* The TFLite runtime, Flutter and the Python packages have their own
  licences. Run `flutter pub deps` and `pip-licenses` to collect them.
* The backend uses the project's own licence. The key is never committed.
