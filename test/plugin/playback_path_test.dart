import 'dart:async';
import 'dart:typed_data';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/data.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/services/audio_session.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:media_kit/media_kit.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
// Test double for the platform instance exported by wakelock_plus.
// ignore: depend_on_referenced_packages
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

class _Wake extends WakelockPlusPlatformInterface {
  @override
  Future<void> toggle({required bool enable}) async {}
}

class _Focus extends Fake implements AudioSession {
  bool grant = true;
  Completer<bool>? pending;
  final events = StreamController<AudioInterruptionEvent>.broadcast(sync: true);
  @override
  Stream<AudioInterruptionEvent> get interruptionEventStream => events.stream;
  @override
  Stream<void> get becomingNoisyEventStream => const Stream.empty();
  void send(bool begin, AudioInterruptionType type) =>
      events.add(AudioInterruptionEvent(begin, type));
  @override
  Future<void> configure(AudioSessionConfiguration configuration) async {}
  @override
  Future<bool> setActive(
    bool active, {
    AVAudioSessionSetActiveOptions? avAudioSessionSetActiveOptions,
    AndroidAudioFocusGainType? androidAudioFocusGainType,
    AndroidAudioAttributes? androidAudioAttributes,
    bool? androidWillPauseWhenDucked,
    AudioSessionConfiguration? fallbackConfiguration,
  }) async => active ? (await pending?.future ?? grant) : true;
}

class _Events extends Fake implements PlayerStream {
  final errors = StreamController<String>.broadcast(sync: true);
  @override
  Stream<String> get error => errors.stream;
  @override
  dynamic noSuchMethod(Invocation invocation) => const Stream<Never>.empty();
}

class _Player extends Fake implements Player {
  @override
  final _Events stream = _Events();
  @override
  final state = PlayerState();
  @override
  final current = <Media>[];
  int plays = 0;
  final opens = <Media>[];
  final tracks = <String>[];
  final volumes = <double>[];
  Completer<void>? opening;
  Completer<void>? starting;
  @override
  bool disposed = false;
  @override
  Future<void> open(
    Playable playable, {
    bool play = true,
    bool synchronized = true,
  }) async {
    expectSync(play, isFalse);
    expectSync(disposed, isFalse);
    opens.add(playable as Media);
    current
      ..clear()
      ..add(playable);
    state.playing = false;
    await opening?.future;
  }

  @override
  Future<void> play({bool synchronized = true}) async {
    expectSync(disposed, isFalse);
    plays++;
    await starting?.future;
    state.playing = true;
  }

  @override
  Future<void> pause({bool synchronized = true}) async => state.playing = false;
  @override
  Future<void> setSubtitleTrack(
    SubtitleTrack track, {
    bool synchronized = true,
  }) async {}
  @override
  Future<void> setVolume(double volume, {bool synchronized = true}) async {
    volumes.add(volume);
    state.volume = volume;
  }

  @override
  String getProperty(String key) =>
      key == 'aid' ? '2' : tracks.lastOrNull ?? '1';
  @override
  void setProperty(String key, String value) {
    if (key == 'file-local-options/vid') tracks.add(value);
  }

  void fail() => stream.errors.add('Failed to open https://local.invalid');
  @override
  Future<void> dispose() async {
    disposed = true;
    await stream.errors.close();
  }
}

class _Video extends VideoDetailController {
  _Video() {
    heroTag = 'test';
    args = {};
    videoType = VideoType.ugc;
    isFileSource = false;
    isVertical = false.obs;
    aid = 1;
    bvid = 'BV1';
    cid = 1.obs;
    vttSubtitlesIndex.value = 0;
  }
  final result = Completer<LoadingState<PlayUrlModel>>();
  @override
  Future<bool> get videoWifi async => true;
  @override
  Future<LoadingState<PlayUrlModel>> fetchVideoUrl(int quality) =>
      result.future;
  void reply() => result.complete(
    Success(
      PlayUrlModel(quality: 80)
        ..durl = [Durl(url: 'https://local.invalid/video')],
    ),
  );
}

class _Live extends LiveRoomController {
  _Live() : super('test', room: 1) {
    isMainLogin = false;
    currentQn.value = .fromCode(80);
  }
  final result = Completer<LoadingState<RoomPlayInfoData>>();
  @override
  Future<LoadingState<RoomPlayInfoData>> fetchLiveUrl() => result.future;
  void reply() => result.complete(
    Success(
      RoomPlayInfoData.fromJson({
        'live_status': 1,
        'is_portrait': true,
        'playurl_info': {
          'playurl': {
            'stream': [
              {
                'format': [
                  {
                    'codec': [
                      {
                        'current_qn': 80,
                        'accept_qn': [80],
                        'base_url': '/live',
                        'url_info': [
                          {'host': 'https://local.invalid', 'extra': ''},
                        ],
                      },
                    ],
                  },
                ],
              },
            ],
          },
        },
      }),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    wakelockPlusPlatformInstance = _Wake();
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('cache', bytes: Uint8List(0));
    await GStorage.setting.putAll({
      SettingBoxKey.autoPlayEnable: true,
      SettingBoxKey.continuePlayInBackground: false,
      SettingBoxKey.suspendBackgroundVideo: true,
    });
  });
  tearDownAll(Hive.close);
  late _Focus focus;
  late _Player native;
  late PlPlayerController ctr;
  var pip = false;
  void playbackTest(String name, WidgetTesterCallback run) =>
      testWidgets(name, (t) async {
        pip = false;
        final systemWrites = <Object?>[];
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          FlutterVolumeController.methodChannel,
          (call) async {
            systemWrites.add(call.arguments);
            return null;
          },
        );
        native = _Player();
        focus = _Focus();
        audioSessionHandler = AudioSessionHandler(session: focus);
        ctr = PlPlayerController.withPlayer(native, pip: () => pip);
        PlPlayerController.setPlayCallBack(
          ctr.play,
          playOwner: (tag: 'test', type: null),
        );
        try {
          await run(t);
          expect(systemWrites, isEmpty);
        } finally {
          ctr.dispose();
          await focus.events.close();
          audioSessionHandler = null;
        }
      });
  void background() => ctr.didChangeAppLifecycleState(.paused);
  void foreground() => ctr.didChangeAppLifecycleState(.resumed);
  Future<_Video> start() async {
    final video = _Video()..reply();
    await video.queryVideoUrl();
    expect(native.plays, 1);
    return video;
  }

  playbackTest('VOD response waits for foreground and focus, in either order', (
    t,
  ) async {
    final video = _Video();
    final ready = video.queryVideoUrl();
    await t.pump();
    background();
    focus.send(true, .pause);
    video.reply();
    await t.pump();
    foreground();
    await t.pump();
    expect(native.opens, isEmpty);
    focus.send(false, .pause);
    await ready;
    expect(native.plays, 1);
    focus
      ..send(true, .pause)
      ..send(true, .pause);
    background();
    focus.send(false, .pause);
    expect(native.state.playing, isFalse);
    foreground();
    foreground();
    focus.send(false, .pause);
    await t.pump();
    expect(native.plays, 2);
  });

  playbackTest(
    'live response, retry and pause respect background and ownership',
    (t) async {
      final live = _Live();
      final ready = live.queryLiveUrl();
      background();
      live.reply();
      await t.pump();
      expect(native.opens, isEmpty);
      foreground();
      await ready;
      expect(native.plays, 1);
      native
        ..fail()
        ..fail();
      await t.pump(const Duration(seconds: 3));
      expect(native.opens, hasLength(2));
      expect(native.plays, 2);
      native.fail();
      background();
      await t.pump(const Duration(seconds: 4));
      expect(native.opens, hasLength(2));
      await ctr.pause();
      foreground();
      await live.initLiveUrl();
      native.fail();
      await t.pump(const Duration(seconds: 4));
      expect(native.opens, hasLength(3));
      expect(native.plays, 2);
    },
  );

  playbackTest(
    'pause before first response survives reconnect and focus gain',
    (t) async {
      final video = _Video();
      final ready = video.queryVideoUrl();
      await PlPlayerController.pauseIfExists();
      background();
      video.reply();
      foreground();
      await ready;
      expect(native.opens, hasLength(1));
      await ctr.refreshPlayer();
      expect(native.plays, 0);
      await ctr.play();
      focus.send(true, .pause);
      await ctr.pause();
      focus.send(false, .pause);
      native.fail();
      await ctr.refreshPlayer();
      await t.pump(const Duration(seconds: 11));
      expect(native.plays, 1);
      expect(native.state.playing, isFalse);
    },
  );

  playbackTest(
    'switch during native open, then exit with deferred initialization',
    (t) async {
      final video = _Video()..reply();
      final gate = native.opening = Completer<void>();
      final old = video.queryVideoUrl();
      await t.pump();
      expect(native.opens, hasLength(1));
      video.cid.value++;
      video.videoUrl = 'https://local.invalid/next';
      final next = video.playerInit();
      background();
      gate.complete();
      await old;
      await t.pump();
      expect(native.plays, 0);
      foreground();
      await next;
      expect(native.opens.last.uri, endsWith('/next'));
      expect(native.plays, 1);
      background();
      final pending = video.playerInit();
      ctr.dispose();
      await pending;
      foreground();
      await t.pump(const Duration(seconds: 5));
      expect(native.plays, 1);
      expect(native.opens, hasLength(2));
    },
  );

  playbackTest(
    'Android permission, PiP and audio-only transitions own only their track',
    (t) async {
      final video = await start();
      video.audioUrl = 'https://local.invalid/audio';
      await video.playerInit();
      ctr.visible = false;
      background();
      expect(native.state.playing, isFalse);
      ctr.continuePlayInBackground.value = true;
      await t.pump();
      expect(native.plays, 3);
      pip = true;
      background();
      await t.pump(const Duration(seconds: 3));
      expect(native.tracks, isEmpty);
      pip = false;
      background();
      await t.pump(const Duration(seconds: 3));
      expect(native.tracks, ['no']);
      pip = true;
      background();
      expect(native.tracks, ['no', '1']);
      ctr.continuePlayInBackground.value = false;
      await t.pump();
      expect(native.state.playing, isTrue);
      pip = false;
      background();
      expect(native.state.playing, isFalse);
      await ctr.pause();
      foreground();
      ctr.onlyPlayAudio.value = true;
      await video.playerInit(resumeAt: const Duration(seconds: 7));
      expect(native.opens.last.uri, endsWith('/audio'));
      expect(native.opens.last.start, const Duration(seconds: 7));
      expect(native.state.playing, isFalse);
      await t.pump(const Duration(seconds: 3));
      expect(native.tracks, ['no', '1']);
    },
  );

  playbackTest('focus denial and delayed grant never override pause', (
    t,
  ) async {
    focus.grant = false;
    final video = _Video()..reply();
    await video.queryVideoUrl();
    expect(native.plays, 0);
    expect(ctr.wantsPlay, isFalse);
    final grant = focus.pending = Completer<bool>();
    final play = ctr.play();
    await t.pump();
    await ctr.pause();
    grant.complete(true);
    await play;
    expect(native.plays, 0);
    await ctr.play();
    focus.send(true, .unknown);
    await t.pump();
    expect(native.state.playing, isFalse);
    await ctr.play();
    expect(native.plays, 2);
  });

  playbackTest('late native start cannot play in background', (t) async {
    final video = _Video()..reply();
    final gate = native.starting = Completer<void>();
    final ready = video.queryVideoUrl();
    await t.pump();
    expect(native.plays, 1);
    background();
    gate.complete();
    await ready;
    expect(native.state.playing, isFalse);
    foreground();
    await t.pump();
    expect(native.plays, 2);
    expect(native.state.playing, isTrue);
  });

  playbackTest('old live response and focus gain cannot start the next owner', (
    t,
  ) async {
    final live = _Live();
    final ready = live.queryLiveUrl();
    focus.send(true, .pause);
    PlPlayerController.setPlayCallBack(
      ctr.play,
      playOwner: (tag: 'next', type: null),
    );
    live.reply();
    await ready;
    focus.send(false, .pause);
    await t.pump(const Duration(seconds: 4));
    expect(native.opens, isEmpty);
    expect(native.plays, 0);
  });

  playbackTest('duck is player-local, idempotent and follows manual volume', (
    t,
  ) async {
    await start();
    ctr.volume.value = 0.8;
    focus
      ..send(true, .duck)
      ..send(true, .duck);
    expect(native.volumes, [50]);
    expect(ctr.volume.value, 0.8);
    ctr.volume.value = 0.7;
    await ctr.setVolumeCapped(native, 0.6);
    expect(native.state.volume, 30);
    focus
      ..send(false, .duck)
      ..send(false, .duck);
    expect(native.volumes, [50, 30, 60]);
    expect(ctr.volume.value, 0.7);
    expect(ctr.volumeTimer, isNull);
    focus.send(true, .duck);
    await ctr.pause();
    expect(native.state.volume, 60);
  });

  playbackTest('duck ends before replacement, focus pause and disposal', (
    t,
  ) async {
    final video = await start();
    focus.send(true, .duck);
    video.cid.value++;
    await video.playerInit();
    expect(native.volumes, [50, 100]);
    await ctr.setVolumeCapped(native, 0.9);
    focus.send(false, .duck);
    expect(native.state.volume, 90);
    focus
      ..send(true, .duck)
      ..send(true, .pause);
    expect(native.state.volume, 90);
    focus.send(false, .duck);
    expect(native.state.playing, isFalse);
    focus.send(false, .pause);
    await t.pump();
    focus.send(true, .duck);
    expect(native.state.volume, 45);
    ctr.dispose();
    focus.send(false, .duck);
    expect(native.disposed, isTrue);
    expect(native.volumes, [50, 100, 90, 45, 90, 45]);
  });
}
