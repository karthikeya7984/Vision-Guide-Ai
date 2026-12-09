import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../models/detection.dart';
import '../models/runtime_profile.dart';

/// Camera preview with an optional detection overlay.
class CameraView extends StatelessWidget {
  const CameraView({
    super.key,
    required this.controller,
    this.detections = const [],
    this.placeholder,
    this.isBusy = false,
  });

  final CameraController? controller;
  final List<Detection> detections;
  final Widget? placeholder;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final camera = controller;
    final theme = Theme.of(context);

    if (camera == null || !camera.value.isInitialized) {
      return Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(20),
        ),
        alignment: Alignment.center,
        child: placeholder ??
            Text(
              'Camera preview appears here.',
              style: theme.textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
      );
    }

    final previewSize = camera.value.previewSize;
    final aspect = previewSize == null ? 4 / 3 : previewSize.height / previewSize.width;

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: AspectRatio(
        aspectRatio: aspect,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CameraPreview(camera),
            if (detections.isNotEmpty)
              CustomPaint(
                painter: DetectionOverlayPainter(
                  detections: detections,
                  color: theme.colorScheme.primary,
                ),
              ),
            if (isBusy)
              Container(
                color: Colors.black38,
                alignment: Alignment.center,
                child: const CircularProgressIndicator(),
              ),
            Positioned(
              left: 12,
              top: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  camera.description.lensDirection == CameraLensDirection.front
                      ? 'Front camera'
                      : 'Rear camera',
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Draws obstacle boxes on top of the preview. Boxes are normalised.
class DetectionOverlayPainter extends CustomPainter {
  DetectionOverlayPainter({required this.detections, required this.color});

  final List<Detection> detections;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = color;
    final textStyle = TextStyle(
      color: Colors.black,
      fontSize: math.max(12, size.shortestSide * 0.035),
      fontWeight: FontWeight.w700,
    );

    for (final detection in detections) {
      try {
        final box = detection.box;
        final rect = Rect.fromLTRB(
          box.left * size.width,
          box.top * size.height,
          box.right * size.width,
          box.bottom * size.height,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(6)),
          paint,
        );
        final label = detection.label;
        final painter = TextPainter(
          text: TextSpan(text: label, style: textStyle),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: size.width);
        final background = Rect.fromLTWH(
          rect.left,
          math.max(0, rect.top - painter.height - 8),
          painter.width + 12,
          painter.height + 6,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(background, const Radius.circular(4)),
          Paint()..color = color.withValues(alpha: 0.9),
        );
        painter.paint(canvas, Offset(background.left + 6, background.top + 3));
      } catch (_) {
        // A malformed detection must never break the overlay.
      }
    }
  }

  @override
  bool shouldRepaint(covariant DetectionOverlayPainter oldDelegate) =>
      oldDelegate.detections != detections;
}

/// Helper text for the processing mode badge near the preview.
String modeBadgeText(ProcessingMode mode) {
  switch (mode) {
    case ProcessingMode.lite:
      return 'LITE';
    case ProcessingMode.balanced:
      return 'BALANCED';
    case ProcessingMode.advanced:
      return 'ADVANCED';
  }
}
