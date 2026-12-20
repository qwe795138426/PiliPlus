import 'dart:async';

class PlaybackRetry {
  bool _enabled = true;
  Timer? _pending;

  void suspend() {
    reset();
    _enabled = false;
  }

  void resume() => _enabled = true;
  Timer? _cooldown;

  void schedule({required bool live, required void Function() retry}) {
    if (!_enabled || _pending != null || _cooldown != null) return;
    _pending = Timer(const Duration(seconds: 3), () {
      _pending = null;
      retry();
    });
    if (!live) {
      _cooldown = Timer(const Duration(seconds: 10), () => _cooldown = null);
    }
  }

  void reset() {
    _pending?.cancel();
    _cooldown?.cancel();
    _pending = _cooldown = null;
  }
}
