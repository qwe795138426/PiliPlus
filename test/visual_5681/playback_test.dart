import 'dart:async';
import 'dart:ui' as ui;

import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/common/widgets/progress_bar/audio_video_progress_bar.dart';
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    hide TextStyle;
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models_new/member_card_info/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:PiliPlus/pages/live_room/widgets/bottom_control.dart' as live;
import 'package:PiliPlus/pages/live_room/widgets/live_room_layout.dart';
import 'package:PiliPlus/pages/live_room/widgets/room_chrome.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/view.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/video_action_bar.dart';
import 'package:PiliPlus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:PiliPlus/pages/video/widgets/header_control.dart';
import 'package:PiliPlus/pages/video/widgets/player_info.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/video_fit_type.dart';
import 'package:PiliPlus/plugin/pl_player/view/view.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/bottom_control.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/common_btn.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/play_pause_btn.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:fixnum/fixnum.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'support/visual_host.dart';

// The anonymous-account bootstrap is also a local fixture. Any other HTTP
// request is a test failure, never a request to an account or live service.
class _LocalHttp implements dio.HttpClientAdapter {
  final unexpected = <String>[];
  @override
  Future<dio.ResponseBody> fetch(
    dio.RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    if (options.path == '/x/frontend/finger/spi') {
      return dio.ResponseBody.fromString(
        '{"code":0,"data":{"b_3":"visual-fixture","b_4":"visual-fixture"}}',
        200,
        headers: {
          dio.Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    unexpected.add(options.path);
    throw StateError('Unexpected visual HTTP: ${options.path}');
  }

  @override
  void close({bool force = false}) {}
}

// Deliberate media substitute: no native texture, network, audio or decoder is
// started. Production control/intro/comment/room widgets use these local inputs.
class _Events extends Fake implements PlayerStream {
  final playingEvents = StreamController<bool>.broadcast(sync: true);
  @override
  Stream<bool> get playing => playingEvents.stream;
}

class _Media extends Fake implements Player {
  @override
  final state = PlayerState();
  @override
  final _Events stream = _Events();
}

class _Controls extends Fake implements PlPlayerController {
  final media = _Media();
  final calls = <String>[];
  @override
  Player get videoPlayerController => media;
  @override
  final isFullScreen = false.obs;
  @override
  final isSeeking = false.obs;
  @override
  final showControls = true.obs;
  @override
  final position = 83.obs;
  @override
  final duration = 488.obs;
  @override
  final buffered = 160.obs;
  @override
  final seekPosition = 0.obs;
  @override
  int get progress => position.value;
  @override
  double? hoverDx;
  @override
  bool get isFileSource => false;
  @override
  bool get showSeekPreview => false;
  @override
  bool get showViewPoints => false;
  @override
  bool get showDmChart => false;
  @override
  bool get isAnim => false;
  @override
  bool get isDesktopPip => false;
  @override
  bool get enableSponsorBlock => false;
  @override
  bool get horizontalSeasonPanel => false;
  @override
  bool get tempPlayerConf => true;
  @override
  bool get darkVideoPage => false;
  @override
  final videoFit = VideoFitType.values.first.obs;
  @override
  final enableShowLiveDanmaku = true.obs;
  @override
  final enableShowDanmaku = true.obs;
  @override
  final controlsLock = false.obs;
  @override
  final isAlwaysOnTop = false.obs;
  @override
  bool get showFSActionItem => false;
  @override
  void onPopInvokedWithResult(bool didPop, Object? result) => calls.add('back');
  final speed = 1.0.obs;
  @override
  double get playbackSpeed => speed.value;
  @override
  List<double> get speedList => [1, 1.5, 2];
  @override
  Future<void> setPlaybackSpeed(double value) async {
    speed.value = value;
    calls.add('speed:$value');
  }

  @override
  Future<void> onDoubleTapCenter() async {
    media.state.playing = !media.state.playing;
    media.stream.playingEvents.add(media.state.playing);
    calls.add('play:${media.state.playing}');
  }

  @override
  void onSeekStart(int seconds) {
    isSeeking.value = true;
    calls.add('seek-start');
  }

  @override
  void onSeekEnd() {
    isSeeking.value = false;
    calls.add('seek-end');
  }

  @override
  Future<void> seekTo(Duration value) async =>
      calls.add('seek:${value.inSeconds}');
  @override
  Future<void> triggerFullScreen({
    bool status = true,
    bool inAppFullScreen = false,
    DeviceOrientation? orientation,
    bool isManualFS = true,
  }) async {
    calls.add('fullscreen');
    isFullScreen.value = status;
  }

  @override
  void toggleVideoFit(VideoFitType value) {
    videoFit.value = value;
    calls.add('fit:${value.name}');
  }
}

class _Video extends GetxController implements VideoDetailController {
  _Video(this.plPlayerController);
  @override
  final _Controls plPlayerController;
  @override
  String get heroTag => 'visual-playback';
  @override
  int get aid => 42;
  @override
  String get bvid => 'BV1fixture01';
  @override
  final cid = 1.obs;
  @override
  bool get isUgc => true;
  @override
  bool get isFileSource => false;
  @override
  bool get isPlayAll => false;
  @override
  bool get showBlockControls => false;
  @override
  final showDmTrendChart = false.obs;
  @override
  final videoLabel = ''.obs;
  @override
  final languages = Rxn<List<Never>>();
  @override
  final subtitles = <Never>[].obs;
  @override
  final currentVideoQa = Rxn<VideoQuality>();
  @override
  bool get horizontalScreen => false;
  @override
  VoidCallback? onShowSettingSheet;
  @override
  late AnimationController toolbarAnimCtr;
  @override
  void toAudioPage() => plPlayerController.calls.add('audio');
  @override
  Future<void> onCast() async => plPlayerController.calls.add('cast');
  @override
  Future<void> showShootDanmakuSheet() async =>
      plPlayerController.calls.add('send-danmaku');
  @override
  void onBlock(BuildContext context) =>
      plPlayerController.calls.add('sponsor-submit');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Intro extends UgcIntroController {
  _Intro() {
    heroTag = 'visual-playback';
    expand = false.obs;
    hasLater = false.obs;
    videoDetail.value = VideoDetailData.fromJson({
      'aid': 42,
      'bvid': 'BV1fixture01',
      'cid': 1,
      'videos': 2,
      'title': '沿着城市的水岸，发现日常里的另一种风景',
      'pubdate': visualTimestamp,
      'owner': {'mid': 42, 'name': '水岸观察室', 'face': visualImage(1)},
      'desc_v2': [
        {'type': 1, 'raw_text': '从清晨出发，记录步行可以抵达的风景。慢下来，看见生活的细节。'},
      ],
      'stat': {
        'view': 125600,
        'danmaku': 862,
        'like': 8530,
        'coin': 630,
        'favorite': 2100,
        'share': 128,
      },
      'pages': [
        {'cid': 1, 'page': 1, 'part': '清晨 · 沿河出发', 'duration': 488},
        {'cid': 2, 'page': 2, 'part': '午后 · 穿过小巷', 'duration': 360},
      ],
    });
    userStat.value = MemberCardInfoData.fromJson({
      'card': {'mid': '42', 'name': '水岸观察室', 'face': visualImage(1)},
      'follower': 12400,
      'archive_count': 28,
    });
  }
  final calls = <String>[];
  // The real initializer starts HTTP and an online poller; fixtures must stay offline.
  @override
  // ignore: must_call_super
  void onInit() {}
  @override
  void onReady() {}
  @override
  bool nextPlay({bool skipPart = false}) {
    calls.add('next');
    return true;
  }

  @override
  bool prevPlay({bool skipPart = false}) {
    calls.add('previous');
    return true;
  }

  @override
  Future<bool> onChangeEpisode(
    BaseEpisodeItem episode, {
    bool isStein = false,
  }) async {
    calls.add('episode:${episode.cid}');
    return true;
  }

  @override
  Future<void> actionLikeVideo() async {
    hasLike.toggle();
    calls.add('like');
  }
}

class _Room extends Fake implements LiveRoomController {
  @override
  final currentQn = Rxn<LiveQuality>(LiveQuality.fromCode(80));
  @override
  List<LiveQuality> get acceptQnList => [
    LiveQuality.fromCode(80),
    LiveQuality.fromCode(150),
  ];
  @override
  Future<void> changeQn(LiveQuality quality) async {
    currentQn.value = quality;
  }
}

ReplyInfo _reply({int id = 1, String? message}) => ReplyInfo(
  id: Int64(id),
  mid: Int64(42 + id),
  oid: Int64(42),
  type: Int64.ONE,
  ctime: Int64(visualTimestamp),
  like: Int64(128),
  member: Member(mid: Int64(42 + id), name: '沿途的读者', face: visualImage(2)),
  memberV2: MemberV2(
    basic: MemberV2_Basic(name: '沿途的读者', face: visualImage(2), level: Int64(4)),
  ),
  content: Content(message: message ?? '画面和讲解都很舒服，尤其喜欢清晨水面上的倒影。期待下一次的城市漫步。'),
  replyControl: ReplyControl(location: '上海'),
  count: Int64(2),
  replies: [
    ReplyInfo(
      id: Int64(11),
      mid: Int64(44),
      member: Member(name: '水岸观察室'),
      content: Content(message: '谢谢你，我们下次见。'),
    ),
  ],
);

const _diagnostics = PlayerInfo(
  diagnostics: PlayerDiagnostics(
    hwdec: 'mediacodec',
    vo: 'gpu',
    decoderDrops: 0,
    outputDrops: 0,
    fps: 29.97,
  ),
  resolution: '1920 × 1080',
  advanced: [
    ('解码丢帧', '0'),
    ('输出丢帧', '0'),
    ('视频输出', 'gpu'),
    ('AudioTrack', 'AAC · 48 kHz'),
    ('播放速度', '1.0'),
  ],
);

class _Playback extends StatefulWidget {
  const _Playback(this.controls, this.video, this.intro, {this.details = true});
  final _Controls controls;
  final _Video video;
  final _Intro intro;
  final bool details;
  @override
  State<_Playback> createState() => _PlaybackState();
}

class _PlaybackState extends State<_Playback>
    with SingleTickerProviderStateMixin {
  late final animation = AnimationController(vsync: this, value: 1);
  @override
  void initState() {
    super.initState();
    widget.video.toolbarAnimCtr = animation;
  }

  @override
  void dispose() {
    animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Material(
              color: const Color(0xFF101518),
              child: Column(
                children: [
                  HeaderControl(
                    controller: widget.controls,
                    videoDetailCtr: widget.video,
                    heroTag: 'visual-playback',
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 30),
                    child: Text(
                      '本地媒体占位 · 不含真实解码',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ),
                  BottomControl(
                    isFullScreen: false,
                    toolbarAnimCtr: animation,
                    controller: widget.controls,
                    videoDetailController: widget.video,
                    buildBottomControl: () => VideoBottomControls(
                      plPlayerController: widget.controls,
                      videoDetailController: widget.video,
                      introController: widget.intro,
                      showEpisodes: ({required type, episodeType}) =>
                          widget.controls.calls.add('episodes'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (widget.details) ...[
            UgcIntroPanel(
              expandable: true,
              heroTag: 'visual-playback',
              isPortrait: true,
              showAiBottomSheet: () {},
              showEpisodes: ({required type, episodeType}) =>
                  widget.controls.calls.add('episodes'),
              onShowMemberPage: (_) {},
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                child: Text(
                  '评论',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: ReplyItemGrpc(
                replyItem: _reply(),
                replyLevel: 1,
                onReply: (_) => widget.controls.calls.add('reply'),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

Future<(_Controls, _Video, _Intro)> _fixtures() async {
  await GStorage.setting.putAll({
    SettingBoxKey.enableAi: false,
    SettingBoxKey.enableOnlineTotal: false,
  });
  final controls = _Controls();
  final video = _Video(controls);
  Get.put<VideoDetailController>(video, tag: 'visual-playback');
  final intro = _Intro();
  Get.put<UgcIntroController>(intro, tag: 'visual-playback');
  addTearDown(controls.media.stream.playingEvents.close);
  return (controls, video, intro);
}

// Read the actual local Material (not a model of its colors). These frames
// use one device pixel per dp and the 44dp target is the entire boundary.
// ComBtn exposes its label via Semantics, not RawTooltip.semanticsTooltip.
// Flutter's byTooltip only recognizes the SDK Material Tooltip in that case.
Finder _controlTooltip(String label) => find.byWidgetPredicate(
  (widget) =>
      widget is Tooltip &&
      widget.message == label &&
      widget.excludeFromSemantics == true,
  description: 'material_ui control tooltip "$label"',
);

Future<Uint8List> _inkFrame(WidgetTester t, Finder boundary) async {
  final box = t.renderObject<RenderRepaintBoundary>(boundary);
  expect(box.size, const Size.square(44));
  final pixels = await t.runAsync(() async {
    final image = await box.toImage();
    try {
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
    } finally {
      image.dispose();
    }
  });
  return pixels!;
}

void _expectVisibleInk(Uint8List idle, Uint8List pressed) {
  // Exclude the entire 24dp icon. Require a visible state layer, not just
  // changed antialiasing at the edge of a glyph or the presence of InkWell.
  var changed = 0;
  for (var y = 0; y < 44; y++) {
    for (var x = 0; x < 44; x++) {
      if (x >= 10 && x < 34 && y >= 10 && y < 34) continue;
      final offset = (44 * y + x) * 4;
      for (var c = offset; c < offset + 3; c++) {
        if ((idle[c] - pressed[c]).abs() >= 12) {
          changed++;
          break;
        }
      }
    }
  }
  expect(changed, greaterThan((44 * 44 - 24 * 24) ~/ 4));
}

void main() {
  registerVisualFixtures();
  final http = _LocalHttp();
  setUp(() {
    Request();
    Request.dio.httpClientAdapter = http;
    http.unexpected.clear();
  });
  tearDown(() => expect(http.unexpected, isEmpty));

  for (final mode in [
    (
      name: 'light',
      brightness: Brightness.light,
      black: false,
      size: const Size(390, 844),
      scale: 1.0,
    ),
    (
      name: 'dark',
      brightness: Brightness.dark,
      black: false,
      size: const Size(390, 844),
      scale: 1.0,
    ),
    (
      name: 'oled-large',
      brightness: Brightness.dark,
      black: true,
      size: const Size(320, 900),
      scale: 1.6,
    ),
    (
      name: 'tablet',
      brightness: Brightness.light,
      black: false,
      size: const Size(1024, 768),
      scale: 1.0,
    ),
  ]) {
    testWidgets('real playback introduction ${mode.name}', (tester) async {
      final (controls, video, intro) = await _fixtures();
      await pumpVisual(
        tester,
        home: _Playback(controls, video, intro),
        brightness: mode.brightness,
        pureBlack: mode.black,
        size: mode.size,
        textScale: mode.scale,
        reducedMotion: true,
      );
      await saveVisual(tester, 'playback-${mode.name}');
      expect(find.byType(VideoBottomControls), findsOneWidget);
      expect(find.byType(UgcIntroPanel), findsOneWidget);
      final actions = find.descendant(
        of: find.byType(VideoActionBar),
        matching: find.byType(InkWell),
      );
      expect(actions.evaluate().length, greaterThanOrEqualTo(6));
      final rows = actions
          .evaluate()
          .map(
            (element) => (element.renderObject! as RenderBox)
                .localToGlobal(Offset.zero)
                .dy
                .round(),
          )
          .toSet();
      expect(rows, hasLength(1));
      expect(find.text('视频选集 '), findsOneWidget);
      await tester.tap(
        find.text('沿着城市的水岸，发现日常里的另一种风景', findRichText: true).last,
      );
      await tester.pump();
      expect(intro.expand.value, isTrue);
      expectVisualLayout(tester);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final (width, scale) in [(320, 1.6), (390, 1.3), (520, 1.0)]) {
    for (final mode in ['light', 'dark', 'oled']) {
      final tag = 'playback-ink-$mode-$width';
      testWidgets('$tag: visible press and distinct accessible actions', (
        t,
      ) async {
        final calls = <String>[];
        const capture = ValueKey('local-ink');
        const secondary = CustomSemanticsAction(label: '应用内全屏');
        await pumpVisual(
          t,
          size: Size(width.toDouble(), 680),
          brightness: mode == 'light' ? Brightness.light : Brightness.dark,
          pureBlack: mode == 'oled',
          textScale: scale,
          home: Scaffold(
            backgroundColor: mode == 'oled'
                ? Colors.black
                : const Color(0xff101416),
            body: Center(
              child: RepaintBoundary(
                key: capture,
                child: ComBtn(
                  width: 32,
                  height: 32,
                  tooltip: '播放',
                  icon: const Icon(
                    Icons.play_arrow,
                    color: Colors.white,
                    size: 24,
                  ),
                  onTap: () => calls.add('tap'),
                  onLongPress: () => calls.add('hold'),
                  secondaryActionLabel: secondary.label,
                  onSecondaryTap: () => calls.add('secondary'),
                ),
              ),
            ),
          ),
        );
        final button = find.byType(ComBtn);
        final box = t.getRect(button);
        expect(box.size, const Size.square(44));
        expect(_controlTooltip('播放'), findsOneWidget);
        expect(
          find.descendant(of: button, matching: find.byType(InkWell)),
          findsOneWidget,
        );
        final node = find.semantics.byLabel('播放');
        expect(
          node.evaluate().single,
          containsSemantics(
            isButton: true,
            isEnabled: true,
            hasTapAction: true,
            hasLongPressAction: true,
            customActions: const [secondary],
          ),
        );

        final frame = find.byKey(capture);
        await saveVisual(t, '$tag-idle');
        final idle = await _inkFrame(t, frame);
        final press = await t.startGesture(box.topLeft + const Offset(5, 5));
        // Cross the tap deadline and start the ticker *before* saveVisual's
        // 250ms frame. The pointer is still down and below the hold deadline.
        await t.pump(const Duration(milliseconds: 120));
        await saveVisual(
          t,
          mode == 'oled' && width == 320 ? 'playback-pressed' : '$tag-pressed',
        );
        _expectVisibleInk(idle, await _inkFrame(t, frame));
        expect(calls, isEmpty);
        await press.up();
        await t.pumpAndSettle();
        expect(await _inkFrame(t, frame), orderedEquals(idle));

        await t.longPress(button);
        await t.pumpAndSettle();
        final mouse = await t.startGesture(
          box.center,
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await mouse.up();
        await t.pumpAndSettle();
        expect(calls, ['tap', 'hold', 'secondary']);
        calls.clear();
        t.semantics.tap(node);
        await t.pumpAndSettle();
        t.semantics.longPress(node);
        await t.pumpAndSettle();
        t.semantics.customAction(node, secondary);
        await t.pumpAndSettle();
        expect(calls, ['tap', 'hold', 'secondary']);
        expectVisualLayout(t);
      });
    }
  }

  testWidgets('production controls seek, play, speed, episodes and return', (
    tester,
  ) async {
    final (controls, video, intro) = await _fixtures();
    await pumpVisual(
      tester,
      home: _Playback(controls, video, intro, details: false),
      size: const Size(320, 780),
      textScale: 1.6,
      reducedMotion: true,
    );
    await tester.tap(find.byType(PlayOrPauseButton));
    await tester.pump();
    expect(controls.calls, contains('play:true'));
    expect(
      tester
          .state<PlayOrPauseButtonState>(find.byType(PlayOrPauseButton))
          .controller
          .duration,
      Duration.zero,
    );
    await tester.tap(_controlTooltip('下一集'));
    expect(intro.calls, contains('next'));
    await tester.tap(_controlTooltip('选集'));
    expect(controls.calls, contains('episodes'));
    await tester.tap(find.byTooltip('倍速'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.5X'));
    await tester.pumpAndSettle();
    expect(controls.calls, contains('speed:1.5'));
    final bar = find.byType(ProgressBar);
    final start = tester.getCenter(bar);
    await tester.dragFrom(start, const Offset(55, 0));
    await tester.pump();
    expect(controls.calls, contains('seek-start'));
    expect(controls.calls, contains('seek-end'));
    expect(controls.calls.where((e) => e.startsWith('seek:')), isNotEmpty);
    for (final element in find.byType(ComBtn).evaluate()) {
      final box = element.renderObject! as RenderBox;
      expect(box.size.width, greaterThanOrEqualTo(44));
      expect(box.size.height, greaterThanOrEqualTo(44));
    }
    await tester.tap(find.byTooltip('返回'));
    expect(controls.calls, contains('back'));
    await tester.tap(find.byTooltip('听音频'));
    expect(controls.calls, contains('audio'));
    await tester.tap(find.byTooltip('提交片段'));
    expect(controls.calls, contains('sponsor-submit'));
    await tester.tap(find.byTooltip('发弹幕'));
    expect(controls.calls, contains('send-danmaku'));
    await tester.tap(find.byTooltip('关闭弹幕'));
    await tester.pump();
    expect(controls.enableShowDanmaku.value, isFalse);
    expectVisualLayout(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('production diagnostics at narrow large text', (tester) async {
    await pumpVisual(
      tester,
      size: const Size(320, 780),
      textScale: 1.6,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () =>
                  showPlayerInfoDialog(context, info: _diagnostics),
              child: const Text('播放信息'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('播放信息'));
    await tester.pumpAndSettle();
    expect(find.textContaining('硬件解码', findRichText: true), findsOneWidget);
    await tester.tap(find.text('技术参数'));
    await tester.pumpAndSettle();
    expect(find.text('AudioTrack'), findsOneWidget);
    await saveVisual(tester, 'playback-diagnostics-large');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expectVisualLayout(tester);
  });

  testWidgets('real comments reply, fold, long press menu and back', (
    tester,
  ) async {
    var replies = 0;
    var folds = 0;
    await pumpVisual(
      tester,
      size: const Size(320, 900),
      textScale: 1.6,
      reducedMotion: true,
      home: Scaffold(
        appBar: AppBar(title: const Text('评论与回复')),
        body: ListView(
          children: [
            ReplyItemGrpc(
              replyItem: _reply(),
              replyLevel: 1,
              onReply: (_) => replies++,
              toggleCollapse: () => folds++,
            ),
            ReplyFilterPlaceholder(
              message: '疑似 AI 机器人评论已折叠',
              detail: '75 分 · 点击查看原评论',
              child: ReplyItemGrpc(
                replyItem: _reply(id: 2, message: '展开后仍可回复和查看详情。'),
                replyLevel: 2,
              ),
            ),
          ],
        ),
      ),
    );
    await saveVisual(tester, 'playback-comments-large');
    await tester.tap(find.text('回复').first);
    expect(replies, 1);
    await tester.tap(find.text('折叠'));
    expect(folds, 1);
    await tester.ensureVisible(find.text('展开评论'));
    await tester.tap(find.text('展开评论'));
    await tester.pump();
    expect(find.text('展开评论'), findsNothing);
    await tester.scrollUntilVisible(
      find.textContaining('画面和讲解', findRichText: true),
      -300,
    );
    await tester.longPress(find.textContaining('画面和讲解', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('复制全部'), findsOneWidget);
    await saveVisual(tester, 'playback-comment-menu');
    Get.back();
    await tester.pumpAndSettle();
    expect(find.text('复制全部'), findsNothing);
    expectVisualLayout(tester);
  });

  for (final size in [const Size(390, 844), const Size(1024, 768)]) {
    testWidgets('live production layout, chrome and quality ${size.width}', (
      tester,
    ) async {
      final controls = _Controls();
      final room = _Room();
      addTearDown(controls.media.stream.playingEvents.close);
      var sent = 0;
      var emotes = 0;
      var likes = 0;
      await pumpVisual(
        tester,
        size: size,
        brightness: Brightness.dark,
        pureBlack: true,
        reducedMotion: true,
        home: Scaffold(
          body: Builder(
            builder: (context) => LiveRoomLayout(
              padding: EdgeInsets.zero,
              isVertical: false,
              isPortrait: size.height > size.width,
              isFullScreen: false,
              background: ColoredBox(
                color: Theme.of(context).colorScheme.surface,
              ),
              appBar: AppBar(
                toolbarHeight: LiveRoomIdentity.height(context),
                title: LiveRoomIdentity(
                  avatar: NetworkImgLayer(
                    src: visualImage(3),
                    type: .avatar,
                    width: 36,
                    height: 36,
                  ),
                  name: '城市漫步直播间',
                  title: '一起看见今天的风景',
                  onTap: () {},
                  statistics: const [Text('高能观众 128'), Text('开播 01:28')],
                ),
              ),
              player: Material(
                color: const Color(0xFF101518),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    const Expanded(
                      child: Center(
                        child: Text(
                          '本地媒体占位 · 不含真实解码',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ),
                    ),
                    live.BottomControl(
                      plPlayerController: controls,
                      liveRoomCtr: room,
                      onRefresh: () => controls.calls.add('refresh'),
                    ),
                  ],
                ),
              ),
              chat: ListView(
                children: [
                  for (var i = 0; i < 5; i++)
                    LiveChatMessage(
                      overVideo: false,
                      spans: [
                        TextSpan(
                          text: '沿途的读者${i + 1}：',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        const TextSpan(text: '今天的光线真好，继续沿着河岸走走吧。'),
                      ],
                    ),
                ],
              ),
              input: LiveRoomComposer(
                onSend: () => sent++,
                onEmote: () => emotes++,
                danmaku: IconButton(
                  tooltip: '弹幕',
                  onPressed: () {},
                  icon: const Icon(Icons.subtitles_outlined),
                ),
                like: IconButton(
                  tooltip: '点赞',
                  onPressed: () => likes++,
                  icon: const Icon(Icons.thumb_up_outlined),
                ),
              ),
            ),
          ),
        ),
      );
      await saveVisual(
        tester,
        size.width > 600 ? 'playback-live-tablet' : 'playback-live-oled',
      );
      await tester.tap(find.text('发送弹幕'));
      await tester.tap(find.byTooltip('表情'));
      await tester.tap(find.byTooltip('点赞'));
      expect((sent, emotes, likes), (1, 1, 1));
      await tester.tap(_controlTooltip('刷新'));
      expect(controls.calls, contains('refresh'));
      await tester.tap(find.byTooltip('画质'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(LiveQuality.fromCode(150).desc));
      await tester.pumpAndSettle();
      expect(room.currentQn.value, LiveQuality.fromCode(150));
      await tester.tap(_controlTooltip('关闭弹幕'));
      await tester.pump();
      expect(controls.enableShowLiveDanmaku.value, isFalse);
      expectVisualLayout(tester);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
