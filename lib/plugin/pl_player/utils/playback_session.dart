import 'package:synchronized/synchronized.dart';

/// Linearize native opens, but revoke old continuations immediately. Pausing
/// cancels autoplay without discarding a source that is still being prepared.
class PlaybackSession {
  final _opens = Lock();
  int _source = 0;
  int _intent = 0;
  int? _reopening;
  bool _loading = false;
  bool _wantsPlay = false;
  bool _active = false;

  bool get loading => _loading;
  bool get reopening => _reopening != null;
  bool get active => _active;
  bool get wantsPlay => _wantsPlay;
  int get intent => _intent;
  int get source => _source;

  bool canResume(int? pausedIntent) =>
      _active && !_wantsPlay && pausedIntent == _intent;

  int select(bool play) {
    _wantsPlay = play;
    return ++_intent;
  }

  void invalidate() {
    _source++;
    select(false);
    _loading = _active = false;
    _reopening = null;
  }

  Future<void> replace({
    required bool autoplay,
    required Future<void> Function(bool Function() current) initialize,
  }) {
    final source = ++_source;
    select(autoplay);
    _loading = _active = true;
    _reopening = null;
    bool current() => source == _source;
    return _opens.synchronized(() async {
      if (!current()) return;
      try {
        await initialize(current);
      } finally {
        if (current()) _loading = false;
      }
    });
  }

  Future<void> reopen({
    required Future<void> Function() openPaused,
    required Future<void> Function() play,
  }) async {
    if (!_active || _loading || _reopening != null) return;
    final intent = _intent;
    _reopening = intent;
    try {
      await _opens.synchronized(() async {
        if (intent != _intent) return;
        await openPaused();
        if (_wantsPlay && intent == _intent) await play();
      });
    } finally {
      if (_reopening == intent) _reopening = null;
    }
  }
}
