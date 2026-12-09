import '../../models/detection.dart';

/// Very small IoU tracker. Stable ids let the app avoid repeating an alert for
/// the same object and let the overlay label stay on one object.
class SimpleTracker {
  SimpleTracker({this.iouThreshold = 0.3, this.maxMissedFrames = 8});

  final double iouThreshold;
  final int maxMissedFrames;

  final Map<int, Detection> _tracks = {};
  final Map<int, int> _missed = {};
  int _nextId = 1;

  List<Detection> update(List<Detection> detections) {
    final usedTracks = <int>{};
    final updated = <Detection>[];

    for (final detection in detections) {
      int? bestId;
      var bestIou = iouThreshold;
      for (final entry in _tracks.entries) {
        if (usedTracks.contains(entry.key)) continue;
        final iou = detection.box.iou(entry.value.box);
        if (iou > bestIou) {
          bestIou = iou;
          bestId = entry.key;
        }
      }
      if (bestId == null) {
        bestId = _nextId++;
      }
      usedTracks.add(bestId);
      final tracked = detection.copyWith(trackId: bestId);
      _tracks[bestId] = tracked;
      _missed[bestId] = 0;
      updated.add(tracked);
    }

    final stale = <int>[];
    for (final id in _tracks.keys) {
      if (usedTracks.contains(id)) continue;
      final missed = (_missed[id] ?? 0) + 1;
      _missed[id] = missed;
      if (missed > maxMissedFrames) stale.add(id);
    }
    for (final id in stale) {
      _tracks.remove(id);
      _missed.remove(id);
    }
    return updated;
  }

  void reset() {
    _tracks.clear();
    _missed.clear();
    _nextId = 1;
  }
}
