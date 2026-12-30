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

  void schedule({
    required bool live,
    required void Function() retry,
    bool Function()? canRetry,
  }) {
    if (!_enabled || _pending != null || _cooldown != null) return;
    _pending = Timer(const Duration(seconds: 3), () {
      _pending = null;
      if (canRetry?.call() == false) return;
      if (!live) {
        _cooldown = Timer(const Duration(seconds: 10), () => _cooldown = null);
      }
      retry();
    });
  }

  void cancelPending() {
    _pending?.cancel();
    _pending = null;
  }

  void reset() {
    cancelPending();
    _cooldown?.cancel();
    _cooldown = null;
  }
}
