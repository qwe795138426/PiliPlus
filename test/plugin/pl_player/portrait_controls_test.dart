import 'dart:async';

import 'package:PiliPlus/common/widgets/progress_bar/audio_video_progress_bar.dart';
import 'package:PiliPlus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_play_info/subtitle.dart'
    as bili;
import 'package:PiliPlus/pages/common/common_intro_controller.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/bottom_progress_behavior.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:PiliPlus/plugin/pl_player/models/video_fit_type.dart';
import 'package:PiliPlus/plugin/pl_player/preview_cache.dart';
import 'package:PiliPlus/plugin/pl_player/view/view.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/app_bar_ani.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/common_btn.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/play_pause_btn.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/simple_video_texture.dart';
import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart' hide SimpleVideo;

import '../../visual_5681/support/visual_host.dart';

const _caption = '字幕测试：保留内容\nSubtitle: two lines';
const _frame = ValueKey('portrait-video-frame');
// Allows the SAME real-widget fixture to be run against clean 5798 sources.
const _baseline = bool.fromEnvironment('PORTRAIT_5798_BASELINE');

class _Streams extends Fake implements PlayerStream {
  final playback = StreamController<bool>.broadcast(sync: true);
  @override
  Stream<bool> get playing => playback.stream;
  @override
  Stream<(int, int)> get size => const Stream.empty();
  @override
  Stream<Subtitle> get subtitle => const Stream.empty();
}

class _Media extends Fake implements Player {
  @override
  final state = PlayerState(
    subtitle: const Subtitle.raw('字幕测试：保留内容', 'Subtitle: two lines'),
  );
  @override
  final _Streams stream = _Streams();
}

class _VideoTexture extends Fake implements VideoController {
  @override
  final _Media player = _Media();
  @override
  final id = ValueNotifier<int?>(null);
  @override
  final rect = ValueNotifier<Rect?>(null);
}

class _Controls extends Fake implements PlPlayerController {
  final calls = <String>[];
  @override
  final _VideoTexture videoController = _VideoTexture();
  @override
  Player get videoPlayerController => videoController.player;
  @override
  final previewCache = PreviewCache();
  @override
  final isFullScreen = false.obs;
  @override
  final showControls = false.obs;
  @override
  final controlsLock = false.obs;
  @override
  final position = 83.obs;
  @override
  final buffered = 174.obs;
  @override
  final duration = 3661.obs;
  @override
  final seekPosition = 0.obs;
  @override
  int get progress => position.value;
  @override
  double? hoverDx;
  @override
  final longPressStatus = false.obs;
  @override
  final volumeIndicator = false.obs;
  @override
  final isSeeking = false.obs;
  @override
  final dataStatus = DataStatus.loaded.obs;
  @override
  final isBuffering = false.obs;
  @override
  final mountSeekBackwardButton = false.obs;
  @override
  final mountSeekForwardButton = false.obs;
  @override
  final flipX = false.obs;
  @override
  final flipY = false.obs;
  @override
  final videoFit = VideoFitType.values.first.obs;
  @override
  final progressType = BtmProgressBehavior.alwaysShow;
  @override
  bool get isLive => false;
  @override
  bool get isDesktopPip => false;
  @override
  bool get isFileSource => false;
  @override
  bool get horizontalScreen => false;
  @override
  bool get removeSafeArea => true;
  @override
  bool get enableTapDm => false;
  @override
  bool get enableTwoFingerDoubleTapDm => false;
  @override
  bool get enableAutoLongPressSpeed => false;
  final _holdSpeed = 2.0.obs;
  @override
  double get longPressSpeed => _holdSpeed.value;
  @override
  bool get showSeekPreview => false;
  @override
  bool get showViewPoints => true;
  @override
  bool get showDmChart => true;
  @override
  bool get isAnim => false;
  @override
  bool get showFsLockBtn => false;
  @override
  bool get showFsScreenshotBtn => false;
  @override
  bool get oledFullScreen => false;
  @override
  bool get enableScrollVolume => false;
  @override
  bool get enableShrinkVideoSize => false;
  @override
  bool get enableDragSubtitle => true;
  @override
  set controls(bool value) => showControls.value = value;
  @override
  int subtitlePaddingB = 12;
  // 5798 temporarily assigned this property while showing controls.
  // ignore: annotate_overrides
  int? tmpSubtitlePaddingB;
  @override
  late final subtitleConfig = _config.obs;
  SubtitleViewConfiguration get _config => SubtitleViewConfiguration(
    style: const TextStyle(
      fontFamily: visualFont,
      color: Colors.white,
      fontSize: 15,
      backgroundColor: Colors.black87,
    ),
    padding: EdgeInsets.fromLTRB(16, 0, 16, subtitlePaddingB.toDouble()),
  );
  @override
  void updateSubtitleStyle() => subtitleConfig.value = _config;
  @override
  void onUpdatePadding(EdgeInsets value) {
    subtitlePaddingB = value.bottom.round();
    updateSubtitleStyle();
    calls.add('caption-margin:$subtitlePaddingB');
  }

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
    final player = videoController.player;
    player.state.playing = !player.state.playing;
    player.stream.playback.add(player.state.playing);
    calls.add('play');
  }

  @override
  Future<void> triggerFullScreen({
    bool status = true,
    bool inAppFullScreen = false,
    DeviceOrientation? orientation,
    bool isManualFS = true,
  }) async => calls.add('fullscreen:$status');
  @override
  void toggleVideoFit(VideoFitType value) => videoFit.value = value;
  @override
  void onSeekStart(int value) {
    isSeeking.value = true;
    calls.add('seek-start');
  }

  @override
  void onSeekEnd() => isSeeking.value = false;
  @override
  Future<void> seekTo(Duration value) async =>
      calls.add('seek:${value.inSeconds}');
}

class _Detail extends Fake implements VideoDetailController {
  _Detail(this.plPlayerController);
  @override
  final _Controls plPlayerController;
  @override
  bool get isUgc => true;
  @override
  bool get isFileSource => false;
  @override
  bool get isPlayAll => true;
  @override
  bool get showBlockControls => false;
  @override
  final showDmTrendChart = true.obs;
  @override
  final dmTrend = Rx<LoadingState<List<double>>?>(
    const Success([0.1, 0.4, 0.2, 0.6, 0.1]),
  );
  @override
  final viewPointList = <ViewPointSegment>[
    const ViewPointSegment(end: .25, title: '章节 1', from: 0, to: 900),
    const ViewPointSegment(end: .6, title: '章节 2', from: 900, to: 2160),
    const ViewPointSegment(end: 1, title: '章节 3', from: 2160, to: 3661),
  ].obs;
  @override
  final showVP = true.obs;
  @override
  final subtitles = <bili.Subtitle>[
    bili.Subtitle(id: 1, lan: 'en', lanDoc: 'English'),
  ].obs;
  @override
  final vttSubtitlesIndex = 1.obs;
  @override
  Future<void> setSubtitle(int index) async {
    vttSubtitlesIndex.value = index;
    plPlayerController.calls.add('caption:$index');
  }

  @override
  final languages = Rxn<List<LanguageItem>>([
    LanguageItem(lang: 'en', title: 'English audio'),
  ]);
  @override
  final currLang = Rxn<String>();
  @override
  void setLanguage(String language) {
    currLang.value = language;
    plPlayerController.calls.add('language:$language');
  }

  @override
  final currentVideoQa = Rxn<VideoQuality>();
}

class _Intro extends Fake implements CommonIntroController {
  _Intro(this.calls);
  final List<String> calls;
  @override
  final videoDetail = VideoDetailData().obs;
  @override
  bool prevPlay() {
    calls.add('prev');
    return true;
  }

  @override
  bool nextPlay() {
    calls.add('next');
    return true;
  }
}

Finder _bottom() => find.byWidgetPredicate((w) => w is AppBarAni && !w.isTop);
Finder _top() => find.byWidgetPredicate((w) => w is AppBarAni && w.isTop);
Finder _action(String label) =>
    find.byWidgetPredicate((w) => w is ComBtn && w.tooltip == label);
Finder _popup<T>(String label) => find.byWidgetPredicate(
  (w) => w is PopupMenuButton<T> && w.tooltip == label,
);

class _Fixture {
  final controller = _Controls();
  late final video = _Detail(controller);
  late final intro = _Intro(controller.calls);
  late final animation = AnimationController(
    vsync: const TestVSync(),
    value: 0,
  );
  final height = ValueNotifier<double>(220);

  Future<void> mount(
    WidgetTester t, {
    required Size viewport,
    double? frameHeight,
    double scale = 1,
    bool fullscreen = false,
  }) async {
    height.value = frameHeight ?? viewport.width * 524 / 931;
    controller.isFullScreen.value = fullscreen;
    addTearDown(() async {
      await t.pumpWidget(const SizedBox.shrink());
      animation.dispose();
      height.dispose();
      await controller.videoController.player.stream.playback.close();
    });
    await pumpVisual(
      t,
      size: viewport,
      textScale: scale,
      brightness: Brightness.dark,
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.only(top: 42),
          child: Column(
            children: [
              ValueListenableBuilder(
                valueListenable: height,
                builder: (context, extent, child) => SizedBox(
                  key: _frame,
                  height: extent,
                  width: double.infinity,
                  child: child,
                ),
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(0xFF21383F),
                        Color(0xFF466064),
                        Color(0xFF253B48),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: PLVideoPlayer(
                    plPlayerController: controller,
                    videoDetailController: video,
                    introController: intro,
                    toolbarAnimCtr: animation,
                    headerControl: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        ComBtn(
                          tooltip: '返回',
                          icon: const Icon(
                            Icons.arrow_back,
                            color: Colors.white,
                          ),
                          onTap: () {},
                        ),
                        ComBtn(
                          tooltip: '设置',
                          icon: const Icon(
                            Icons.settings_outlined,
                            color: Colors.white,
                          ),
                          onTap: () {},
                        ),
                      ],
                    ),
                    showEpisodes: ({required type, episodeType}) =>
                        controller.calls.add('episodes'),
                    showViewPoints: () => controller.calls.add('chapters'),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('播放器布局夹具 · 非真机截图'),
              ),
            ],
          ),
        ),
      ),
    );
    controller.showControls.value = true;
    animation.forward();
    await t.pumpAndSettle();
  }

  void measure(WidgetTester t, String scenario) {
    final frame = t.getRect(find.byKey(_frame));
    final bottom = t.getRect(_bottom());
    final top = t.getRect(_top());
    final subtitle = t.getRect(find.text(_caption));
    final chapter = t.getRect(find.byType(ViewPointSegmentProgressBar));
    debugPrint(
      '$scenario logical dp: frame=${frame.size}, header=${top.height}, '
      'bottom=${bottom.height}, chapter.y=${chapter.top - frame.top}, '
      'subtitle.y=${subtitle.top - frame.top}..${subtitle.bottom - frame.top}, '
      'clearance=${bottom.top - subtitle.bottom}',
    );
  }
}

Future<void> _openMore(WidgetTester t) async {
  await t.tap(_action('更多播放器操作'));
  await t.pumpAndSettle();
  expect(find.text('播放器操作'), findsOneWidget);
}

void main() {
  registerVisualFixtures();

  testWidgets(
    'matched video viewport with chapters, translation, CC and speed',
    (t) async {
      final f = _Fixture();
      await f.mount(t, viewport: const Size(393, 864));
      f.measure(t, _baseline ? '5798-393' : 'candidate-393');
      await saveVisual(
        t,
        _baseline ? 'portrait-5798-393' : 'portrait-candidate-393',
      );
      if (_baseline) return;
      final bottom = t.getRect(_bottom());
      expect(bottom.height, 88);
      expect(t.getRect(find.text(_caption)).bottom, lessThan(bottom.top));
      expect(
        t.getRect(find.byType(ViewPointSegmentProgressBar)).top,
        greaterThan(t.getRect(find.text(_caption)).bottom),
      );
      final actions = [
        find.byType(PlayOrPauseButton),
        _popup<int>('字幕'),
        _popup<double>('倍速'),
        _action('更多播放器操作'),
        _action('全屏'),
      ];
      for (final action in actions) {
        expect(t.getSize(action).height, greaterThanOrEqualTo(48));
        expect(t.getSize(action).width, greaterThanOrEqualTo(48));
        expect(t.getCenter(action).dy, t.getCenter(actions.first).dy);
      }
      expect(_action('上一集'), findsNothing);
      expect(_popup<String>('翻译'), findsNothing);
      await t.tap(actions.first);
      await t.tap(actions.last);
      expect(
        f.controller.calls,
        containsAllInOrder(['play', 'fullscreen:true']),
      );
      await t.tap(_popup<int>('字幕'));
      await t.pumpAndSettle();
      await t.tap(find.text('关闭字幕'));
      await t.pumpAndSettle();
      await t.tap(_popup<double>('倍速'));
      await t.pumpAndSettle();
      await t.tap(find.text('1.5X').last);
      await t.pumpAndSettle();
      expect(
        f.controller.calls,
        containsAllInOrder(['caption:0', 'speed:1.5']),
      );
      expect(f.controller.subtitlePaddingB, 12);
    },
  );

  testWidgets(
    'narrow large-text shallow player keeps seek and actions; overflow is usable',
    (t) async {
      if (_baseline) return;
      final f = _Fixture();
      await f.mount(
        t,
        viewport: const Size(320, 820),
        frameHeight: 200,
        scale: 2,
      );
      f.measure(t, 'candidate-320-scale2');
      await saveVisual(t, 'portrait-candidate-320-scale2');
      expect(_popup<double>('倍速'), findsNothing);
      expect(
        t.getRect(find.text(_caption)).bottom,
        lessThan(t.getRect(_bottom()).top),
      );
      f.height.value = 180;
      await t.pumpAndSettle();
      expect(t.getSize(_bottom()).height, 48);
      expect(
        t.getRect(find.text(_caption)).top,
        greaterThan(t.getRect(_top()).bottom),
      );
      f.height.value = 132;
      await t.pumpAndSettle();
      f.measure(t, 'candidate-320-shallow');
      await saveVisual(t, 'portrait-candidate-320-shallow');
      expect(t.getSize(_bottom()).height, 48);
      expect(_popup<int>('字幕'), findsNothing);
      final seek = find.byType(ProgressBar);
      expect(t.getSize(seek).height, greaterThanOrEqualTo(22));
      await t.drag(seek, const Offset(24, 0));
      await t.pumpAndSettle();
      expect(f.controller.calls.any((s) => s.startsWith('seek:')), isTrue);
      await _openMore(t);
      await saveVisual(t, 'portrait-candidate-320-more');
      await t.tap(find.text('倍速 · 1.0X'));
      await t.pumpAndSettle();
      await t.tap(find.text('2.0X'));
      await t.pumpAndSettle();
      expect(f.controller.calls, contains('speed:2.0'));
      await t.tap(find.text('字幕'));
      await t.pumpAndSettle();
      await t.tap(find.text('关闭字幕'));
      await t.pumpAndSettle();
      expect(f.controller.calls, contains('caption:0'));
      await t.ensureVisible(find.text('下一集'));
      await t.tap(find.text('下一集'));
      await t.pumpAndSettle();
      expect(f.controller.calls, contains('next'));
      expect(find.text('播放器操作'), findsNothing);
      await _openMore(t);
      final chapterToggle = find.widgetWithText(SwitchListTile, '章节轨');
      await t.ensureVisible(chapterToggle);
      await t.tap(chapterToggle);
      await t.pumpAndSettle();
      expect(f.video.showVP.value, isFalse);
      expect(find.byType(ViewPointSegmentProgressBar), findsNothing);
      final heatToggle = find.widgetWithText(SwitchListTile, '高能进度条');
      await t.ensureVisible(heatToggle);
      await t.tap(heatToggle);
      await t.pumpAndSettle();
      expect(f.video.showDmTrendChart.value, isFalse);
      await t.ensureVisible(find.text('翻译'));
      await t.tap(find.text('翻译'));
      await t.pumpAndSettle();
      await t.tap(find.text('English audio'));
      await t.pumpAndSettle();
      expect(f.controller.calls, contains('language:en'));
      await t.ensureVisible(find.text('分段信息'));
      await t.tap(find.text('分段信息'));
      await t.pumpAndSettle();
      expect(f.controller.calls, contains('chapters'));
      await _openMore(t);
      await t.ensureVisible(find.text('选集'));
      await t.tap(find.text('选集'));
      await t.pumpAndSettle();
      expect(f.controller.calls, contains('episodes'));
      expectVisualLayout(t);
    },
  );

  testWidgets(
    'chapter clearance works with hidden controls and presenter keeps the user margin',
    (t) async {
      if (_baseline) return;
      final f = _Fixture();
      await f.mount(t, viewport: const Size(420, 900), frameHeight: 315);
      expect(t.getSize(_bottom()).height, 88);
      final before = t.getRect(find.text(_caption));
      expect(before.bottom, lessThan(t.getRect(_bottom()).top));
      final start = t.getCenter(find.text(_caption));
      await t.dragFrom(start, const Offset(0, -30));
      await t.pumpAndSettle();
      final margin = f.controller.subtitlePaddingB;
      expect(margin, greaterThan(88));
      expect(f.controller.calls.last, 'caption-margin:$margin');
      f.controller.showControls.value = false;
      f.animation.reverse();
      await t.pumpAndSettle();
      expect(f.controller.subtitlePaddingB, margin);
      // Return to a low saved margin: the idle chapter strip is still present.
      f.controller.subtitlePaddingB = 8;
      f.controller.updateSubtitleStyle();
      await t.pumpAndSettle();
      final chapter = find.byType(ViewPointSegmentProgressBar);
      expect(chapter, findsOneWidget);
      expect(
        t.getRect(find.text(_caption)).bottom,
        lessThan(t.getRect(chapter).top),
      );
      expect(f.controller.subtitlePaddingB, 8);
    },
  );

  testWidgets(
    'captions can arrive or disappear, and rotation keeps the video mounted',
    (t) async {
      if (_baseline) return;
      final f = _Fixture();
      await f.mount(t, viewport: const Size(393, 864));
      final texture = t.state(find.byType(SimpleVideo));
      final tracks = f.video.subtitles.toList();
      f.video.subtitles.clear();
      await t.pumpAndSettle();
      expect(_popup<int>('字幕'), findsNothing);
      expect(t.getSize(_bottom()).height, 88);
      f.video.subtitles.addAll(tracks);
      await t.pumpAndSettle();
      expect(_popup<int>('字幕'), findsOneWidget);
      t.view.physicalSize = const Size(720, 500);
      f.height.value = 405;
      f.controller.isFullScreen.value = true;
      await t.pumpAndSettle();
      expect(identical(t.state(find.byType(SimpleVideo)), texture), isTrue);
      expect(_action('更多播放器操作'), findsNothing);
      expect(_popup<VideoFitType>('画面比例'), findsOneWidget);
      expectVisualLayout(t);
    },
  );

  testWidgets(
    'landscape expanded controls retain the direct buttons and old dimensions',
    (t) async {
      final f = _Fixture();
      await f.mount(
        t,
        viewport: const Size(720, 500),
        frameHeight: 405,
        fullscreen: true,
      );
      f.measure(t, _baseline ? '5798-landscape' : 'candidate-landscape');
      await saveVisual(
        t,
        _baseline ? 'portrait-5798-landscape' : 'portrait-candidate-landscape',
      );
      expect(_action('更多播放器操作'), findsNothing);
      expect(_action('上一集'), findsOneWidget);
      expect(_action('下一集'), findsOneWidget);
      expect(_action('选集'), findsOneWidget);
      expect(_popup<String>('翻译'), findsOneWidget);
      expect(_popup<int>('字幕'), findsOneWidget);
      expect(_popup<double>('倍速'), findsOneWidget);
      expect(_popup<VideoFitType>('画面比例'), findsOneWidget);
      expect(_action('退出全屏'), findsOneWidget);
      expect(t.getSize(find.byType(PlayOrPauseButton)), const Size.square(44));
      expect(
        t.getRect(find.byKey(_frame)).bottom -
            t.getRect(find.text(_caption)).bottom,
        70,
      );
    },
  );
}
