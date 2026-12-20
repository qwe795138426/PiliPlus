import 'dart:io' show Platform;

import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:audio_session/audio_session.dart';

class AudioSessionHandler {
  late AudioSession _session;
  void Function()? _resume;
  bool _interrupted = false;
  bool get interrupted => _interrupted;

  late final Future<void> _ready;

  Future<bool> setActive(bool active) async {
    await _ready;
    // Abandoning transient focus also drops the Android gain callback.
    if (_interrupted) return !active;
    return _session.setActive(active);
  }

  AudioSessionHandler({AudioSession? session}) {
    _ready = initSession(session);
  }

  Future<void> initSession([AudioSession? session]) async {
    _session = session ?? await AudioSession.instance;
    _session.configure(const AudioSessionConfiguration.music());

    _session.interruptionEventStream.listen(_onInterrupted);

    // 耳机拔出暂停
    _session.becomingNoisyEventStream.listen((_) {
      _resume = null;
      videoPlayerServiceHandler?.onPause?.call() ??
          PlPlayerController.pauseIfExists();
    });
  }

  void _onInterrupted(AudioInterruptionEvent event) {
    if (event.begin) {
      final player = PlPlayerController.instance;
      switch (event.type) {
        case .duck:
          player?.beginDuck();
        case .pause:
        case .unknown:
          player?.endDuck();
          // Android permanent loss has no paired gain. iOS starts with
          // unknown and reports whether resuming is allowed on interruption end.
          if (event.type == .unknown && !Platform.isIOS) {
            _resume = null;
            _interrupted = false;
            videoPlayerServiceHandler?.onPause?.call() ??
                PlPlayerController.pauseIfExists(isInterrupt: true);
            player?.syncPlaybackPermission();
            return;
          }
          if (_interrupted) return;
          _interrupted = true;
          player?.syncPlaybackPermission();
          _resume = null;
          final isAudioPlaying = videoPlayerServiceHandler?.isPlaying;
          if (isAudioPlaying != null) {
            if (isAudioPlaying()) {
              final play = videoPlayerServiceHandler?.onPlay;
              videoPlayerServiceHandler?.onPause?.call();
              _resume = () {
                if (play == videoPlayerServiceHandler?.onPlay) play?.call();
              };
            }
          }
      }
    } else {
      switch (event.type) {
        case .duck:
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
          PlPlayerController.pauseIfExists(isInterrupt: true);
          _interrupted = false;
          PlPlayerController.instance?.syncPlaybackPermission();
          _resume = null;
      }
    }
  }
}
