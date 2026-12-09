# VisionGuide AI - Models

The app runs **YOLOv8n** (Ultralytics) as a TensorFlow Lite model for obstacle
detection. Text recognition uses Google ML Kit on the phone and needs no
model file.

The binary `.tflite` files are **not** in this repository. Put them in
`mobile/assets/models/` with the exact names below, or the app will report
that the model is missing.

## 1. Files the app expects

| File | Input | Tensor type | Used by |
| --- | --- | --- | --- |
| `yolov8n_int8.tflite` | 320x320 | int8 input and output | LITE mode |
| `yolov8n_float16.tflite` | 640x640 | float32 I/O (float16 weights are fine) | BALANCED, ADVANCED |

`coco_labels.txt` (80 COCO names) is already in `mobile/assets/models/` and
must match the class order of the model.

The detector reads the input and output tensor types from the model, so a
float32, float16-weight or int8 export all work. Both output layouts
`[1,84,8400]` and `[1,8400,84]` are supported.

## 2. Export commands

Install Ultralytics in a Python environment:

```bash
python -m venv .venv
# Windows
./.venv/Scripts/python.exe -m pip install ultralytics
# Linux / macOS
# source .venv/bin/activate && pip install ultralytics
```

### 2.1 Balanced / advanced model (640, float)

```bash
yolo export model=yolov8n.pt format=tflite imgsz=640
```

This writes `yolov8n_saved_model/yolov8n_float32.tflite`. Copy it:

```bash
cp yolov8n_saved_model/yolov8n_float32.tflite ../mobile/assets/models/yolov8n_float16.tflite
```

If your Ultralytics version produces `yolov8n_float16.tflite`, use that file
directly. The file name in the assets folder must stay
`yolov8n_float16.tflite` because that is what `AppConfig` uses.

### 2.2 Lite model (320, int8)

```bash
yolo export model=yolov8n.pt format=tflite imgsz=320 int8=True
```

This writes an integer-quantised model (usually `yolov8n_integer_quant.tflite`).
Copy it to `mobile/assets/models/yolov8n_int8.tflite`.

Int8 export needs calibration images. Ultralytics uses COCO `val2017` by
default. Pass `data=coco.yaml` if the dataset is not found automatically.

### 2.3 Check the export

```python
import tensorflow as tf
for path in ("yolov8n_float16.tflite", "yolov8n_int8.tflite"):
    interpreter = tf.lite.Interpreter(model_path=path)
    interpreter.allocate_tensors()
    print(path)
    print(" input :", interpreter.get_input_details()[0]["shape"],
          interpreter.get_input_details()[0]["dtype"])
    print(" output:", interpreter.get_output_details()[0]["shape"],
          interpreter.get_output_details()[0]["dtype"])
```

Expected input: `[1, 640, 640, 3]` or `[1, 320, 320, 3]`.
Expected output: `[1, 84, 8400]` or `[1, 8400, 84]` for 640;
`[1, 84, 2100]` or `[1, 2100, 84]` for 320.

## 3. Licences

* **Ultralytics YOLOv8** is licensed under **AGPL-3.0** or a commercial
  Ultralytics licence. If you ship this app, you must follow AGPL-3.0
  (publish the source of the app that uses the model) or buy the commercial
  licence. This is your decision; the repository does not grant one.
* COCO class names are from the COCO dataset (CC BY 4.0 for the annotations).
* TensorFlow Lite runtime: Apache-2.0.

## 4. Accuracy and limits

* YOLOv8n is the smallest model. It misses small and thin objects, glass
  doors, low-contrast steps and objects at the edge of the frame.
* Distances are rough estimates from the box size. They are not measurements.
* A model trained on COCO knows 80 everyday classes. It does not know
  "staircase", "pothole" or "wet floor".
* Test the app with the model you ship. Do not trust a label or a dataset
  score as proof of real-world safety.

## 5. Optional depth model

`ml_models/depth_estimation/` is a placeholder. Advanced mode requests depth
estimates, but the app does not load a depth model yet; the flag only records
the intent. No depth result is shown or spoken. Add a model and a service
before you enable it.
