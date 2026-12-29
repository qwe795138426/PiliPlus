import 'dart:async';

import 'package:flutter/widgets.dart';

/// Only visible, non-persistent SC cards subscribe. The room and the full-screen
/// overlay can display the same countdown, but need only one wake-up per second.
class SuperChatClock with WidgetsBindingObserver {
  final _listeners = <VoidCallback>{};
  Timer? _timer;

  bool get running => _timer != null;

  void subscribe(VoidCallback listener) {
    if (!_listeners.add(listener) || _listeners.length > 1) return;
    final binding = WidgetsBinding.instance..addObserver(this);
    _sync(binding.lifecycleState);
  }

  void unsubscribe(VoidCallback listener) {
    if (!_listeners.remove(listener) || _listeners.isNotEmpty) return;
    WidgetsBinding.instance.removeObserver(this);
    _stop();
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _sync(AppLifecycleState? state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _stop();
    } else if (_listeners.isNotEmpty) {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasRunning = running;
    _sync(state);
    if (!wasRunning && running) _tick();
  }

  void _tick() {
    // Expiry removes the listener, sometimes also tearing down its siblings.
    for (final listener in _listeners.toList(growable: false)) {
      if (_listeners.contains(listener)) listener();
    }
  }
}
