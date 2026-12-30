import 'dart:async';

import 'package:get/get.dart';

/// The token request, history prefetch and socket all belong to one visit.
class LiveMessageSession {
  int? _room;
  int _generation = 0;

  bool Function()? start(int room) {
    if (_room == room) return null;
    _room = room;
    final generation = ++_generation;
    return () => generation == _generation;
  }

  void stop() {
    _generation++;
    _room = null;
  }
}

class LiveLikeBatch {
  final count = 0.obs;
  int? _room;
  int _generation = 0;
  Timer? _timer;

  int down(int room) {
    if (_room != room) reset();
    _room = room;
    _generation++;
    _timer?.cancel();
    _timer = null;
    count.value++;
    return _generation;
  }

  void finishPress(
    int press,
    void Function(int room, int clicks, bool Function() current) send, {
    required int clicks,
  }) {
    if (press != _generation || count.value == 0) return;
    // Replace the provisional tap. A cancelled hold must not send a like.
    count.value += clicks - 1;
    if (clicks > 1) {
      final total = count.value;
      count.value = 0;
      send(_room!, total, () => press == _generation);
    } else {
      up(send);
    }
  }

  void up(void Function(int room, int clicks, bool Function() current) send) {
    final room = _room;
    if (room == null || count.value == 0 || _timer != null) return;
    final generation = _generation;
    _timer = Timer(const Duration(milliseconds: 800), () {
      _timer = null;
      final clicks = count.value;
      count.value = 0;
      send(room, clicks, () => generation == _generation);
    });
  }

  void reset() {
    _timer?.cancel();
    _timer = null;
    _room = null;
    _generation++;
    count.value = 0;
  }
}
