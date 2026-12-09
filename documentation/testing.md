# VisionGuide AI - Testing

This page states exactly what was tested and what was not. It does not claim
more than the results show.

## 1. Backend

Command:

```bash
cd visionguide_ai/backend
./.venv/Scripts/python.exe -m pytest -q
```

Result on 2026-12-09: **17 tests passed**.

Test files:

| File | Covers |
| --- | --- |
| `tests/test_health.py` | Health payload, database flag, provider state |
| `tests/test_ai.py` | Describe scene, ask question, validation, no provider, fake provider |
| `tests/test_ai.py` (OCR part) | OCR disabled path returns 503 `OCR_UNAVAILABLE` |
| `tests/test_routes.py` | Sync, list, delete, per-client isolation, 404 |
| `tests/test_security.py` | Key check, anonymous mode, wrong key |

`tests/conftest.py` uses a temporary SQLite file, `VLM_PROVIDER=none` and a
`FakeProvider`, so no network and no real key are needed.

## 2. Mobile unit tests

Command:

```bash
cd visionguide_ai/mobile
flutter test
```

Test files (`mobile/test/`):

| File | Covers |
| --- | --- |
| `yolo_postprocess_test.dart` | Both output layouts, NMS, letterbox mapping, threshold |
| `alert_policy_test.dart` | Priority, cool-down, no "path clear" text, speech text |
| `command_parser_test.dart` | Voice commands and unknown input |
| `adaptive_runtime_test.dart` | Slower and faster interval decisions |
| `route_guidance_test.dart` | Landmark match, low confidence, empty route |
| `fingerprint_test.dart` | dHash stability and Hamming distance |
| `database_test.dart` | Schema, route save/load/delete, settings round-trip (`sqflite_common_ffi`) |
| `backend_client_test.dart` | URL building, 401 mapping, timeout mapping (mock HTTP) |

### Status on the development machine

`flutter analyze` reports **0 errors**. The remaining messages are info-level
lints (for example the newer `package:material_ui` import advice) and no
warnings.

`flutter test` **could not run** on this computer. Windows Application
Control blocks the Flutter engine tools in the SDK cache:

* `impellerc.exe` (shader compiler) when the asset bundle is built;
* `flutter_tester.exe` (test host) when the test runner starts, even with
  `--no-test-assets`.

```
Flutter failed to run "...\engine\windows-x64\flutter_tester.exe ..."
An Application Control policy or security policy has blocked execution.
```

The test code compiles and `flutter analyze` reports 0 errors, but no test
ran. To run them, use a machine where Smart App Control / WDAC does not block
Flutter engine tools, or add an exclusion for the Flutter SDK folder.

## 3. Not verified

| Item | Reason |
| --- | --- |
| Android APK build | No Android SDK on the development machine |
| iOS build | No macOS or Xcode |
| Real camera, TTS, STT, sensors | No phone or emulator available |
| Real YOLO model accuracy | `.tflite` files are not included; no model was exported here |
| Indoor position accuracy | Needs walking tests with a real phone |
| Cloud AI end to end | No provider key used in this work |

Do not read the unit tests as proof that the app is safe to use while walking.
They check logic only.

## 4. Manual test checklist (for a real phone)

1. Install the app and grant camera and microphone access.
2. Onboarding speaks and finishes; the setting is saved after restart.
3. Smart Vision: point at a chair. It is spoken once and not repeated for the
   cool-down period.
4. Remove the model file: the app reports "model missing" and does not show
   fake boxes.
5. Record a short route with two landmarks. Walk it back and listen to the
   guidance. Turn the phone to check that low confidence is announced.
6. Read a printed page in the OCR screen. Compare the text with the page.
7. Turn off the network. Everything except scene understanding must work.
8. Turn on cloud AI with no key. The app must say the server is not
   configured, not invent a description.
9. Change speech speed and language; restart and confirm the values persist.
10. Use TalkBack (Android) or VoiceOver (iOS) on each screen.
