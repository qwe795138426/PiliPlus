import 'dart:async';
import 'dart:typed_data';

import 'package:PiliPlus/grpc/bilibili/app/listener/v1.pb.dart' as listener;
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/super_chat_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/live/live_dm_info/data.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/data.dart';
import 'package:PiliPlus/models_new/live/live_trace/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/pages/audio/offline_controller.dart';
import 'package:PiliPlus/pages/audio/online_controller.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/services/audio_handler.dart';
import 'package:PiliPlus/services/audio_session.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:audio_service/audio_service.dart' show AudioProcessingState;
import 'package:audio_session/audio_session.dart';
import 'package:dio/dio.dart' as dio;
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter/services.dart' show MethodCall, SystemChannels;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
// Test double for the platform instance exported by wakelock_plus.
// ignore: depend_on_referenced_packages
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

import '../pages/live_room/sc_fixture.dart';

class _CacheEntry extends Fake implements BiliDownloadEntryInfo {
  @override
  String get entryDirPath => '/synthetic-cache';
  @override
  String get typeTag => 'fixture';
  @override
  int get mediaType => 1;
  @override
  bool get audioOnly => false;
}

class _Wake extends WakelockPlusPlatformInterface {
  final calls = <bool>[];
  @override
  Future<void> toggle({required bool enable}) async => calls.add(enable);
}

class _Focus extends Fake implements AudioSession {
  final calls = <bool>[];
  bool grant = true;
  Completer<bool>? pending;
  final events = StreamController<AudioInterruptionEvent>.broadcast(sync: true);
  @override
  Stream<AudioInterruptionEvent> get interruptionEventStream => events.stream;
  final noisy = StreamController<void>.broadcast(sync: true);
  @override
  Stream<void> get becomingNoisyEventStream => noisy.stream;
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
  }) async {
    calls.add(active);
    return active ? (await pending?.future ?? grant) : true;
  }
}

class _Events extends Fake implements PlayerStream {
  // Match media_kit's asynchronous broadcast streams.
  final playback = StreamController<bool>.broadcast();
  final positions = StreamController<Duration>.broadcast();
  final endings = StreamController<bool>.broadcast();
  final stalls = StreamController<bool>.broadcast();
  @override
  Stream<bool> get buffering => stalls.stream;
  @override
  Stream<bool> get playing => playback.stream;
  @override
  Stream<Duration> get position => positions.stream;
  @override
  Stream<bool> get completed => endings.stream;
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
  Completer<void>? pausing;
  Completer<void>? seeking;
  final seeks = <Duration>[];
  @override
  Future<void> seek(Duration duration, {bool synchronized = true}) async {
    seeks.add(duration);
    await seeking?.future;
  }

  @override
  bool disposed = false;
  @override
  void setMediaHeader({
    String? userAgent,
    String? referer,
    Map<String, String>? headers,
  }) {}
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
  Future<void> pause({bool synchronized = true}) async {
    if (pausing case final gate?) await gate.future;
    state.playing = false;
  }

  @override
  Future<void> setSubtitleTrack(
    SubtitleTrack track, {
    bool synchronized = true,
  }) async {}
  @override
  Future<void> setRate(double rate, {bool synchronized = true}) async {
    state.rate = rate;
  }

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
    await Future.wait([
      stream.errors.close(),
      stream.playback.close(),
      stream.positions.close(),
      stream.endings.close(),
      stream.stalls.close(),
    ]);
  }
}

class _Online extends OnlineAudioController {
  final native = _Player();
  final requests = <Completer<LoadingState<listener.PlayURLResp>>>[];
  @override
  Future<Player> createPlayer() async => native;
  @override
  Future<LoadingState<listener.PlayURLResp>> fetchPlayUrl() {
    final request = Completer<LoadingState<listener.PlayURLResp>>();
    requests.add(request);
    return request.future;
  }

  void reply(int index) => requests[index].complete(
    Success(
      listener.PlayURLResp(
        playerInfo: [
          MapEntry(
            Int64.ONE,
            listener.PlayInfo(
              playUrl: listener.PlayURL(
                durl: [
                  listener.ResponseUrl(
                    url: 'https://local.invalid/audio$index',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Audio extends OfflineAudioController {
  final native = _Player();
  @override
  Future<Player> createPlayer() async => native;
  Future<void> load([Future<void>? url]) async {
    beginMedia();
    await url;
    await onOpenMedia('https://local.invalid/audio');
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

class _OfflineLive extends _Live {
  int attempts = 0;
  @override
  Future<void> prefetchDM(bool Function() current) {
    attempts++;
    return Future.error(StateError('no danmaku'));
  }

  @override
  Future<void> getSuperChatMsg(bool Function() current) {
    attempts++;
    return Future.error(StateError('no super chat'));
  }
}

class _Live extends LiveRoomController {
  _Live() : super('test', room: 1) {
    isMainLogin = false;
    currentQn.value = .fromCode(80);
  }
  final traceRequests = <int>[];
  final traceReplies = <Completer<LoadingState<LiveTraceResp>>>[];
  void traceReady() => prepareTrace(
    LiveTraceReq(
      parentAreaId: 1,
      areaId: 2,
      roomId: 1,
      liveBuvid: 'fixture',
      ruid: 3,
    ),
  );
  @override
  Future<LoadingState<LiveTraceResp>> sendTrace(LiveTraceReq request) {
    traceRequests.add(request.seqId);
    final reply = Completer<LoadingState<LiveTraceResp>>();
    traceReplies.add(reply);
    return reply.future;
  }

  void replyTrace(int index, {int interval = 1}) =>
      traceReplies[index].complete(
        Success(
          LiveTraceResp(
            timestamp: 1,
            interval: interval,
            secretKey: '',
            secretRule: const [],
          ),
        ),
      );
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
      SettingBoxKey.pgcSkipType: 1,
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
          await focus.noisy.close();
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

  for (final adaptive in [false, true]) {
    playbackTest(
      'long-press speed respects vibration preference (adaptive=$adaptive)',
      (t) async {
        await start();
        native.stream.playback.add(true);
        await t.pump();
        const normalRate = 1.25;
        await (ctr..enableAutoLongPressSpeed = adaptive).setPlaybackSpeed(
          normalRate,
        );
        final boost = adaptive ? normalRate * 2 : ctr.longPressSpeed;
        final calls = <MethodCall>[];
        final messenger = t.binding.defaultBinaryMessenger
          ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'HapticFeedback.vibrate') calls.add(call);
            return null;
          });
        final originalFeedback = enableFeedback;
        try {
          for (final enabled in [false, true]) {
            enableFeedback = enabled;
            await ctr.setLongPressStatus(true);
            expect(ctr.longPressStatus.value, isTrue);
            expect(native.state.rate, boost);
            await ctr.setLongPressStatus(true);
            await ctr.setLongPressStatus(false);
            expect(ctr.longPressStatus.value, isFalse);
            expect(native.state.rate, normalRate);
            expect(
              calls.map((call) => call.arguments),
              enabled ? ['HapticFeedbackType.lightImpact'] : isEmpty,
            );
          }
        } finally {
          enableFeedback = originalFeedback;
          messenger.setMockMethodCallHandler(SystemChannels.platform, null);
        }
      },
    );
  }

  playbackTest(
    'captured owner restores the original callback through the visibility-aware handoff',
    (t) async {
      var originalCalls = 0;
      PlPlayerController.setPlayCallBack(() {
        originalCalls++;
        return ctr.play();
      }, playOwner: (tag: 'test', type: null));
      await start();
      final restore = PlPlayerController.capturePlayOwnerRestore('test')!;
      final wake = (wakelockPlusPlatformInstance as _Wake).calls..clear();
      native.stream.playback.add(true);
      await t.pump();
      final source = ctr.playbackSource;
      final intent = ctr.playbackIntent;
      PlPlayerController.setPlayCallBack(
        ctr.play,
        playOwner: (tag: 'other', type: null),
      );
      expect(ctr.playbackSource, greaterThan(source));
      expect(ctr.playbackIntent, greaterThan(intent));
      await t.pump();
      expect(native.state.playing, isFalse);
      expect(wake, [true, false]);
      ctr.setRouteVisible(false);
      restore();
      expect(ctr.visible, isTrue);
      expect(wake, [true, false]);
      await PlPlayerController.playIfExists();
      expect(originalCalls, 2);
    },
  );

  for (final scenario in [
    'playing',
    'paused',
    'another route',
    'no cache playback',
    'late cache open',
  ]) {
    playbackTest('download panel return: $scenario', (t) async {
      final video = await start();
      final wake = (wakelockPlusPlatformInstance as _Wake).calls..clear();
      native.stream.playback.add(true);
      await t.pump();
      final nav = GlobalKey<NavigatorState>();
      late BuildContext page;
      await t.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          home: Builder(
            builder: (context) {
              page = context;
              return const Scaffold(body: Text('original video'));
            },
          ),
        ),
      );
      final panel = video.runDownloadPanel(
        page,
        (onBrowseCache) => showModalBottomSheet<void>(
          context: page,
          builder: (context) => TextButton(
            onPressed: () {
              onBrowseCache();
              unawaited(
                Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => const Text('cache browser'),
                  ),
                ),
              );
            },
            child: const Text('open cache browser'),
          ),
        ),
      );
      await t.pumpAndSettle();
      if (scenario == 'paused') await ctr.pause();
      await t.tap(find.text('open cache browser'));
      await t.pumpAndSettle();
      if (scenario == 'no cache playback') {
        final generation = ctr.playbackSource;
        nav.currentState!
          ..pop()
          ..pop();
        await t.pumpAndSettle();
        await panel;
        expect(PlPlayerController.playOwner?.tag, 'test');
        expect(ctr.playbackSource, generation);
        expect(native.opens, hasLength(1));
        expect(wake, [true]);
        return;
      }
      PlPlayerController.setPlayCallBack(
        ctr.play,
        playOwner: (tag: 'cache', type: null),
      );
      final cached = FileSource.fromEntry(_CacheEntry());
      await ctr.setDataSource(cached);
      expect(native.opens.last.uri, contains('synthetic-cache'));
      native.stream.playback.add(true);
      await t.pump();
      expect(wake.last, isTrue);
      final cachePlayCount = native.plays;
      Future<void>? pendingOpen;
      Completer<void>? gate;
      if (scenario == 'late cache open') {
        gate = native.opening = Completer<void>();
        pendingOpen = ctr.setDataSource(cached);
        await t.pump();
      }
      final cacheGeneration = ctr.playbackSource;
      nav.currentState!
          .pop(); // Cache browser; the popup still sits on the video.
      await t.pumpAndSettle();
      if (scenario == 'another route') {
        nav.currentState!.pop();
        unawaited(
          nav.currentState!.push<void>(
            MaterialPageRoute(
              builder: (_) => const Text('newer page'),
            ),
          ),
        );
      } else {
        nav.currentState!
            .pop(); // Download popup; original video is current again.
      }
      await t.pumpAndSettle();
      if (gate != null) {
        expect(PlPlayerController.playOwner?.tag, 'test');
        expect(ctr.playbackSource, greaterThan(cacheGeneration));
        expect(native.plays, cachePlayCount);
        native.opening = null;
        gate.complete();
        await pendingOpen;
      }
      await panel;
      if (scenario == 'another route') {
        expect(PlPlayerController.playOwner?.tag, 'cache');
        expect(ctr.playbackSource, cacheGeneration);
        expect(native.opens.last.uri, contains('synthetic-cache'));
      } else {
        expect(PlPlayerController.playOwner?.tag, 'test');
        expect(ctr.playbackSource, greaterThan(cacheGeneration));
        expect(ctr.visible, isTrue);
        expect(native.opens.last.uri, video.videoUrl);
        expect(
          wake.last,
          isFalse,
        ); // Neither old source nor a paused open holds it.
        final resumes = scenario != 'paused';
        expect(native.plays, cachePlayCount + (resumes ? 1 : 0));
        expect(native.state.playing, resumes);
        if (resumes) {
          native.stream.playback.add(true);
          await t.pump();
          expect(wake.last, isTrue);
        }
      }
    });
  }

  test('last video page clears the media session after background play is disabled', () {
    final handler = VideoPlayerServiceHandler()..enableBackgroundPlay = true;
    addTearDown(() {
      handler
        ..enableBackgroundPlay = true
        ..clear();
    });
    handler
      ..onVideoDetailChange(Part(part: 'first'), 1, '-first')
      ..onVideoDetailChange(Part(part: 'second'), 2, '-second');
    expect(handler.mediaItem.value?.title, 'second');
    handler.onVideoDetailDispose('-second');
    expect(handler.mediaItem.value?.title, 'first');
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.ready,
    );
    handler
      ..enableBackgroundPlay = false
      ..onVideoDetailDispose('-first');
    expect(handler.mediaItem.value, isNull);
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.idle,
    );
  });

  for (final exit in ['pop', 'dispose']) {
    playbackTest('$exit releases native focus once', (t) async {
      await start();
      if (exit == 'pop') {
        ctr.onPopInvokedWithResult(true, null);
      } else {
        ctr.dispose();
      }
      await t.pump();
      expect(focus.calls, [true, false]);
    });
  }

  playbackTest(
    'exit revokes a pending native grant before another activation',
    (
      t,
    ) async {
      final gate = focus.pending = Completer<bool>();
      final video = _Video()..reply();
      final opening = video.queryVideoUrl();
      await t.pump();
      expect(focus.calls, [true]);
      ctr.onPopInvokedWithResult(true, null);
      gate.complete(true);
      await opening;
      await t.pump();
      expect(native.plays, 0);
      expect(focus.calls, [true, false]);
    },
  );

  playbackTest('late start after pop cannot restore playback or focus', (
    t,
  ) async {
    final gate = native.starting = Completer<void>();
    final live = _Live()..reply();
    final opening = live.queryLiveUrl();
    await t.pump();
    expect(native.plays, 1);
    ctr.onPopInvokedWithResult(true, null);
    gate.complete();
    await opening;
    await t.pump();
    expect(native.state.playing, isFalse);
    expect(focus.calls, [true, false]);
  });

  playbackTest('standalone waits for a late live start to be silenced', (
    t,
  ) async {
    final gate = native.starting = Completer<void>();
    final live = _Live()..reply();
    final opening = live.queryLiveUrl();
    await t.pump();
    expect(native.plays, 1);
    final audio = _Audio();
    audioSessionHandler!.owner = audio;
    final load = audio.load();
    await t.pump();
    expect(audio.native.plays, 0);
    gate.complete();
    await opening;
    await load;
    expect(native.state.playing, isFalse);
    expect(audio.native.state.playing, isTrue);
    await audio.native.dispose();
  });

  playbackTest('late video pause and exit cannot abandon standalone focus', (
    t,
  ) async {
    await start();
    final gate = native.pausing = Completer<void>();
    final pause = ctr.pause();
    // Native playback has stopped, but its pause acknowledgement is late.
    native.state.playing = false;
    final audio = _Audio();
    audioSessionHandler!.owner = audio;
    await audio.load();
    expect(audio.native.state.playing, isTrue);
    gate.complete();
    await pause;
    ctr.onPopInvokedWithResult(true, null);
    await t.pump();
    expect(focus.calls.last, isTrue);
    audioSessionHandler!.owner = null;
    await t.pump();
    expect(focus.calls.last, isFalse);
    await audio.native.dispose();
  });

  playbackTest('covered live yields to standalone before audio starts', (
    t,
  ) async {
    final live = _Live()..reply();
    await live.queryLiveUrl();
    expect(native.state.playing, isTrue);
    ctr.setRouteVisible(false);
    final gate = native.pausing = Completer<void>();
    final audio = _Audio();
    audioSessionHandler!.owner = audio;
    final load = audio.load();
    await t.pump();
    expect(audio.native.plays, 0);
    gate.complete();
    await load;
    expect(native.state.playing, isFalse);
    expect(audio.native.state.playing, isTrue);
    await ctr.play();
    expect(native.plays, 1);
    audioSessionHandler!.owner = null;
    foreground();
    await t.pump();
    expect(native.plays, 1);
    await audio.native.dispose();
  });

  playbackTest('live cover and return only restore wake while playing', (
    t,
  ) async {
    final live = _Live()..reply();
    await live.queryLiveUrl();
    native.stream.playback.add(true);
    await t.pump();
    final calls = (wakelockPlusPlatformInstance as _Wake).calls..clear();
    ctr
      ..setRouteVisible(false)
      ..setRouteVisible(true)
      ..setRouteVisible(false);
    await ctr.pause();
    ctr.setRouteVisible(true);
    expect(calls, [false, true, false]);
    expect(native.plays, 1);
  });

  playbackTest(
    'repeat and fast seek respect later pause, background, focus denial and replacement',
    (t) async {
      await start();
      await ctr.play(repeat: true);
      expect(native.seeks.last, Duration.zero);
      expect(native.plays, 2);
      for (final action in ['pause', 'fast', 'background', 'denied', 'owner']) {
        final gate = native.seeking = Completer<void>();
        final request = action == 'fast'
            ? ctr.onForwardBackward(Duration.zero)
            : ctr.play(repeat: true);
        await t.pump();
        switch (action) {
          case 'pause':
          case 'fast':
            await ctr.pause();
          case 'background':
            background();
          case 'denied':
            focus.grant = false;
          case 'owner':
            ctr.invalidateSource();
        }
        final before = native.plays;
        gate.complete();
        await request;
        expect(native.plays, before, reason: action);
        focus.grant = true;
        foreground();
        await t.pump();
      }
    },
  );

  playbackTest(
    'online playIndex rejects stale URL and does not undo a media pause',
    (t) async {
      PlPlayerController.getInstance();
      final audio = _Online()
        ..playlist = List.generate(
          3,
          (i) => listener.DetailItem(
            item: listener.PlayItem(
              itemType: 2,
              oid: Int64(i + 1),
              subId: [Int64(i + 1)],
            ),
          ),
        );
      audioSessionHandler!.owner = audio;
      audio.playIndex(0);
      await audio.onPause();
      audio.reply(0);
      await t.pump();
      expect(audio.native.opens, hasLength(1));
      expect(audio.native.plays, 0);
      await audio.onPlay();
      audio
        ..playIndex(1)
        ..playIndex(2);
      focus.noisy.add(null);
      audio
        ..reply(2)
        ..reply(1);
      await t.pump();
      expect(audio.native.opens, hasLength(2));
      expect(audio.native.opens.last.uri, endsWith('audio2'));
      expect(audio.native.plays, 1);
      expect(audio.native.state.playing, isFalse);
      await audio.onPlay();
      expect(audio.native.plays, 2);
      await audio.native.dispose();
    },
  );

  playbackTest(
    'standalone initial and next URLs open paused after pause, noisy or permanent loss',
    (t) async {
      PlPlayerController.getInstance();
      final audio = _Audio();
      audioSessionHandler!.owner = audio;
      for (final action in ['pause', 'noisy', 'loss']) {
        final gate = Completer<void>();
        final request = audio.load(gate.future);
        final before = audio.native.plays;
        switch (action) {
          case 'pause':
            await audio.onPause();
          case 'noisy':
            focus.noisy.add(null);
          case 'loss':
            focus.send(true, .unknown);
        }
        gate.complete();
        await request;
        expect(audio.native.plays, before);
        expect(audio.native.state.playing, isFalse);
        await audio.onPlay();
        expect(audio.native.plays, before + 1);
      }
      expect(audio.native.opens, hasLength(3));
      await audio.native.dispose();
    },
  );

  playbackTest(
    'standalone late grants and starts cannot override a newer pause or owner',
    (t) async {
      PlPlayerController.getInstance();
      final audio = _Audio();
      audioSessionHandler!.owner = audio;
      final grant = focus.pending = Completer<bool>();
      final load = audio.load();
      await t.pump();
      await audio.onPause();
      grant.complete(true);
      await load;
      expect(audio.native.plays, 0);
      final start = audio.native.starting = Completer<void>();
      final play = audio.onPlay();
      await t.pump();
      await audio.onPause();
      start.complete();
      await play;
      expect(audio.native.state.playing, isFalse);
      final second = focus.pending = Completer<bool>();
      final retry = audio.onPlay();
      await t.pump();
      audioSessionHandler!.owner = null;
      second.complete(true);
      await retry;
      expect(audio.native.plays, 1);
      await audio.native.dispose();
    },
  );

  playbackTest(
    'standalone transient gain belongs to one intent, media and owner',
    (t) async {
      PlPlayerController.getInstance();
      final audio = _Audio();
      audioSessionHandler!.owner = audio;
      await audio.load();
      focus
        ..send(true, .pause)
        ..send(false, .pause);
      await t.pump();
      expect(audio.native.plays, 2);
      for (final action in ['pause', 'media', 'owner']) {
        focus.send(true, .pause);
        switch (action) {
          case 'pause':
            await audio.onPause();
          case 'media':
            await audio.load();
          case 'owner':
            audioSessionHandler!.owner = null;
        }
        final before = audio.native.plays;
        focus.send(false, .pause);
        await t.pump();
        expect(audio.native.plays, before);
        await audio.onPlay();
      }
      await audio.native.dispose();
    },
  );

  playbackTest('iOS unknown end denies audio resume, pause end permits it', (
    t,
  ) async {
    PlPlayerController.getInstance();
    final ios = _Focus();
    final audio = _Audio();
    audioSessionHandler = AudioSessionHandler(session: ios, isIOS: true)
      ..owner = audio;
    await audio.load();
    ios
      ..send(true, .unknown)
      ..send(false, .unknown);
    await t.pump();
    expect(audio.native.plays, 1);
    await audio.onPlay();
    ios
      ..send(true, .unknown)
      ..send(false, .pause);
    await t.pump();
    expect(audio.native.plays, 3);
    await ios.events.close();
    await ios.noisy.close();
    await audio.native.dispose();
  });

  playbackTest(
    'audio duck is local; changing media detaches video position and restores volume',
    (t) async {
      final audio = _Audio();
      audioSessionHandler!.owner = audio;
      final video = _Video()..playedTime = const Duration(seconds: 40);
      audio.videoDetailController = video;
      await audio.load();
      expect(audio.videoDetailController, same(video));
      audio.native.volumes.clear();
      audio.setVolume(0.8);
      focus
        ..send(true, .duck)
        ..send(true, .duck);
      audio.setVolume(0.6);
      focus
        ..send(false, .duck)
        ..send(true, .duck);
      await audio.load();
      expect(audio.native.volumes, [80, 40, 30, 60, 30, 60]);
      expect(audio.videoDetailController, isNull);
      expect(video.playedTime, const Duration(seconds: 40));
      await audio.native.dispose();
    },
  );

  test('mixed audio lists recalculate UGC and skip mode on every track', () {
    final audio = OnlineAudioController();
    for (final type in [2, 1, 2, 1]) {
      audio.itemType = type;
      expect(audio.isUgc, type == 1);
      expect(audio.isBlock, type == 1);
    }
  });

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

  playbackTest('failed live prefetch does not strand or crash a later visit', (
    t,
  ) async {
    final live = _OfflineLive()
      ..dmInfo = LiveDmInfoData(token: '', hostList: []);
    await live.startLiveMsgStream();
    await t.pump();
    expect(live.attempts, 2);
    await live.startLiveMsgStream();
    await t.pump();
    expect(live.attempts, 4);
    live.stopService();
  });

  playbackTest(
    'valid SC expires off screen, deduplicates and prunes on return',
    (t) async {
      final live = _Live()..reply();
      await live.queryLiveUrl();
      final first = scFixture(1);
      final later = scFixture(2)..endTime += 500;
      live
        ..startService(startDM: false)
        ..addSuperChat(first)
        ..addSuperChat(later)
        ..addSuperChat(scFixture(1));
      expect(live.superChatMsg, [later, first]);
      first.endTime = 0;
      await t.pump(const Duration(seconds: 301));
      expect(live.superChatMsg, [later]);
      live.stopService();
      later.endTime = 0;
      await t.pump(const Duration(minutes: 15));
      expect(live.superChatMsg, [later]);
      live.startService(startDM: false);
      expect(live.superChatMsg, isEmpty);
      live.stopService();
    },
  );

  playbackTest('persistent SC is not expired by the room scheduler', (t) async {
    await GStorage.setting.put(
      SettingBoxKey.superChatType,
      SuperChatType.persist.index,
    );
    final live = _Live()..reply();
    await GStorage.setting.delete(SettingBoxKey.superChatType);
    await live.queryLiveUrl();
    final first = scFixture(1)..endTime = 0;
    live
      ..startService(startDM: false)
      ..addSuperChat(first);
    await t.pump(const Duration(minutes: 5));
    expect(live.superChatMsg, [first]);
    live.stopService();
  });

  playbackTest(
    'live heartbeat ignores invalid intervals and restarts cleanly',
    (t) async {
      final live = _Live()..reply();
      await live.queryLiveUrl();
      live
        ..traceReady()
        ..startService(startDM: false)
        ..replyTrace(0, interval: 0);
      await t.pump();
      await t.pump(const Duration(minutes: 5));
      expect(live.traceRequests, [0]);
      live
        ..startService(startDM: false)
        ..replyTrace(1, interval: -5);
      await t.pump();
      await t.pump(const Duration(minutes: 5));
      expect(live.traceRequests, [0, 0]);
      live.stopService();
    },
  );

  playbackTest(
    'trace retries wrapped network responses but not business refusals',
    (t) async {
      final live = _Live()..reply();
      await live.queryLiveUrl();
      live
        ..traceReady()
        ..startService(startDM: false);
      LoadingState<LiveTraceResp> decode(int http, int? code) =>
          LiveHttp.decodeTraceResponse(
            dio.Response(
              requestOptions: dio.RequestOptions(),
              statusCode: http,
              data: {'code': code},
            ),
          );
      expect(decode(429, null), isNot(isA<LiveTraceTransportError>()));
      live.traceReplies.last.complete(decode(-1, null));
      await t.pump();
      await t.pump(const Duration(seconds: 60));
      expect(live.traceRequests, [0, 0]);
      live.traceReplies.last.complete(decode(503, null));
      await t.pump();
      await t.pump(const Duration(seconds: 120));
      expect(live.traceRequests, [0, 0, 0]);
      live.replyTrace(2);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      live.traceReplies.last.complete(decode(200, -1));
      await t.pump();
      await t.pump(const Duration(minutes: 10));
      expect(live.traceRequests, [0, 0, 0, 1]);
      live.stopService();
    },
  );

  playbackTest('live heartbeat backs off transient errors and stops retrying', (
    t,
  ) async {
    final live = _Live()..reply();
    await live.queryLiveUrl();
    live
      ..traceReady()
      ..startService(startDM: false);
    for (final delay in [60, 120]) {
      final before = live.traceRequests.length;
      live.traceReplies.last.completeError(StateError('offline'));
      await t.pump();
      await t.pump(Duration(seconds: delay - 1));
      expect(live.traceRequests.length, before);
      await t.pump(const Duration(seconds: 1));
      expect(live.traceRequests.length, before + 1);
    }
    live.traceReplies.last.completeError(StateError('offline'));
    await t.pump();
    await t.pump(const Duration(minutes: 10));
    expect(live.traceRequests, [0, 0, 0]);
    live.stopService();
  });

  playbackTest(
    'slow live replies schedule one full interval after completion',
    (t) async {
      final live = _Live()..reply();
      await live.queryLiveUrl();
      live
        ..traceReady()
        ..startService(startDM: false);
      await t.pump(const Duration(seconds: 119));
      live
        ..startService(startDM: false)
        ..replyTrace(0, interval: 60);
      await t.pump();
      await t.pump(const Duration(seconds: 59));
      expect(live.traceRequests, [0]);
      await t.pump(const Duration(seconds: 1));
      expect(live.traceRequests, [0, 1]);
      live.stopService();
      live.traceReplies.last.completeError(StateError('closed'));
      await t.pump(const Duration(minutes: 4));
      expect(live.traceRequests, [0, 1]);
    },
  );

  playbackTest(
    'live route stop suppresses late initialization, ticks and stale trace replies',
    (t) async {
      final live = _Live()..reply();
      await live.queryLiveUrl();
      live
        ..startService(startDM: false)
        ..stopService()
        ..traceReady();
      expect(live.traceRequests, isEmpty);
      live
        ..startService(startDM: false)
        ..stopService();
      background();
      await t.pump(const Duration(minutes: 3));
      expect(live.traceRequests, [0]);
      foreground();
      await t.pump();
      live
        ..startService(startDM: false)
        ..startService(startDM: false)
        ..replyTrace(0);
      await t.pump();
      await t.pump(const Duration(seconds: 2));
      expect(live.traceRequests, [0, 0]);
      live.replyTrace(1);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(live.traceRequests, [0, 0, 1]);
      PlPlayerController.setPlayCallBack(
        ctr.play,
        playOwner: (tag: 'next', type: null),
      );
      live.replyTrace(2);
      await t.pump(const Duration(minutes: 1));
      expect(live.traceRequests, [0, 0, 1]);
      live.stopService();
    },
  );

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

  Future<List<bool>> startDualTrack(WidgetTester tester) async {
    final video = await start();
    video.audioUrl = 'https://local.invalid/audio';
    await video.playerInit();
    ctr.continuePlayInBackground.value = true;
    final wake = (wakelockPlusPlatformInstance as _Wake).calls..clear();
    native.stream.playback.add(true);
    await tester.pump();
    expect(wake.last, isTrue);
    return wake;
  }

  playbackTest(
    'lifecycle: hidden playback releases wake and restores its own track',
    (t) async {
      final wake = await startDualTrack(t);
      final plays = native.plays;
      ctr.didChangeAppLifecycleState(.inactive);
      expect(wake, [true]);
      // No page visibility writes: an observer can be absent or notified late.
      ctr.didChangeAppLifecycleState(.hidden);
      expect(wake, [true, false]);
      background();
      await t.pump(const Duration(seconds: 2));
      expect(native.tracks, ['no']);
      await t.pump(const Duration(minutes: 10));
      expect(native.state.playing, isTrue);
      ctr
        ..didChangeAppLifecycleState(.hidden)
        ..didChangeAppLifecycleState(.inactive);
      expect(native.tracks, ['no']);
      foreground();
      foreground();
      await t.pump();
      expect(native.tracks, ['no', '1']);
      expect(wake, [true, false, true]);
      expect(native.plays, plays);
    },
  );

  playbackTest(
    'lifecycle: a covered route stays hidden until both layers return',
    (t) async {
      final wake = await startDualTrack(t);
      ctr.setRouteVisible(false);
      background();
      await t.pump(const Duration(seconds: 3));
      foreground();
      expect(ctr.visible, isFalse);
      expect(wake, [true, false]);
      expect(native.tracks, ['no']);
      background();
      ctr.setRouteVisible(true);
      expect(ctr.visible, isFalse);
      expect(wake.last, isFalse);
      foreground();
      expect(ctr.visible, isTrue);
      expect(native.tracks, ['no', '1']);
      expect(wake, [true, false, true]);
    },
  );

  playbackTest('lifecycle: short hide and PiP never suspend the video track', (
    t,
  ) async {
    final wake = await startDualTrack(t);
    ctr.didChangeAppLifecycleState(.hidden);
    await t.pump(const Duration(milliseconds: 1900));
    foreground();
    await t.pump(const Duration(seconds: 3));
    expect(native.tracks, isEmpty);
    expect(wake, [true, false, true]);
    pip = true;
    background();
    await t.pump(const Duration(seconds: 5));
    expect(native.state.playing, isTrue);
    expect(native.tracks, isEmpty);
    pip = false;
    foreground();
    expect(wake.last, isTrue);
  });

  playbackTest(
    'lifecycle: hide during delayed wake release cannot relight paused video',
    (t) async {
      final wake = await startDualTrack(t);
      await ctr.pause();
      native.stream.playback.add(false);
      await t.pump();
      expect(wake, [true]);
      ctr.didChangeAppLifecycleState(.hidden);
      expect(wake, [true, false]);
      background();
      await t.pump(const Duration(seconds: 4));
      foreground();
      await t.pump();
      expect(wake, [true, false]);
      expect(native.tracks, isEmpty);
      expect(native.state.playing, isFalse);
    },
  );

  playbackTest(
    'lifecycle: detached player stops despite background permission and PiP',
    (t) async {
      final wake = await startDualTrack(t);
      pip = true;
      ctr.didChangeAppLifecycleState(.detached);
      await t.pump();
      expect(native.state.playing, isFalse);
      expect(wake.last, isFalse);
      final plays = native.plays;
      ctr.dispose();
      await t.pump(const Duration(minutes: 1));
      expect(native.plays, plays);
      expect(native.tracks, isEmpty);
      expect(focus.calls.last, isFalse);
    },
  );

  playbackTest(
    'lifecycle: default track policy never drops video or reopens media',
    (t) async {
      final wake = await startDualTrack(t);
      final opens = native.opens.length;
      await GStorage.setting.delete(SettingBoxKey.suspendBackgroundVideo);
      try {
        background();
        await t.pump(const Duration(minutes: 5));
        expect(wake.last, isFalse);
        expect(native.state.playing, isTrue);
        foreground();
        await t.pump();
        expect(wake.last, isTrue);
        expect(native.tracks, isEmpty);
        expect(native.opens, hasLength(opens));
      } finally {
        await GStorage.setting.put(SettingBoxKey.suspendBackgroundVideo, true);
      }
    },
  );

  playbackTest(
    'lifecycle: manual audio-only stays dark across hide and resume',
    (t) async {
      final wake = await startDualTrack(t);
      ctr.onlyPlayAudio.value = true;
      await t.pump();
      expect(wake.last, isFalse);
      wake.clear();
      background();
      await t.pump(const Duration(minutes: 5));
      foreground();
      await t.pump();
      expect(wake, isNot(contains(true)));
      expect(ctr.onlyPlayAudio.value, isTrue);
      expect(native.tracks, isEmpty);
      expect(native.state.playing, isTrue);
    },
  );

  playbackTest(
    'lifecycle: disposal cancels a pending background track change',
    (t) async {
      final wake = await startDualTrack(t);
      background();
      await t.pump(const Duration(seconds: 1));
      expect(wake.last, isFalse);
      ctr.dispose();
      await t.pump(const Duration(minutes: 1));
      expect(native.tracks, isEmpty);
      expect(native.disposed, isTrue);
      expect(focus.calls.last, isFalse);
    },
  );

  playbackTest(
    'covered VOD: nonzero start is not buffered data and retry preserves the target',
    (t) async {
      await t.pumpWidget(
        GetMaterialApp(
          builder: FlutterSmartDialog.init(),
          home: const SizedBox.shrink(),
        ),
      );
      addTearDown(Get.reset);
      final video = await start();
      const resumeAt = Duration(milliseconds: 73350);
      video.playedTime = resumeAt;
      await ctr.pause();
      background();
      foreground();
      await video.playerInit(autoplay: true);
      expect(native.opens.last.start, resumeAt);
      // media_kit reports playing before the first position/buffer arrives.
      expect(native.state.position, Duration.zero);
      expect(native.state.buffer, Duration.zero);
      native.stream.playback.add(true);
      native.stream.stalls.add(true);
      await t.pump();
      native
        ..fail()
        ..fail();
      await t.pump(const Duration(seconds: 3));
      expect(native.opens, hasLength(3));
      expect(native.opens.last.start, resumeAt);
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
    },
  );

  playbackTest(
    'buffering cover return preserves an unconfirmed start but not after seek',
    (t) async {
      const target = Duration(milliseconds: 73350);
      final video = _Video()..reply();
      video.args['progress'] = target.inMilliseconds;
      await video.queryVideoUrl();
      expect(native.opens.single.start, target);
      expect(native.state.position, Duration.zero);
      native.state.buffering = true;
      video.pauseForCover();
      await ctr.pause();
      await video.restoreAfterCover();
      expect(native.opens, hasLength(2));
      expect(native.opens.last.start, target);
      expect(native.state.playing, isFalse);

      await ctr.seekTo(Duration.zero);
      video.pauseForCover();
      await video.restoreAfterCover();
      expect(native.opens, hasLength(3));
      expect(native.opens.last.start ?? Duration.zero, Duration.zero);
    },
  );

  playbackTest(
    'route return reuses a healthy source without overriding pause',
    (t) async {
      final video = await start();
      final generation = ctr.playbackSource;
      video.pauseForCover();
      await t.pump();
      expect(native.state.playing, isFalse);
      expect(ctr.visible, isFalse);
      await video.restoreAfterCover();
      expect(ctr.visible, isTrue);
      expect(native.state.playing, isTrue);
      expect(ctr.playbackSource, generation);
      expect(video.videoState.value, isTrue);
      video.pauseForCover();
      await ctr.pause();
      await video.restoreAfterCover();
      expect(native.state.playing, isFalse);
      expect(native.opens, hasLength(1));
      video.pauseForCover();
      await video.restoreAfterCover();
      expect(native.plays, 2);
    },
  );

  playbackTest(
    'covered route restores only after foreground, never after a later pause',
    (t) async {
      final video = await start();
      video.pauseForCover();
      background();
      await video.restoreAfterCover();
      expect(native.state.playing, isFalse);
      foreground();
      await t.pump();
      expect(native.state.playing, isTrue);
      expect(native.opens, hasLength(1));
      video.pauseForCover();
      background();
      await video.restoreAfterCover();
      await ctr.pause();
      foreground();
      await t.pump();
      expect(native.state.playing, isFalse);
      expect(native.opens, hasLength(1));
    },
  );

  playbackTest(
    'route return rejects a changed URL, buffering or lost ownership',
    (t) async {
      final video = await start();
      video
        ..pauseForCover()
        ..videoUrl = 'https://local.invalid/replaced';
      await video.restoreAfterCover();
      expect(native.opens.last.uri, video.videoUrl);
      video.pauseForCover();
      native.state.buffering = true;
      await video.restoreAfterCover();
      expect(native.opens, hasLength(3));
      video.pauseForCover();
      PlPlayerController.setPlayCallBack(
        ctr.play,
        playOwner: (tag: 'next', type: null),
      );
      await video.restoreAfterCover();
      expect(native.opens, hasLength(3));
    },
  );

  playbackTest(
    'stalled VOD at nonzero buffer edge retries only after progress stops',
    (t) async {
      await t.pumpWidget(
        GetMaterialApp(
          builder: FlutterSmartDialog.init(),
          home: const SizedBox.shrink(),
        ),
      );
      addTearDown(Get.reset);
      await start();
      native.state.position = const Duration(seconds: 61);
      native.state.buffer = const Duration(milliseconds: 62200);
      native.stream.stalls.add(true);
      await t.pump();
      native.fail();
      native.state.position = const Duration(seconds: 62);
      await t.pump(const Duration(seconds: 3));
      expect(native.opens, hasLength(1));
      native.fail();
      await t.pump(const Duration(seconds: 3));
      expect(native.opens, hasLength(2));
      expect(native.opens.last.start, const Duration(seconds: 62));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
    },
  );

  playbackTest('covered VOD: real buffer protects a stream while it stalls', (
    t,
  ) async {
    final video = await start();
    await video.playerInit(
      autoplay: true,
      resumeAt: const Duration(seconds: 73),
    );
    native.state.buffer = const Duration(seconds: 90);
    native.stream.stalls.add(true);
    await t.pump();
    native.fail();
    await t.pump(const Duration(seconds: 4));
    expect(native.opens, hasLength(2));
  });

  playbackTest(
    'covered VOD: manual seek to zero supersedes an unconfirmed start',
    (t) async {
      final video = await start();
      await video.playerInit(
        autoplay: true,
        resumeAt: const Duration(seconds: 73),
      );
      await ctr.seekTo(Duration.zero);
      await ctr.refreshPlayer();
      expect(native.opens.last.start, Duration.zero);
    },
  );

  playbackTest(
    'covered VOD: confirmed progress replaces the requested start across recovery',
    (t) async {
      final video = await start();
      await video.playerInit(
        autoplay: true,
        resumeAt: const Duration(seconds: 73),
      );
      const progress = Duration(milliseconds: 81500);
      ctr.enableHeart = false;
      native.state.position = progress;
      native.stream.positions.add(progress);
      await t.pump();
      await ctr.refreshPlayer();
      expect(native.opens.last.start, progress);
      native.state.position = Duration.zero;
      await ctr.refreshPlayer();
      expect(native.opens.last.start, progress);
      video.cid.value++;
      video.videoUrl = 'https://local.invalid/new';
      await video.playerInit(autoplay: true, resumeAt: Duration.zero);
      await ctr.refreshPlayer();
      expect(native.opens.last.start, Duration.zero);
    },
  );

  playbackTest(
    'covered VOD: recovered buffering, pause or exit cancels error recovery',
    (t) async {
      final video = await start();
      for (final action in ['recovered', 'pause', 'exit']) {
        video.playedTime = const Duration(seconds: 53);
        await video.playerInit(autoplay: true);
        final opens = native.opens.length;
        native.stream.stalls.add(true);
        await t.pump();
        native.fail();
        switch (action) {
          case 'recovered':
            native.stream.stalls.add(false);
          case 'pause':
            await ctr.pause();
          case 'exit':
            ctr.onPopInvokedWithResult(true, null);
        }
        await t.pump();
        await t.pump(const Duration(seconds: 12));
        expect(native.opens, hasLength(opens), reason: action);
      }
      expect(native.state.playing, isFalse);
      expect(PlPlayerController.playOwner, isNull);
    },
  );

  playbackTest(
    'preview retries only on demand with a bounded per-source budget',
    (t) async {
      var calls = 0;
      Request();
      final intercept = dio.InterceptorsWrapper(
        onRequest: (options, handler) {
          calls++;
          handler.resolve(
            dio.Response(
              requestOptions: options,
              statusCode: 200,
              data: {'code': -1},
            ),
          );
        },
      );
      Request.dio.interceptors.insert(0, intercept);
      addTearDown(() => Request.dio.interceptors.remove(intercept));
      final video = await start();
      for (final seconds in [2, 4, 8]) {
        ctr.updatePreviewIndex(5);
        await t.pump(Duration.zero);
        final before = calls;
        expect(ctr.videoShot, isA<Error>());
        await t.pump(Duration(seconds: seconds - 1));
        ctr.updatePreviewIndex(6);
        await t.pump(const Duration(seconds: 1));
        expect(calls, before);
        expect(ctr.videoShot, isNull);
      }
      ctr.updatePreviewIndex(7);
      await t.pump();
      await t.pump(const Duration(minutes: 2));
      ctr.updatePreviewIndex(8);
      await t.pump();
      expect(calls, 4);
      video.cid.value++;
      await video.playerInit();
      ctr.updatePreviewIndex(9);
      await t.pump(Duration.zero);
      expect(calls, 5);
    },
  );

  playbackTest('rapid paused replacement releases the previous wake lock', (
    t,
  ) async {
    final video = await start();
    final wake = (wakelockPlusPlatformInstance as _Wake).calls..clear();
    native.stream.playback.add(true);
    await t.pump();
    expect(wake.last, isTrue);
    await ctr.pause();
    native.stream.playback.add(false);
    await t.pump(const Duration(milliseconds: 100));
    video.cid.value++;
    await video.playerInit(autoplay: false);
    await t.pump(const Duration(seconds: 2));
    expect(native.state.playing, isFalse);
    expect(wake.last, isFalse);
  });

  playbackTest(
    'a status callback can dispose the player during native dispatch',
    (t) async {
      await start();
      var stale = 0;
      ctr
        ..addStatusLister((_) => ctr.dispose())
        ..addStatusLister((_) => stale++);
      native.stream.playback.add(true);
      await t.pump();
      expect(stale, 0);
      expect(native.disposed, isTrue);
      expect(native.stream.playback.hasListener, isFalse);
      expect(native.stream.positions.hasListener, isFalse);
    },
  );

  playbackTest('position listeners may detach or attach during a tick', (
    t,
  ) async {
    await start();
    var existing = 0;
    var added = 0;
    void next(Duration position) => added++;
    void first(Duration position) {
      existing++;
      ctr
        ..removePositionListener(first)
        ..addPositionListener(next);
    }

    ctr.addPositionListener(first);
    native.stream.positions.add(const Duration(milliseconds: 250));
    await t.pump();
    expect([existing, added], [1, 0]);
    native.stream.positions.add(const Duration(milliseconds: 500));
    await t.pump();
    expect([existing, added], [1, 1]);
  });

  playbackTest('completion listeners stop when a new episode takes ownership', (
    t,
  ) async {
    await start();
    ctr.enableHeart = false;
    var stale = 0;
    ctr
      ..addStatusLister((status) {
        if (status == PlayerStatus.completed) ctr.invalidateSource();
      })
      ..addStatusLister((_) => stale++);
    native.stream.endings.add(true);
    await t.pump(const Duration(seconds: 1));
    expect(stale, 0);
  });

  playbackTest(
    '100 blocked open bursts retain only the latest of 800 switches',
    (t) async {
      final video = await start();
      ctr.enableHeart = false;
      for (var i = 0; i < 100; i++) {
        final gate = native.opening = Completer<void>();
        final switching = <Future<void>>[];
        for (var j = 0; j < 8; j++) {
          video.cid.value++;
          video.videoUrl = 'https://local.invalid/$i/$j';
          switching.add(video.playerInit(autoplay: true));
          if (j == 0) await t.pump();
        }
        background();
        gate.complete();
        await t.pump();
        expect(native.plays, i + 1);
        foreground();
        await Future.wait(switching);
        expect(native.opens.last.uri, endsWith('/$i/7'));
        expect(native.plays, i + 2);
        expect(ctr.processing, isFalse);
      }
      expect(native.opens, hasLength(201));
      expect(ctr.cid, 801);
    },
  );

  playbackTest(
    '200 cycles of focus loss and backgrounding never undo user pause',
    (t) async {
      await start();
      ctr.enableHeart = false;
      for (var i = 0; i < 200; i++) {
        final plays = native.plays;
        if (i.isEven) focus.send(true, .pause);
        background();
        if (i.isOdd) focus.send(true, .pause);
        await t.pump();
        if (i % 4 == 0) await ctr.pause();
        if (i.isEven) {
          foreground();
        } else {
          focus.send(false, .pause);
        }
        await t.pump(const Duration(seconds: 30));
        expect(native.state.playing, isFalse);
        if (i.isEven) {
          focus.send(false, .pause);
        } else {
          foreground();
        }
        await t.pump();
        expect(native.state.playing, i % 4 != 0);
        if (i % 4 == 0) await ctr.play();
        expect(native.plays, plays + 1);
      }
      ctr.dispose();
      await t.pump(const Duration(hours: 1));
      expect(native.plays, 201);
      expect(native.stream.errors.hasListener, isFalse);
      expect(focus.calls.last, isFalse);
    },
  );

  playbackTest(
    'pause and switch before native acknowledgement still releases wake',
    (t) async {
      final video = await start();
      final calls = (wakelockPlusPlatformInstance as _Wake).calls..clear();
      native.stream.playback.add(true);
      await t.pump();
      await ctr.pause();
      video.cid.value++;
      await video.playerInit(autoplay: false);
      await t.pump(const Duration(seconds: 1));
      expect(calls, [true, false]);
    },
  );

  playbackTest(
    '100 open and close cycles release every native listener and retry',
    (t) async {
      for (var i = 0; i < 100; i++) {
        if (i != 0) {
          native = _Player();
          ctr = PlPlayerController.withPlayer(native, pip: () => pip);
          PlPlayerController.setPlayCallBack(
            ctr.play,
            playOwner: (tag: 'test', type: null),
          );
        }
        final live = _Live()..reply();
        await live.queryLiveUrl();
        expect(native.stream.errors.hasListener, isTrue);
        native.stream.playback.add(true);
        await t.pump();
        native.fail();
        ctr
          ..dispose()
          ..dispose();
        await t.pump(const Duration(seconds: 6));
        expect(native.disposed, isTrue);
        expect(native.opens, hasLength(1));
        expect(native.stream.playback.hasListener, isFalse);
        expect(native.stream.endings.hasListener, isFalse);
        expect(native.stream.positions.hasListener, isFalse);
        expect(native.stream.errors.hasListener, isFalse);
        expect(PlPlayerController.instance, isNull);
        expect(focus.calls.last, isFalse);
      }
      expect(focus.calls.length, 200);
    },
  );

  playbackTest(
    'a burst of switches only releases the old screen request once',
    (t) async {
      final video = await start();
      final wake = (wakelockPlusPlatformInstance as _Wake).calls..clear();
      native.stream.playback.add(true);
      await t.pump();
      final switches = <Future<void>>[];
      for (var i = 0; i < 50; i++) {
        video.cid.value++;
        switches.add(video.playerInit(autoplay: false));
      }
      await Future.wait(switches);
      expect(wake, [true, false]);
    },
  );

  playbackTest(
    'two hours of simulated position events survive listener churn',
    (t) async {
      await start();
      ctr.enableHeart = false;
      var stable = 0;
      var intermittent = 0;
      void first(Duration _) => stable++;
      void second(Duration _) => intermittent++;
      ctr.addPositionListener(first);
      for (var minute = 0; minute < 120; minute++) {
        if (minute.isEven) {
          ctr
            ..addPositionListener(second)
            ..addPositionListener(second);
        } else {
          ctr.removePositionListener(second);
        }
        for (var tick = 1; tick <= 240; tick++) {
          native.stream.positions.add(
            Duration(milliseconds: minute * 60000 + tick * 250),
          );
        }
        await t.pump(const Duration(minutes: 1));
      }
      expect(stable, 28800);
      expect(intermittent, 14400);
      expect(ctr.position.value, 7200);
      expect(native.plays, 1);
    },
  );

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
