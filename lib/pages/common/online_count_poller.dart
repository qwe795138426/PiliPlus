import 'dart:async';

import 'package:PiliPlus/utils/android/image_cache_policy.dart';
import 'package:flutter/foundation.dart';

typedef OnlineVideo = ({int aid, String bvid, int cid});

/// One active request. A switch during a slow response queues only the latest episode.
class OnlineCountPoller {
  OnlineCountPoller({
    required this.current,
    required this.fetch,
    required this.publish,
  });

  final OnlineVideo Function() current;
  final Future<String?> Function(OnlineVideo) fetch;
  final ValueChanged<String> publish;
  bool _active = false;
  OnlineVideo? _pending;
  int _generation = 0;
  Timer? _timer;
  OnlineVideo? _lastVideo;
  int _failures = 0;

  Duration get _interval {
    final base = AndroidImageCachePolicy.coverMode == VideoCoverMode.powerSave
        ? 30
        : 10;
    return Duration(seconds: (base << _failures).clamp(base, 120));
  }

  void start() {
    if (_active) return;
    _active = true;
    _failures = 0;
    AndroidImageCachePolicy.coverChanges.addListener(_schedule);
    refresh();
  }

  void stop() {
    if (!_active) return;
    _active = false;
    _generation++;
    AndroidImageCachePolicy.coverChanges.removeListener(_schedule);
    _timer?.cancel();
  }

  void _schedule() {
    if (!_active || _pending != null) return;
    _timer?.cancel();
    _timer = Timer(_interval, refresh);
  }

  void refresh() {
    if (!_active || _pending != null) return;
    _timer?.cancel();
    final video = current();
    if (video != _lastVideo) _failures = 0;
    _lastVideo = _pending = video;
    unawaited(_load(video, _generation));
  }

  Future<void> _load(OnlineVideo video, int generation) async {
    var success = false;
    try {
      final count = await fetch(video);
      if (_active &&
          generation == _generation &&
          video == current() &&
          count != null) {
        success = true;
        publish(count);
      }
    } catch (error) {
      if (kDebugMode) debugPrint('Online count refresh failed: $error');
    } finally {
      _pending = null;
      if (_active) {
        if (generation != _generation || video != current()) {
          refresh();
        } else {
          _failures = success ? 0 : (_failures + 1).clamp(0, 4);
          _schedule();
        }
      }
    }
  }
}
