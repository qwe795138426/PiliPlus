import 'dart:io' show Platform;

import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:audio_session/audio_session.dart';
import 'package:synchronized/synchronized.dart';

abstract interface class AudioFocusOwner {
  Future<void> onPause();
  void Function()? interrupt();
  void setDucked(bool duck);
}

class AudioSessionHandler {
  AudioFocusOwner? _owner;
  AudioFocusOwner? get owner => _owner;
  set owner(AudioFocusOwner? value) {
    final previous = _owner;
    if (identical(value, previous)) return;
    _resume = null;
    _owner = value;
    if (previous != null) release(previous, closing: true);
    if (value != null) {
      // Revoke autoplay synchronously, including an outstanding live URL.
      final video = PlPlayerController.instance;
      _handoff = video?.yieldToAudio();
    }
  }

  final bool _isIOS;
  late AudioSession _session;
  void Function()? _resume;
  bool _interrupted = false;
  bool get interrupted => _interrupted;

  late final Future<void> _ready;

  Future<void>? _handoff;
  final _focusLock = Lock();
  Object? _client;
  int _request = 0;
  bool _active = false;

  // The platform session is shared. Serialize native calls, but invalidate
  // intent immediately even when a previous platform grant is outstanding.
  Future<bool> activate(Object client) {
    final request = ++_request;
    _client = client;
    return _focusLock.synchronized(() async {
      await _ready;
      if (client is AudioFocusOwner) await _handoff;
      if (_interrupted || request != _request) return false;
      final granted = await _session.setActive(true);
      if (granted) _active = true;
      return granted && request == _request;
    });
  }

  void release(Object client, {bool closing = false}) {
    if (!identical(client, _client)) return;
    // Abandoning transient focus also drops the Android gain callback.
    if (_interrupted && !closing) return;
    _client = null;
    ++_request;
    if (_interrupted && !_isIOS) {
      _interrupted = false;
      _resume = null;
    }
    _focusLock.synchronized(() async {
      if (_client != null || !_active) return;
      if (await _session.setActive(false)) _active = false;
    });
  }

  AudioSessionHandler({AudioSession? session, bool? isIOS})
    : _isIOS = isIOS ?? Platform.isIOS {
    _ready = initSession(session);
  }

  Future<void> initSession([AudioSession? session]) async {
    _session = session ?? await AudioSession.instance;
    _session.configure(const AudioSessionConfiguration.music());

    _session.interruptionEventStream.listen(_onInterrupted);

    // 耳机拔出暂停
    _session.becomingNoisyEventStream.listen((_) {
      _resume = null;
      owner?.onPause() ??
          videoPlayerServiceHandler?.onPause?.call() ??
          PlPlayerController.pauseIfExists();
    });
  }

  void _onInterrupted(AudioInterruptionEvent event) {
    if (event.begin) {
      final player = PlPlayerController.instance;
      switch (event.type) {
        case .duck:
          if (owner case final audio?) {
            audio.setDucked(true);
          } else {
            player?.beginDuck();
          }
        case .pause:
        case .unknown:
          owner?.setDucked(false);
          player?.endDuck();
          // Android permanent loss has no paired gain. iOS starts with
          // unknown and reports whether resuming is allowed on interruption end.
          if (event.type == .unknown && !_isIOS) {
            _resume = null;
            _interrupted = false;
            owner?.onPause() ??
                videoPlayerServiceHandler?.onPause?.call() ??
                PlPlayerController.pauseIfExists(isInterrupt: true);
            player?.syncPlaybackPermission();
            return;
          }
          if (_interrupted) return;
          _interrupted = true;
          player?.syncPlaybackPermission();
          final audio = owner;
          final resume = audio?.interrupt();
          _resume = () {
            if (identical(audio, owner)) resume?.call();
          };
      }
    } else {
      switch (event.type) {
        case .duck:
          owner?.setDucked(false);
          PlPlayerController.instance?.endDuck();
        case .pause:
          if (!_interrupted) return;
          _interrupted = false;
          PlPlayerController.instance?.syncPlaybackPermission();
          final resume = _resume;
          _resume = null;
          resume?.call();
        case .unknown:
          if (!_interrupted) return;
          owner?.onPause();
          PlPlayerController.pauseIfExists(isInterrupt: true);
          _interrupted = false;
          PlPlayerController.instance?.syncPlaybackPermission();
          _resume = null;
      }
    }
  }
}
