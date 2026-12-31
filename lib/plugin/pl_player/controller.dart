import 'dart:async' show Completer, StreamSubscription, Timer;
import 'dart:convert' show ascii, utf8;
import 'dart:io' show Platform;
import 'dart:math' show max, min;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/models/common/audio_normalization.dart';
import 'package:PiliPlus/models/common/super_resolution_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/user/danmaku_rule.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/video/video_shot/data.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:PiliPlus/pages/sponsor_block/block_mixin.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:PiliPlus/plugin/pl_player/models/double_tap_type.dart';
import 'package:PiliPlus/plugin/pl_player/models/duration.dart';
import 'package:PiliPlus/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:PiliPlus/plugin/pl_player/models/heart_beat_type.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/plugin/pl_player/models/video_fit_type.dart';
import 'package:PiliPlus/plugin/pl_player/preview_cache.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/plugin/pl_player/utils/playback_retry.dart';
import 'package:PiliPlus/plugin/pl_player/utils/playback_session.dart';
import 'package:PiliPlus/plugin/pl_player/utils/playback_visibility.dart';
import 'package:PiliPlus/plugin/pl_player/utils/fullscreen.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/screenshot_layout.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/android/android_helper.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/android/image_cache_policy.dart';
import 'package:PiliPlus/utils/android/video_refresh.dart';
import 'package:PiliPlus/utils/asset_utils.dart';
import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/box_ext.dart';
import 'package:PiliPlus/utils/extension/native_geometry_ext.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/ios/pip_helper.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:archive/archive.dart' show getCrc32;
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/foundation.dart' show kDebugMode, visibleForTesting;
import 'package:flutter/services.dart'
    show DeviceOrientation, HapticFeedback, KeyDownEvent;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:native_device_orientation/native_device_orientation.dart';
import 'package:nativeapi/nativeapi.dart' as nativeapi show Size, Rectangle;
import 'package:path/path.dart' as path;
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:window_manager/window_manager.dart';

typedef PlayCallback = Future<void>? Function();
typedef PlayOwner = ({String tag, Type? type});

// Subscribe/unsubscribe is rare compared to position events. Replace the set
// on edits so callbacks can safely change subscriptions without copying per tick.
class _PlaybackListeners<T> {
  Set<ValueChanged<T>> _listeners = {};

  void add(ValueChanged<T> callback) {
    if (!_listeners.contains(callback)) _listeners = {..._listeners, callback};
  }

  void remove(ValueChanged<T> callback) {
    if (_listeners.contains(callback)) {
      _listeners = {..._listeners}..remove(callback);
    }
  }

  void clear() => _listeners = {};

  // False means the event no longer owns the player (including any heartbeat).
  bool dispatch(T event, PlaybackSession session, int source) {
    if (source != session.source) return false;
    final listeners = _listeners;
    for (final callback in listeners) {
      if (!identical(listeners, _listeners) && !_listeners.contains(callback)) {
        continue;
      }
      callback(event);
      if (source != session.source) return false;
    }
    return true;
  }
}

class PlPlayerController
    with BlockConfigMixin, AudioNormalizationMixin, WidgetsBindingObserver {
  Player? _videoPlayerController;
  VideoController? _videoController;

  static PlPlayerController? _instance;

  PlayerStatus playerStatus = .paused;

  final Rx<DataStatus> dataStatus = Rx(.none);

  Duration? seekToPos;
  bool hasToasted = false;
  final RxBool isSeeking = false.obs;

  final RxInt position = RxInt(0);
  final RxInt seekPosition = RxInt(0);
  int get progress =>
      isSeeking.value && hoverDx == null ? seekPosition.value : position.value;

  int get positionInMilliseconds =>
      videoPlayerController?.state.position.inMilliseconds ?? 0;

  final RxInt buffered = RxInt(0);
  // open() resets native time to zero until the demuxer reports progress.
  Duration? _pendingStart;

  final RxInt duration = RxInt(0);

  int durationInMilliseconds = 0;

  void updateDuration(Duration value) {
    duration.value = value.inSeconds;
    durationInMilliseconds = value.inMilliseconds;
  }

  int _playerCount = 0;

  late double lastPlaybackSpeed = 1.0;
  final RxDouble _playbackSpeed = Pref.playSpeedDefault.obs;
  late final RxDouble _longPressSpeed = Pref.longPressSpeedDefault.obs;

  final RxDouble volume = RxDouble(
    PlatformUtils.isDesktop ? Pref.desktopVolume : 1.0,
  );
  final setSystemBrightness = Pref.setSystemBrightness;

  final RxDouble brightness = (-1.0).obs;

  final RxBool showControls = false.obs;

  final RxBool showBrightnessStatus = false.obs;

  final RxBool longPressStatus = false.obs;

  final RxBool controlsLock = false.obs;

  final RxBool isFullScreen = false.obs;
  bool isLive = false;

  bool _isVertical = false;

  final Rx<VideoFitType> videoFit = Rx(.contain);

  late final RxBool continuePlayInBackground =
      Pref.continuePlayInBackground.obs;

  final _session = PlaybackSession();

  // 记录历史记录
  int? _aid;
  String? _bvid;
  int? cid;
  int? _epid;
  int? _seasonId;
  int? _pgcType;
  VideoType _videoType = VideoType.ugc;
  int _heartDuration = 0;
  int? width;
  int? height;

  late final tryLook = !Accounts.get(AccountType.video).isLogin && Pref.p1080;

  late DataSource dataSource;

  Timer? _timer;

  Box setting = GStorage.setting;

  // final Durations durations;

  String get bvid => _bvid!;

  /// 视频播放速度
  double get playbackSpeed => _playbackSpeed.value;

  // 长按倍速
  double get longPressSpeed => _longPressSpeed.value;

  /// [videoPlayerController] instance of Player
  Player? get videoPlayerController => _videoPlayerController;

  /// [videoController] instance of Player
  VideoController? get videoController => _videoController;

  bool isMuted = false;

  /// 听视频
  late final RxBool onlyPlayAudio = false.obs;

  /// 镜像
  late final RxBool flipX = false.obs;

  late final RxBool flipY = false.obs;

  final RxBool isBuffering = true.obs;

  /// 全屏方向
  // ignore: unnecessary_getters_setters
  bool get isVertical => _isVertical;

  set isVertical(bool value) {
    _isVertical = value;
  }

  /// 弹幕开关
  late final RxBool enableShowDanmaku = Pref.enableShowDanmaku.obs;
  late final RxBool enableShowLiveDanmaku = Pref.enableShowLiveDanmaku.obs;
  RxBool get enableShowDanmakuAdaptive =>
      isLive ? enableShowLiveDanmaku : enableShowDanmaku;

  late final bool autoPiP = Pref.autoPiP;
  bool get isPipMode =>
      (Platform.isAndroid && AndroidHelper.isPipMode) ||
      (PlatformUtils.isDesktop && isDesktopPip);
  late bool isDesktopPip = false;
  late nativeapi.Rectangle _lastWindowBounds;
  static nativeapi.Rectangle? _lastPipBounds;

  nativeapi.Rectangle _adjustPipBounds(
    nativeapi.Rectangle lastRect,
    nativeapi.Size size,
    double aspectRatio,
  ) {
    final lastSize = lastRect.size;
    final lastOrientation = lastSize.orientation;
    final orientation = size.orientation;

    if (lastOrientation != orientation) {
      final double width, height;
      switch (orientation) {
        case .portrait:
          if (lastSize.width > size.height) {
            height = min(lastSize.width, _lastWindowBounds.size.height);
            width = height * aspectRatio;
          } else {
            height = size.height;
            width = size.width;
          }
        case .landscape:
          if (lastSize.height > size.width) {
            width = lastSize.height;
            height = width / aspectRatio;
          } else {
            height = size.height;
            width = size.width;
          }
      }

      return _lastPipBounds = nativeapi.Rectangle(
        x: lastRect.x,
        y: lastRect.y,
        width: width,
        height: height,
      );
    }
    return _lastPipBounds = nativeapi.Rectangle(
      x: lastRect.x,
      y: lastRect.y,
      width: lastSize.width,
      height: lastSize.width / aspectRatio,
    );
  }

  bool updatePipBounds(Window window) {
    if (isDesktopPip) {
      _lastPipBounds = window.bounds;
      return true;
    }
    return false;
  }

  late final showWindowTitleBar = Pref.showWindowTitleBar;
  late final RxBool isAlwaysOnTop = false.obs;
  void setAlwaysOnTop(bool value, {Window? window}) {
    window ??= WindowController.instance.window;
    if (window == null) return;

    isAlwaysOnTop.value = value;
    window.isAlwaysOnTop = value;
  }

  void exitDesktopPip() {
    final window = WindowController.instance.window;
    if (window == null) return;

    isDesktopPip = false;
    isFullScreen.value = false;
    if (showWindowTitleBar) window.titleBarStyle = .normal;
    window
      ..aspectRatio = 0
      ..minimumSize = DeviceUtils.desktopMinSize
      ..bounds = _lastWindowBounds;
    setAlwaysOnTop(false, window: window);
  }

  void enterDesktopPip() {
    final window = WindowController.instance.window;
    if (window == null) return;

    if (isFullScreen.value) return;

    isDesktopPip = true;
    isFullScreen.value = true;

    _lastWindowBounds = window.bounds;

    if (showWindowTitleBar) window.titleBarStyle = .hidden;

    const shortSide = 280.0;
    const minShortSide = 160.0;
    final nativeapi.Size size;
    final nativeapi.Size minimumSize;
    final state = videoPlayerController!.state;
    int width = state.width;
    int height = state.height;
    if (width == 0) width = this.width ?? 16;
    if (height == 0) height = this.height ?? 9;
    final aspectRatio = width / height;
    if (height > width) {
      size = nativeapi.Size(width: shortSide, height: shortSide / aspectRatio);
      minimumSize = nativeapi.Size(
        width: minShortSide,
        height: minShortSide / aspectRatio,
      );
    } else {
      size = nativeapi.Size(width: shortSide * aspectRatio, height: shortSide);
      minimumSize = nativeapi.Size(
        width: minShortSide * aspectRatio,
        height: minShortSide,
      );
    }

    window.minimumSize = minimumSize;
    setAlwaysOnTop(true, window: window);
    if (_lastPipBounds != null) {
      window.bounds = _adjustPipBounds(_lastPipBounds!, size, aspectRatio);
    } else {
      window.contentSize = size;
    }
    window.aspectRatio = aspectRatio;
  }

  void toggleDesktopPip() {
    if (isDesktopPip) {
      exitDesktopPip();
    } else {
      enterDesktopPip();
    }
  }

  late bool _isAutoEnterPip = false;
  bool get isAutoEnterPip => _isAutoEnterPip;

  static bool get _isCurrVideoPage {
    final routing = Get.routing;
    if (routing.route is! GetPageRoute) {
      return false;
    }
    return _isVideoPage(routing.current);
  }

  static bool _isVideoPage(String routeName) {
    return routeName == '/videoV' || routeName == '/liveRoom';
  }

  void enterPip({bool autoEnter = false}) {
    if (videoPlayerController case NativePlayer(:final state)) {
      if (Platform.isIOS) {
        if (videoController?.id.value case final textureId?) {
          IOSPipHelper.enter(
            textureId,
            width: state.width == 0 ? width : state.width,
            height: state.height == 0 ? height : state.height,
            autoEnter: autoEnter,
            state: _iosPipState(state),
          );
        }
        return;
      }
      PageUtils.enterPip(
        autoEnter: autoEnter,
        width: state.width == 0 ? width : state.width,
        height: state.height == 0 ? height : state.height,
        isLive: isLive,
        isPlaying: playerStatus.isPlaying,
      );
    }
  }

  void _disableAutoEnterPip() {
    if (_isAutoEnterPip) {
      if (Platform.isIOS) {
        IOSPipHelper.disableAutoEnter();
      } else {
        PiliAndroidHelper.disableAutoEnterPip();
      }
    }
  }

  Map<String, Object> _iosPipState(PlayerState state, [Duration? position]) {
    return {
      'isPlaying': playerStatus.isPlaying,
      'isBuffering': isBuffering.value,
      'isLive': isLive,
      'position': (position ?? state.position).inMilliseconds,
      'duration': durationInMilliseconds,
      'speed': state.rate,
    };
  }

  void _updateIOSPip([Duration? position]) {
    if (Platform.isIOS && IOSPipHelper.needsUpdate) {
      if (_videoPlayerController case final player?) {
        IOSPipHelper.update(_iosPipState(player.state, position));
      }
    }
  }

  // 弹幕相关配置
  late final enableTapDm = PlatformUtils.isMobile && Pref.enableTapDm;
  late final enableTwoFingerDoubleTapDm =
      PlatformUtils.isMobile && Pref.enableTwoFingerDoubleTapDm;
  late RuleFilter filters = Pref.danmakuFilterRule;
  // 关联弹幕控制器
  DanmakuController<DanmakuExtra>? danmakuController;
  final _showDanmaku = true.obs;
  bool get showDanmaku => _showDanmaku.value;
  bool shouldRenderDanmaku({required bool enabled, bool pip = false}) =>
      renderDanmaku(
        enabled: enabled,
        visible: showDanmaku,
        pip: pip,
        audioOnly: onlyPlayAudio.value,
        opacity: danmakuOpacity.value,
      );
  set showDanmaku(bool value) => _showDanmaku.value = value;
  Set<int> dmState = <int>{};

  /// 弹幕批次加载完成回调（含本批实际入库的弹幕）。
  /// 由持页控制器（如 VideoDetailController）注入，
  /// 用于弹幕时间点跳过（Re:BilibiliSponsorBlock danmakuSkip 移植）。
  void Function(int cid, List<DanmakuElem> elems)? onDanmakuLoaded;

  late final mergeDanmaku = Pref.mergeDanmaku;
  late final String midHash = getCrc32(
    ascii.encode(Accounts.main.mid.toString()),
    0,
  ).toRadixString(16);
  late final RxDouble danmakuOpacity = Pref.danmakuOpacity.obs;

  late List<double> speedList = Pref.speedList;
  late bool enableAutoLongPressSpeed = Pref.enableAutoLongPressSpeed;
  late final showControlDuration = Pref.enableLongShowControl
      ? const Duration(seconds: 30)
      : const Duration(seconds: 3);
  // 字幕
  late double subtitleFontScale = Pref.subtitleFontScale;
  late double subtitleFontScaleFS = Pref.subtitleFontScaleFS;
  late int subtitlePaddingH = Pref.subtitlePaddingH;
  int? tmpSubtitlePaddingB;
  late int subtitlePaddingB = Pref.subtitlePaddingB;
  late double subtitleBgOpacity = Pref.subtitleBgOpacity;
  final bool showVipDanmaku = Pref.showVipDanmaku; // loop unswitching
  late double subtitleStrokeWidth = Pref.subtitleStrokeWidth;
  late int subtitleFontWeight = Pref.subtitleFontWeight;

  // settings
  late final showFSActionItem = Pref.showFSActionItem;
  late final enableShrinkVideoSize = Pref.enableShrinkVideoSize;
  late final darkVideoPage = Pref.darkVideoPage;
  late final enableSlideVolumeBrightness = Pref.enableSlideVolumeBrightness;
  late final enableSlideFS = Pref.enableSlideFS;
  late final enableScrollVolume = Pref.enableScrollVolume;
  late final enableDragSubtitle = Pref.enableDragSubtitle;
  late final fastForBackwardInSeconds = Pref.fastForBackwardDuration;
  late final fastForBackwardDuration = Duration(
    seconds: fastForBackwardInSeconds,
  );

  late final horizontalSeasonPanel = Pref.horizontalSeasonPanel;
  late final preInitPlayer = Pref.preInitPlayer;
  late final showRelatedVideo = Pref.showRelatedVideo;
  late final showVideoReply = Pref.showVideoReply;
  late final showBangumiReply = Pref.showBangumiReply;
  late final reverseFromFirst = Pref.reverseFromFirst;
  late final horizontalPreview = Pref.horizontalPreview;
  late final showDmChart = Pref.showDmChart;
  late final showViewPoints = Pref.showViewPoints;
  late final showFsScreenshotBtn = Pref.showFsScreenshotBtn;
  late final showFsLockBtn = Pref.showFsLockBtn;
  late final keyboardControl = Pref.keyboardControl;
  late final uiScale = Pref.uiScale;

  late final bool autoEnterFullScreen = Pref.autoEnterFullScreen;
  late final bool autoExitFullscreen = Pref.autoExitFullscreen;
  late final bool autoPlayEnable = Pref.autoPlayEnable;
  late final bool enableVerticalExpand = Pref.enableVerticalExpand;
  late final bool pipNoDanmaku = Pref.pipNoDanmaku;

  late final bool tempPlayerConf = Pref.tempPlayerConf;

  late int? cacheVideoQa = PlatformUtils.isMobile || Platform.isLinux
      ? null
      : Pref.defaultVideoQa;
  late int cacheAudioQa = Pref.defaultAudioQa;
  bool enableHeart = true;
  late final String? hwdec = Pref.enableHA ? Pref.hardwareDecoding : null;

  late final progressType = Pref.btmProgressBehavior;
  late final oledFullScreen = Pref.oledFullScreen;
  late final enableQuickDouble = Pref.enableQuickDouble;
  late final fullScreenGestureReverse = Pref.fullScreenGestureReverse;

  late final isRelative = Pref.useRelativeSlide;
  late final offset = isRelative
      ? Pref.sliderDuration / 100
      : Pref.sliderDuration * 1000;

  num get sliderScale => isRelative ? durationInMilliseconds * offset : offset;

  // 播放顺序相关
  late PlayRepeat playRepeat = Pref.playRepeat;

  TextStyle get subTitleStyle => TextStyle(
    height: 1.5,
    fontSize:
        16 * (isFullScreen.value ? subtitleFontScaleFS : subtitleFontScale),
    letterSpacing: 0.1,
    wordSpacing: 0.1,
    color: Colors.white,
    fontWeight: FontWeight.values[subtitleFontWeight],
    backgroundColor: subtitleBgOpacity == 0
        ? null
        : Colors.black.withValues(alpha: subtitleBgOpacity),
  );

  late final Rx<SubtitleViewConfiguration> subtitleConfig = getSubConfig.obs;

  SubtitleViewConfiguration get getSubConfig {
    final subTitleStyle = this.subTitleStyle;
    return SubtitleViewConfiguration(
      style: subTitleStyle,
      strokeStyle: subtitleBgOpacity == 0
          ? subTitleStyle.copyWith(
              color: null,
              background: null,
              backgroundColor: null,
              foreground: Paint()
                ..color = Colors.black
                ..style = PaintingStyle.stroke
                ..strokeWidth = subtitleStrokeWidth,
            )
          : null,
      padding: EdgeInsets.only(
        left: subtitlePaddingH.toDouble(),
        right: subtitlePaddingH.toDouble(),
        bottom: subtitlePaddingB.toDouble(),
      ),
      textScaleFactor: 1,
    );
  }

  void updateSubtitleStyle() {
    subtitleConfig.value = getSubConfig;
  }

  void onUpdatePadding(EdgeInsets padding) {
    tmpSubtitlePaddingB = null;
    subtitlePaddingB = padding.bottom.round().clamp(0, 200);
    updateSubtitleStyle();
    putSubtitleSettings();
  }

  static PlPlayerController? get instance => _instance;

  static bool instanceExists() {
    return _instance != null;
  }

  static void setPlayCallBack(
    PlayCallback? playCallBack, {
    PlayOwner? playOwner,
  }) {
    if (_playOwner != playOwner) {
      _instance?.invalidateSource(closing: playOwner == null);
      if (playOwner != null) _instance?.setRouteVisible(true);
    }
    _playCallBack = playCallBack;
    _playOwner = playOwner;
  }

  static VoidCallback? capturePlayOwnerRestore(String tag) {
    final owner = _playOwner;
    if (owner?.tag != tag) return null;
    final callback = _playCallBack;
    return () => setPlayCallBack(callback, playOwner: owner);
  }

  static PlayOwner? _playOwner;
  static PlayOwner? get playOwner => _playOwner;
  static PlayCallback? _playCallBack;

  static Future<void>? playIfExists() {
    return _playCallBack?.call();
  }

  // try to get PlayerStatus
  static PlayerStatus? getPlayerStatusIfExists() {
    return _instance?.playerStatus;
  }

  static Future<void>? pauseIfExists({
    bool notify = true,
    bool isInterrupt = false,
  }) {
    if (_playOwner != null) {
      return _instance?.pause(notify: notify, isInterrupt: isInterrupt);
    }
    return null;
  }

  static Future<void>? seekToIfExists(Duration position) {
    return _instance?.seekTo(position);
  }

  static double? getVolumeIfExists() {
    return _instance?.volume.value;
  }

  static Future<void>? setVolumeIfExists(
    double volumeNew, {
    bool showIndicator = true,
  }) {
    return _instance?.setVolume(volumeNew, showIndicator: showIndicator);
  }

  Box video = GStorage.video;

  final _backgroundTrack = BackgroundVideoTrack();
  final _retry = PlaybackRetry();

  void _syncBackgroundTrack() {
    if (!_manageTracks || !_session.active || processing) return;
    final player = _videoPlayerController;
    if (player == null) return;
    final source = _session.source;
    _backgroundTrack.sync(
      visible: visible,
      audioOnly: onlyPlayAudio.value,
      playing: playerStatus.isPlaying && _canPlay,
      canDisable: () => !visible && _canPlay && player.state.playing,
      eligible: () =>
          identical(_videoPlayerController, player) &&
          _session.source == source &&
          !onlyPlayAudio.value &&
          !isLive &&
          dataSource.hasSeparateAudio &&
          continuePlayInBackground.value &&
          setting.get(SettingBoxKey.suspendBackgroundVideo) == true &&
          !_inPip,
      read: player.getProperty,
      select: (id) => player.setProperty('file-local-options/vid', id),
    );
  }

  // A route can be uncovered while the app is still hidden. Keep the two
  // signals independent: neither one should override the other on resume.
  bool _routeVisible = true;
  bool get visible => _routeVisible && !_background;

  void setRouteVisible(bool shown) {
    final wasVisible = visible;
    _routeVisible = shown;
    if (wasVisible == visible) return;
    _syncVisibilityWakeLock();
    _syncBackgroundTrack();
    _syncRefresh();
  }

  void _syncVisibilityWakeLock() {
    if (!_manageTracks) return;
    if (!visible) {
      // A normal pause has a grace period, but a hidden window needs none.
      _releaseWakeLock();
    } else if (playerStatus.isPlaying && _canPlay) {
      _updatePlayingWakeLock();
    }
  }

  DeviceOrientation? _orientation;
  late final checkIsAutoRotate = Platform.isAndroid && mode != .gravity;
  StreamSubscription<OrientationParams>? _orientationListener;

  void _stopOrientationListener() {
    _orientationListener?.cancel();
    _orientationListener = null;
  }

  void _onOrientationChanged(OrientationParams param) {
    _orientation = param.orientation;
    if (Platform.isIOS && !visible) return;
    if (controlsLock.value) return;
    final orientation = param.orientation;
    final isFullScreen = this.isFullScreen.value;
    if (checkIsAutoRotate &&
        param.isAutoRotate != true &&
        (!isFullScreen ||
            _isVertical ||
            orientation == .portraitUp ||
            orientation == .portraitDown)) {
      return;
    }
    switch (orientation) {
      case .portraitUp:
        if (!horizontalScreen && !_isVertical && isFullScreen) {
          if (!isManualFS) {
            triggerFullScreen(status: false, orientation: orientation);
          }
        } else {
          portraitUpMode();
        }
      case .portraitDown:
        if (!horizontalScreen) return;
        portraitDownMode();
      case .landscapeLeft:
        if (!horizontalScreen && !isFullScreen) {
          triggerFullScreen(orientation: orientation, isManualFS: false);
        } else {
          landscapeLeftMode();
        }
      case .landscapeRight:
        if (!horizontalScreen && !isFullScreen) {
          triggerFullScreen(orientation: orientation, isManualFS: false);
        } else {
          landscapeRightMode();
        }
    }
  }

  // 添加一个私有构造函数
  PlPlayerController._() {
    _observePlayback();
    if (PlatformUtils.isMobile && !DeviceUtils.isChromeOS) {
      _orientationListener = NativeDeviceOrientationPlatform.instance
          .onOrientationChanged(
            checkIsAutoRotate: checkIsAutoRotate,
            angleDegrees: Platform.isAndroid ? Pref.angleDegrees : null,
          )
          .listen(_onOrientationChanged);
    }

    if (!Accounts.heartbeat.isLogin || Pref.historyPause) {
      enableHeart = false;
    }

    if (Platform.isAndroid && autoPiP) {
      if (DeviceUtils.sdkInt < 31) {
        final func = Runnable.implement($Runnable(run: _onUserLeaveHint));
        AndroidHelper$ToDart.onUserLeaveHint = func;
        func.release();
      } else {
        _isAutoEnterPip = true;
      }
    } else if (Platform.isIOS && autoPiP && IOSPipHelper.isAvailable) {
      _isAutoEnterPip = true;
    }
  }

  void _onUserLeaveHint() {
    if (playerStatus.isPlaying && _isCurrVideoPage) {
      enterPip();
    }
  }

  // 获取实例 传参
  static PlPlayerController getInstance({bool isLive = false}) {
    // 如果实例尚未创建，则创建一个新实例
    return (_instance ??= PlPlayerController._())
      ..isLive = isLive
      .._playerCount += 1;
  }

  @visibleForTesting
  static PlPlayerController withPlayer(Player player, {bool Function()? pip}) {
    assert(_instance == null);
    final controller = _instance = PlPlayerController._withPlayer(player, pip);
    return controller;
  }

  PlPlayerController._withPlayer(Player player, this._pipOverride) {
    _videoPlayerController = player;
    _observePlayback();
    _startListeners(player);
  }

  bool Function()? _pipOverride;
  bool get _manageTracks => Platform.isAndroid || _pipOverride != null;
  bool get _inPip =>
      _pipOverride?.call() ??
      (Platform.isIOS ? IOSPipHelper.isActive : isPipMode);
  late final StreamSubscription<bool> _backgroundSetting;
  bool _background = false;
  bool _detached = false;
  bool _blocked = false;
  bool _userPaused = false;
  Completer<void>? _waiting;

  void _observePlayback() {
    _backgroundSetting = continuePlayInBackground.listen(
      (_) => _onWindowChange(),
    );
    if (PlatformUtils.isMobile) {
      final binding = WidgetsBinding.instance..addObserver(this);
      if (binding.lifecycleState case final state?) {
        didChangeAppLifecycleState(state);
      }
    }
    syncPlaybackPermission();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasVisible = visible;
    if (state == .resumed) {
      _detached = _background = false;
    } else if (state == .paused || state == .detached || state == .hidden) {
      _background = true;
      if (state == .detached) _detached = true;
    } else {
      return;
    }
    _onWindowChange();
    if (wasVisible != visible) _syncVisibilityWakeLock();
  }

  bool get _permitted =>
      !_detached &&
      audioSessionHandler?.interrupted != true &&
      (!_background || continuePlayInBackground.value || _inPip);
  bool get _canPlay =>
      _session.active &&
      wantsPlay &&
      _permitted &&
      audioSessionHandler?.owner == null;

  // A transient suspension revokes in-flight opens/retries, not user intent.
  void syncPlaybackPermission() {
    final blocked = !_permitted;
    if (blocked == _blocked) return;
    _blocked = blocked;
    if (blocked) {
      _retry.suspend();
      if (_session.active && wantsPlay) {
        _pauseNative(
          _session.select(true),
          isInterrupt: audioSessionHandler?.interrupted == true,
        );
      }
    } else {
      _wakeInitializer();
      if (_canPlay && dataStatus.value == .loaded) playIfExists();
    }
  }

  void _wakeInitializer() {
    _waiting?.complete();
    _waiting = null;
  }

  Future<void> _waitForPermission(bool Function() current) async {
    while (current() && !_permitted) {
      await (_waiting ??= Completer<void>()).future;
    }
  }

  ({bool reuse, Duration? resumeAt})? videoRestorePlan(DataSource expected) {
    final player = _videoPlayerController;
    final sameVideo =
        _session.active &&
        !processing &&
        !_session.reopening &&
        !isLive &&
        dataStatus.value == .loaded &&
        player != null &&
        !player.disposed &&
        player.current.isNotEmpty &&
        !player.state.completed &&
        !playerStatus.isCompleted &&
        dataSource.runtimeType == expected.runtimeType &&
        dataSource.videoSource == expected.videoSource &&
        dataSource.audioSource == expected.audioSource;
    if (!sameVideo) return null;
    // A buffering reopen can precede the first position event, just like retry.
    return (
      reuse: !player.state.buffering && !isBuffering.value,
      resumeAt: player.state.position == Duration.zero ? _pendingStart : null,
    );
  }

  bool get processing => _session.loading;
  int get playbackIntent => _session.intent;
  int get playbackSource => _session.source;
  bool get wantsPlay => _session.wantsPlay;

  bool autoplayForSource(bool initial) =>
      _session.active ? wantsPlay : initial && !_userPaused;

  void invalidateSource({bool closing = false}) {
    if (_session.active && wantsPlay) _videoPlayerController?.pause();
    _userPaused = false;
    _wakeInitializer();
    endDuck();
    _session.invalidate();
    _pendingStart = null;
    audioSessionHandler?.release(this, closing: closing);
    _retry.suspend();
    _backgroundTrack.reset();
    _stopWakeLockTimer();
    // A pause may already have updated the status while the delayed release
    // was still pending, or before the native pause event arrived.
    _releaseWakeLock();
    cancelLongPressTimer();
    _refreshDelay?.cancel();
    if (Platform.isAndroid) VideoRefresh.update(null);
  }

  void _onWindowChange() {
    syncPlaybackPermission();
    _syncBackgroundTrack();
    _syncRefresh();
  }

  // offline
  bool get isFileSource => dataSource is FileSource;

  // 初始化资源
  Future<void> setDataSource(
    DataSource dataSource, {
    bool isLive = false,
    bool autoplay = true,
    // 初始化播放位置
    Duration? seekTo,
    // 初始化播放速度
    double speed = 1.0,
    int? width,
    int? height,
    Duration? duration,
    // 方向
    bool? isVertical,
    // 记录历史记录
    int? aid,
    String? bvid,
    int? cid,
    int? epid,
    int? seasonId,
    int? pgcType,
    VideoType? videoType,
    VoidCallback? onInit,
    Volume? volume,
    bool autoFullScreenFlag = false,
    int? rotate,
  }) async {
    if (_playerCount == 0) return;
    invalidateSource();
    syncPlaybackPermission();
    dataStatus.value = .loading;
    return _session
        .replace(
          autoplay: autoplay && audioSessionHandler?.owner == null,
          initialize: (current) async {
            try {
              this.isLive = isLive;
              _videoType = videoType ?? VideoType.ugc;
              this.width = width;
              this.height = height;
              this.dataSource = dataSource;
              // Live rooms select their audio stream before opening the source.
              if (!isLive &&
                  !dataSource.hasSeparateAudio &&
                  onlyPlayAudio.value) {
                onlyPlayAudio.value = false;
              }
              // 初始化全屏方向
              _isVertical = isVertical ?? false;
              _aid = aid;
              _bvid = bvid;
              this.cid = cid;
              _epid = epid;
              _seasonId = seasonId;
              _pgcType = pgcType;

              if (showSeekPreview) {
                _clearPreview();
              }
              cancelLongPressTimer();
              if (_videoPlayerController != null &&
                  _videoPlayerController!.state.playing) {
                await _videoPlayerController!.pause();
              }

              if (!_permitted) await _waitForPermission(current);
              if (!current()) return;
              if (_canPlay) _retry.resume();
              // 配置Player 音轨、字幕等等
              await _createVideoController(
                dataSource,
                seekTo,
                volume,
                rotate,
                current,
              );
              if (!_permitted) await _waitForPermission(current);
              if (!current()) return;

              updateDuration(
                duration ?? _videoPlayerController!.state.duration,
              );
              position.value = buffered.value = seekTo?.inSeconds ?? 0;

              if (autoFullScreenFlag && autoEnterFullScreen) {
                triggerFullScreen(status: true);
              }

              await _initializePlayer(current);
              if (current()) onInit?.call();
            } catch (err, stackTrace) {
              if (!current()) return;
              _retry.suspend();
              dataStatus.value = DataStatus.error;
              if (kDebugMode) {
                debugPrint(stackTrace.toString());
                debugPrint('plPlayer err:  $err');
              }
            }
          },
        )
        .whenComplete(() {
          if (_session.active && !processing) _onWindowChange();
        });
  }

  String? shadersDirPath;
  Future<String> get copyShadersToExternalDirectory async {
    if (shadersDirPath != null) {
      return shadersDirPath!;
    }

    return shadersDirPath = await AssetUtils.getOrCopy(
      'assets/shaders',
      Assets.mpvAnime4KShaders.followedBy(Assets.mpvAnime4KShadersLite),
      path.join(appSupportDirPath, 'anime_shaders'),
    );
  }

  late final isAnim = _pgcType == 1 || _pgcType == 4;
  late final Rx<SuperResolutionType> superResolutionType =
      (isAnim ? Pref.superResolutionType : SuperResolutionType.disable).obs;
  Future<void> setShader([SuperResolutionType? type, NativePlayer? pp]) async {
    if (type == null) {
      type = superResolutionType.value;
    } else {
      superResolutionType.value = type;
      if (isAnim && !tempPlayerConf) {
        setting.put(SettingBoxKey.superResolutionType, type.index);
      }
    }
    pp ??= _videoPlayerController!;
    switch (type) {
      case SuperResolutionType.disable:
        return pp.command(const ['change-list', 'glsl-shaders', 'clr', '']);
      case SuperResolutionType.efficiency:
        return pp.command([
          'change-list',
          'glsl-shaders',
          'set',
          PathUtils.buildShadersAbsolutePath(
            await copyShadersToExternalDirectory,
            Assets.mpvAnime4KShadersLite,
          ),
        ]);
      case SuperResolutionType.quality:
        return pp.command([
          'change-list',
          'glsl-shaders',
          'set',
          PathUtils.buildShadersAbsolutePath(
            await copyShadersToExternalDirectory,
            Assets.mpvAnime4KShaders,
          ),
        ]);
    }
  }

  Future<Player> _initPlayer() async {
    assert(_videoPlayerController == null);
    final opt = {
      'video-sync': Pref.videoSync,
      if (Platform.isAndroid) 'ao': Pref.audioOutput,
    };
    final autosync = Pref.autosync;
    if (autosync != '0') {
      opt['autosync'] = autosync;
    }

    final player = await Player.create(
      configuration: PlayerConfiguration(
        logLevel: kDebugMode ? .warn : .error,
        options: opt,
      ),
    );

    try {
      if (_playerCount == 0) return player;
      // >100% 的音量走 af 增益+限幅，避免直接放大 mpv volume 导致削波
      await setVolumeCapped(
        player,
        PlatformUtils.isMobile ? Pref.playerVolume / 100 : volume.value,
      );

      if (_playerCount == 0) return player;
      assert(_videoController == null);

      _videoController = await VideoController.create(
        player,
        configuration: VideoControllerConfiguration(
          enableHardwareAcceleration: hwdec != null,
          androidAttachSurfaceAfterVideoParameters: false,
          hwdec: hwdec,
        ),
      );

      if (_playerCount == 0) return player;
      if (Platform.isAndroid) {
        // Avoid sizing the surface using mpv's idle window between media loads.
        player.setProperty('force-window', 'no');
      }

      player.setMediaHeader(
        userAgent: BrowserUa.pc,
        referer: HttpString.baseUrl,
      );

      _startListeners(player);

      return player;
    } catch (_) {
      _videoController = null;
      await player.dispose();
      rethrow;
    }
  }

  // 配置播放器
  Future<void> _createVideoController(
    DataSource dataSource,
    Duration? seekTo,
    Volume? volume,
    int? rotate,
    bool Function() current,
  ) async {
    isBuffering.value = false;
    _heartDuration = 0;
    danmakuController?.clear();

    var player = _videoPlayerController;

    if (player == null) {
      player = await _initPlayer();
      if (_playerCount == 0) {
        _videoController = null;
        await player.dispose();
        return;
      }
      _videoPlayerController = player;
      if (isAnim && superResolutionType.value != .disable) {
        await setShader();
      }
    }

    if (!current()) return;
    final Map<String, String> extras = {
      if (dataSource is FileSource)
        'cache': 'no'
      else if (isLive)
        ...Pref.initLiveBuffer()
      else
        ...Pref.initBuffer(playbackSpeed),
      'video-rotate': ?rotate?.toString(),
    };

    String video = dataSource.videoSource;
    if (dataSource.audioSource case final audio? when (audio.isNotEmpty)) {
      if (onlyPlayAudio.value) {
        video = audio;
      } else {
        // dely_open need provide length
        video =
            ('edl://'
            '!no_chapters;'
            // '!delay_open,media_type=video;'
            '%${isFileSource ? utf8.encode(video).length : video.length}%$video;'
            '!new_stream;!no_chapters;'
            // '!delay_open,media_type=audio;'
            '%${isFileSource ? utf8.encode(audio).length : audio.length}%$audio');
      }
      audioFilterExtras(volume, map: extras);
    }

    assert(!isLive || seekTo == null);
    if (!_permitted) await _waitForPermission(current);
    if (!current()) return;
    _pendingStart = seekTo;
    await player.open(
      Media(
        video,
        start: seekTo,
        extras: extras.isEmpty ? null : extras,
      ),
      play: false,
    );
  }

  Future<void>? refreshPlayer() {
    if (!_session.active || !_permitted || dataSource is FileSource) {
      return null;
    }
    if (_videoPlayerController case final ctr? when (ctr.current.isNotEmpty)) {
      var media = ctr.current.last;
      if (!isLive) {
        final current = ctr.state.position;
        media = media.copyWith(
          start: current == Duration.zero ? _pendingStart ?? current : current,
        );
      }
      return _session.reopen(
        openPaused: () {
          _backgroundTrack.reset();
          _pendingStart = media.start;
          return ctr.open(media, play: false);
        },
        play: play,
      );
    }
    return null;
  }

  // 开始播放
  Future<void> _initializePlayer(bool Function() current) async {
    if (!current()) return;
    // 设置倍速
    if (_videoPlayerController != null) {
      final speed = isLive ? 1.0 : playbackSpeed;
      if (_videoPlayerController!.state.rate != speed) {
        await setPlaybackSpeed(speed);
      }
    }
    if (!current()) return;
    _initVideoFit();

    // 自动播放
    if (!_permitted) await _waitForPermission(current);
    if (!current()) return;
    dataStatus.value = .loaded;
    if (_canPlay) {
      await playIfExists();
    }
  }

  List<StreamSubscription>? _subscriptions;
  final _positionListeners = _PlaybackListeners<Duration>();
  final _statusListeners = _PlaybackListeners<PlayerStatus>();

  Timer? _wakeLockTimer;
  bool _wakeRequested = false;

  void _startWakeLockTimer() {
    _wakeLockTimer?.cancel();
    _wakeLockTimer = Timer(
      const Duration(milliseconds: 500),
      _stopWakeLock,
    );
  }

  void _stopWakeLockTimer() {
    _wakeLockTimer?.cancel();
    _wakeLockTimer = null;
  }

  Timer? _refreshDelay;
  bool get _canMatchRefresh =>
      _session.active &&
      !processing &&
      _canPlay &&
      isFullScreen.value &&
      !isLive &&
      playerStatus.isPlaying &&
      !onlyPlayAudio.value &&
      visible &&
      VideoRefresh.allowed(
        enabled:
            GStorage.setting.get(SettingBoxKey.matchVideoRefreshRate) == true,
        preference: GStorage.setting.get(SettingBoxKey.displayMode),
        pip: isPipMode,
        powerSave:
            AndroidImageCachePolicy.coverMode == VideoCoverMode.powerSave,
      );

  void _syncRefresh() {
    if (!Platform.isAndroid) return;
    _refreshDelay?.cancel();
    final player = _videoPlayerController;
    if (player is! NativePlayer || !_canMatchRefresh) {
      VideoRefresh.update(null);
      return;
    }
    // Wait for stream metadata and avoid switching during a brief gesture.
    final source = _session.source;
    _refreshDelay = Timer(const Duration(milliseconds: 750), () {
      _refreshDelay = null;
      if (!identical(player, _videoPlayerController) ||
          source != _session.source) {
        return;
      }
      if (!_canMatchRefresh) {
        VideoRefresh.update(null);
        return;
      }
      final fps = double.tryParse(player.getProperty('container-fps'));
      VideoRefresh.update(fps == null ? null : fps * playbackSpeed);
    });
  }

  void _updatePlayingWakeLock() {
    _wakeRequested =
        !_manageTracks ||
        keepScreenAwake(
          visible: visible && _canPlay,
          audioOnly: onlyPlayAudio.value,
        );
    WakelockPlus.toggle(enable: _wakeRequested);
  }

  void _releaseWakeLock() {
    if (!_wakeRequested) return;
    _wakeRequested = false;
    WakelockPlus.disable();
  }

  void _stopWakeLock() {
    _wakeLockTimer = null;
    _releaseWakeLock();
    _updatePlaybackState(debugLabel: 'onVideoPaused');
  }

  void _updatePlaybackState({Duration? position, String? debugLabel}) {
    videoPlayerServiceHandler?.onUpdateState(
      playerStatus,
      isBuffering.value,
      isLive,
      position: position ?? _videoPlayerController!.state.position,
      speed: playbackSpeed,
      debugLabel: debugLabel,
    );
    _updateIOSPip(position);
  }

  /// 播放事件监听
  void _startListeners(NativePlayer player) {
    assert(_subscriptions == null);
    final stream = player.stream;
    if (Platform.isAndroid) {
      VideoRefresh.bind(_onWindowChange);
      AndroidImageCachePolicy.coverChanges.addListener(_syncRefresh);
    }
    _subscriptions = [
      if (Platform.isAndroid) isFullScreen.listen((_) => _syncRefresh()),
      if (Platform.isAndroid) _playbackSpeed.listen((_) => _syncRefresh()),
      if (_manageTracks)
        onlyPlayAudio.listen((_) {
          _syncBackgroundTrack();
          _syncRefresh();
          if (playerStatus.isPlaying) _updatePlayingWakeLock();
        }),

      /// playing
      stream.playing.listen((bool playing) {
        if (!_session.active || (playing && !_canPlay)) return;
        final source = _session.source;
        if (playing) {
          playerStatus = .playing;
          _stopWakeLockTimer();
          _updatePlaybackState();
          _updatePlayingWakeLock();

          if (_isAutoEnterPip) {
            if (_isCurrVideoPage) {
              enterPip(autoEnter: true);
            } else {
              _disableAutoEnterPip();
            }
          }
        } else {
          playerStatus = .paused;
          _startWakeLockTimer();
          _disableAutoEnterPip();
          _updateIOSPip();
        }

        _syncBackgroundTrack();
        _syncRefresh();
        if (!_statusListeners.dispatch(
          playing ? .playing : .paused,
          _session,
          source,
        )) {
          return;
        }

        final seconds = player.state.position.inSeconds;
        if (seconds != 0) {
          makeHeartBeat(seconds, type: .status);
        }
      }),

      ///completed
      stream.completed.listen((bool completed) {
        if (completed && _session.active && !processing) {
          final source = _session.source;
          _session.select(false);
          playerStatus = .completed;
          _retry.suspend();
          _syncBackgroundTrack();
          _syncRefresh();
          _startWakeLockTimer();

          if (_statusListeners.dispatch(.completed, _session, source)) {
            makeHeartBeat(-1, type: .completed);
          }
        }
      }),

      /// position
      stream.position.listen((Duration position) {
        if (!_session.active || processing) return;
        final source = _session.source;
        if (position > Duration.zero) _pendingStart = null;
        final posInSeconds = position.inSeconds;
        if (isLive &&
            playerStatus.isPlaying &&
            posInSeconds > this.position.value) {
          _retry.reset();
        }

        if (posInSeconds != this.position.value) {
          if (posInSeconds == 0 && playerStatus.isPlaying) {
            _updatePlaybackState(position: position);
          }

          this.position.value = posInSeconds;
          if (_session.source != source) return;
          makeHeartBeat(posInSeconds);
        }

        _positionListeners.dispatch(position, _session, source);
      }),
      stream.duration.listen((Duration duration) {
        updateDuration(duration);
        _updateIOSPip();
      }),
      stream.buffer.listen((Duration buffer) {
        buffered.value = buffer.inSeconds;
      }),
      stream.buffering.listen((bool buffering) {
        isBuffering.value = buffering;
        if (!playerStatus.isCompleted) {
          _updatePlaybackState();
        }
      }),
      if (kDebugMode)
        stream.log.listen(((PlayerLog log) {
          if (log.level == 'error' || log.level == 'fatal') {
            Utils.reportError(
              '${log.level}: ${log.prefix}: ${log.text}\n${player.state.playlist}',
              null,
            );
          } else {
            debugPrint(log.toString());
          }
        })),
      stream.error.listen((String event) {
        if (dataSource is FileSource &&
            event.startsWith("Failed to open file")) {
          return;
        }
        if (event.startsWith('Failed to open https://') ||
            event.startsWith('Can not open external file https://') ||
            event.startsWith('tcp: ffurl_read returned ')) {
          final source = dataSource;
          if (!_canPlay) return;
          final atError = player.state.position;
          final generation = _session.source;
          _retry.schedule(
            live: isLive,
            canRetry: () {
              if (!identical(player, _videoPlayerController) ||
                  !identical(source, dataSource) ||
                  generation != _session.source ||
                  !_canPlay ||
                  processing ||
                  _session.reopening ||
                  _playerCount == 0 ||
                  player.current.isEmpty ||
                  source is FileSource) {
                return false;
              }
              if (isLive) return true;
              // demuxer-cache-time is an absolute endpoint, not time remaining.
              // Do not reopen a stream that progressed, was sought, or refilled.
              final now = player.state.position;
              return isBuffering.value &&
                  now == atError &&
                  player.state.buffer - now <=
                      const Duration(milliseconds: 500);
            },
            retry: () {
              if (!isLive) {
                SmartDialog.showToast(
                  '视频链接打开失败，重试中',
                  displayTime: const Duration(milliseconds: 500),
                );
              }
              refreshPlayer();
            },
          );
        } else if (isLive) {
          return;
        } else if (event.startsWith('Could not open codec')) {
          SmartDialog.showToast('无法加载解码器, $event，可能会切换至软解');
        } else if (!onlyPlayAudio.value) {
          if (event.startsWith("error running") ||
              event.startsWith("Failed to open .") ||
              event.startsWith("Cannot open") ||
              event.startsWith("Can not open")) {
            return;
          }
          if (!kDebugMode) {
            Utils.reportError('$event\n${player.state.playlist}');
          }
          // SmartDialog.showToast('视频加载错误, $event');
        }
      }),
    ];
  }

  /// 移除事件监听
  void _removeListeners() {
    _retry.suspend();
    _backgroundTrack.reset();
    if (Platform.isAndroid) {
      VideoRefresh.bind(null);
      AndroidImageCachePolicy.coverChanges.removeListener(_syncRefresh);
      _refreshDelay?.cancel();
      VideoRefresh.update(null);
    }
    _subscriptions?.forEach((e) => e.cancel());
    _subscriptions?.clear();
    _subscriptions = null;
  }

  /// 跳转至指定位置
  Future<void> seekTo(Duration position) async {
    if (_playerCount == 0) return;

    _pendingStart = null;
    _retry.cancelPending();
    _heartDuration = position.inSeconds;

    danmakuController?.clear();
    try {
      await _videoPlayerController?.seek(position);
      _updateIOSPip(position);
    } catch (e) {
      if (kDebugMode) debugPrint('seek failed: $e');
    }
  }

  /// 设置倍速
  Future<void> setPlaybackSpeed(double speed) async {
    lastPlaybackSpeed = playbackSpeed;

    if (speed == _videoPlayerController?.state.rate) return;

    final player = _videoPlayerController;
    final source = _session.source;
    await player?.setRate(speed);
    if (source != _session.source || player == null) return;
    if (!isLive) _playbackSpeed.value = speed;
    _updatePlaybackState();
    if (danmakuController != null) {
      try {
        danmakuController?.updateOption(
          danmakuController!.option.copyWith(
            duration: DanmakuOptions.danmakuDuration / speed,
            staticDuration: DanmakuOptions.danmakuStaticDuration / speed,
          ),
        );
      } catch (_) {}
    }
  }

  /// 播放视频
  Future<void> play({bool repeat = false, bool hideControls = true}) async {
    if (_playerCount == 0 ||
        !_session.active ||
        audioSessionHandler?.owner != null) {
      return;
    }
    _userPaused = false;
    final intent = _session.select(true);
    if (!_permitted) return;
    if (processing && dataStatus.value == DataStatus.loading) return;
    _retry.resume();
    // 播放时自动隐藏控制条
    if (hideControls) controls = false;
    // repeat为true，将从头播放
    if (repeat) {
      await seekTo(Duration.zero);
    }

    if (_session.intent != intent || !_canPlay) return;
    final granted = await audioSessionHandler?.activate(this);
    if (_session.intent != intent || !_canPlay) return;
    if (granted == false) {
      await pause(isInterrupt: true);
      return;
    }
    final start = _startNative(intent);
    _starts.add(start);
    try {
      await start;
    } finally {
      _starts.remove(start);
    }
  }

  final _starts = <Future<void>>{};

  Future<void> _startNative(int intent) async {
    final player = _videoPlayerController;
    await player?.play();
    if (_session.intent != intent || !_canPlay) {
      if (identical(player, _videoPlayerController) &&
          _playerCount > 0 &&
          !_canPlay &&
          player?.state.playing == true) {
        await player?.pause();
      }
      return;
    }

    playerStatus = .playing;
  }

  Future<void>? yieldToAudio() {
    _userPaused = true;
    if (_starts.isNotEmpty) {
      // A late play completion may need a second native pause before the
      // standalone player can safely start.
      return Future.wait([..._starts, pause()]).then((_) {});
    }
    if (wantsPlay || _videoPlayerController?.state.playing == true) {
      return pause();
    }
    return null;
  }

  /// 暂停播放
  Future<void> pause({bool notify = true, bool isInterrupt = false}) {
    _userPaused = true;
    return _pauseNative(_session.select(false), isInterrupt: isInterrupt);
  }

  Future<void> _pauseNative(int intent, {required bool isInterrupt}) async {
    endDuck();
    _retry.suspend();
    _syncBackgroundTrack();
    _syncRefresh();
    await _videoPlayerController?.pause();
    if (_session.intent != intent) return;
    playerStatus = .paused;

    // 主动暂停时让出音频焦点
    if (!isInterrupt) {
      audioSessionHandler?.release(this);
    }
  }

  bool tripling = false;

  /// 隐藏控制条
  void hideTaskControls() {
    _timer?.cancel();
    _timer = Timer(showControlDuration, () {
      if (!isSeeking.value && !tripling && hoverDx == null) {
        controls = false;
      }
      _timer = null;
    });
  }

  void onSeekStart(int seekFrom) {
    seekPosition.value = seekFrom;
    isSeeking.value = true;
  }

  void onSeekEnd() {
    hidePreviewIfNeeded();
    hasToasted = false;
    isSeeking.value = false;
    hideTaskControls();
  }

  bool _ducked = false;
  double _localVolume = 1;

  @override
  Future<void>? setVolumeCapped(Player? player, double volume) {
    if (player == null || _playerCount == 0) return null;
    _localVolume = volume;
    return super.setVolumeCapped(player, _ducked ? volume * 0.5 : volume);
  }

  void beginDuck() {
    if (_ducked || !_canPlay || !playerStatus.isPlaying) return;
    _ducked = true;
    setVolumeCapped(_videoPlayerController, _localVolume);
  }

  void endDuck() {
    if (!_ducked) return;
    _ducked = false;
    setVolumeCapped(_videoPlayerController, _localVolume);
  }

  final RxBool volumeIndicator = false.obs;
  Timer? volumeTimer;
  bool volumeInterceptEventStream = false;

  final double maxVolume = PlatformUtils.isDesktop ? Pref.maxVolume : 1.0;
  Future<void> setVolume(double volume, {bool showIndicator = true}) async {
    if (this.volume.value != volume) {
      this.volume.value = volume;
      try {
        if (PlatformUtils.isDesktop) {
          await setVolumeCapped(_videoPlayerController, volume);
        } else {
          FlutterVolumeController.updateShowSystemUI(false);
          await FlutterVolumeController.setVolume(volume);
        }
      } catch (err) {
        if (kDebugMode) debugPrint(err.toString());
      }
    }
    if (_playerCount == 0) return;
    if (showIndicator) {
      volumeIndicator.value = true;
    }
    volumeInterceptEventStream = true;
    volumeTimer?.cancel();
    volumeTimer = Timer(const Duration(milliseconds: 200), () {
      volumeIndicator.value = false;
      volumeInterceptEventStream = false;
      if (PlatformUtils.isDesktop) {
        setting.put(SettingBoxKey.desktopVolume, volume.toPrecision(3));
      }
    });
  }

  /// Toggle Change the videofit accordingly
  void toggleVideoFit(VideoFitType value) {
    _prefFit = videoFit.value = value;
    video.put(VideoBoxKey.cacheVideoFit, value.index);
  }

  /// 读取fit
  var _prefFit = VideoFitType.values[Pref.cacheVideoFit];
  void _initVideoFit() {
    if (_prefFit == .fill && _isVertical) {
      videoFit.value = .contain;
    } else {
      videoFit.value = _prefFit;
    }
  }

  /// 设置后台播放
  void setBackgroundPlay(bool val) {
    videoPlayerServiceHandler?.enableBackgroundPlay = val;
    if (!tempPlayerConf) {
      setting.put(SettingBoxKey.enableBackgroundPlay, val);
    }
  }

  set controls(bool visible) {
    showControls.value = visible;
    _timer?.cancel();
    if (visible) {
      hideTaskControls();
    }
  }

  Timer? longPressTimer;
  void cancelLongPressTimer() {
    longPressTimer?.cancel();
    longPressTimer = null;
  }

  /// 设置长按倍速状态 live模式下禁用
  Future<void> setLongPressStatus(bool val) async {
    if (isLive) {
      return;
    }
    if (controlsLock.value) {
      return;
    }
    if (longPressStatus.value == val) {
      return;
    }
    if (val) {
      if (playerStatus.isPlaying) {
        longPressStatus.value = val;
        HapticFeedback.lightImpact();
        await setPlaybackSpeed(
          enableAutoLongPressSpeed ? playbackSpeed * 2 : longPressSpeed,
        );
      }
    } else {
      // if (kDebugMode) debugPrint('$playbackSpeed');
      longPressStatus.value = val;
      await setPlaybackSpeed(lastPlaybackSpeed);
    }
  }

  bool get isCompleted {
    // The overlay can rebuild before the native player exists or after disposal.
    final player = _videoPlayerController;
    if (player == null || player.disposed) return false;
    return player.state.completed ||
        (durationInMilliseconds > 0 &&
            durationInMilliseconds - player.state.position.inMilliseconds <=
                50);
  }

  void toggleDanmaku() {
    final newVal = !enableShowDanmakuAdaptive.value;
    enableShowDanmakuAdaptive.value = newVal;
    if (!tempPlayerConf) {
      setting.put(
        isLive
            ? SettingBoxKey.enableShowLiveDanmaku
            : SettingBoxKey.enableShowDanmaku,
        newVal,
      );
    }
  }

  // 双击播放、暂停
  Future<void> onDoubleTapCenter() async {
    final player = _videoPlayerController;
    if (player == null || player.disposed) return;
    if (!isLive && isCompleted) {
      await play(repeat: true, hideControls: false);
    } else if (player.state.playing) {
      await pause();
    } else {
      await play(hideControls: false);
    }
  }

  final RxBool mountSeekBackwardButton = false.obs;
  final RxBool mountSeekForwardButton = false.obs;

  void onDoubleTapSeekBackward() {
    mountSeekBackwardButton.value = true;
  }

  void onDoubleTapSeekForward() {
    mountSeekForwardButton.value = true;
  }

  void onForward(Duration duration) {
    onForwardBackward(videoPlayerController!.state.position + duration);
  }

  void onBackward(Duration duration) {
    onForwardBackward(videoPlayerController!.state.position - duration);
  }

  void multiBackwardStart([_]) {
    isSeeking.value = true;
    seekPosition.value = max(0, seekPosition.value - fastForBackwardInSeconds);
  }

  void multiBackwardEnd() {
    if (isSeeking.value) {
      isSeeking.value = false;
      onForwardBackward(Duration(seconds: seekPosition.value));
    } else {
      onBackward(fastForBackwardDuration);
    }
  }

  Future<void> onForwardBackward(Duration duration) async {
    final intent = playbackIntent;
    await seekTo(
      duration.clamp(Duration.zero, videoPlayerController!.state.duration),
    );
    if (intent == playbackIntent) await play();
  }

  void doubleTapFuc(DoubleTapType type) {
    if (!enableQuickDouble) {
      onDoubleTapCenter();
      return;
    }
    switch (type) {
      case DoubleTapType.left:
        // 双击左边区域 👈
        onDoubleTapSeekBackward();
        break;
      case DoubleTapType.center:
        onDoubleTapCenter();
        break;
      case DoubleTapType.right:
        // 双击右边区域 👈
        onDoubleTapSeekForward();
        break;
    }
  }

  /// 关闭控制栏
  void onLockControl(bool val) {
    feedBack();
    controlsLock.value = val;
    if (!val && showControls.value) {
      showControls.refresh();
    }
    controls = !val;
  }

  void _setFullScreen(bool val) {
    isFullScreen.value = val;
    updateSubtitleStyle();
  }

  double screenRatio = 0.0;
  bool isManualFS = true;
  late final FullScreenMode mode = Pref.fullScreenMode;
  late final horizontalScreen = GlobalData().horizontalScreen;
  late final removeSafeArea = Pref.removeSafeArea;

  Future<void>? changeOrientation({
    required bool isVertical,
    DeviceOrientation? orientation,
  }) {
    if (orientation == null && (mode == .none || mode == .gravity)) {
      return null;
    }
    if (orientation == null &&
        (mode == .vertical ||
            (mode == .auto && isVertical) ||
            (mode == .ratio && (isVertical || screenRatio < kScreenRatio)))) {
      return portraitUpMode();
    } else {
      // https://github.com/flutter/flutter/issues/73651
      // https://github.com/flutter/flutter/issues/183708
      if (Platform.isAndroid) {
        if ((orientation ?? _orientation) == .landscapeRight) {
          return landscapeRightMode();
        } else {
          return landscapeLeftMode();
        }
      } else {
        if (orientation == .landscapeLeft) {
          return landscapeLeftMode();
        } else {
          return landscapeRightMode();
        }
      }
    }
  }

  // 全屏
  bool _fsProcessing = false;
  Future<void> triggerFullScreen({
    bool status = true,
    bool inAppFullScreen = false,
    DeviceOrientation? orientation,
    bool isManualFS = true,
  }) async {
    if (isDesktopPip) return;
    if (isFullScreen.value == status) return;

    if (_fsProcessing) return;
    _fsProcessing = true;
    this.isManualFS = isManualFS;
    try {
      if (status) {
        if (PlatformUtils.isMobile) {
          hideSystemBar();
          await changeOrientation(
            isVertical: isVertical,
            orientation: orientation,
          );
        } else {
          enterDesktopFullScreen(inAppFullScreen: inAppFullScreen);
        }
      } else {
        if (PlatformUtils.isMobile) {
          if (!removeSafeArea) {
            showSystemBar();
          }
          if (orientation == null && mode == .none) {
            return;
          }
          await resetScreenRotation();
        } else {
          exitDesktopFullScreen();
        }
      }
    } finally {
      _setFullScreen(status);
      _fsProcessing = false;
    }
  }

  void addPositionListener(ValueChanged<Duration> listener) {
    if (_playerCount == 0) return;
    _positionListeners.add(listener);
  }

  void removePositionListener(ValueChanged<Duration> listener) =>
      _positionListeners.remove(listener);

  void addStatusLister(ValueChanged<PlayerStatus> listener) {
    if (_playerCount == 0) return;
    _statusListeners.add(listener);
  }

  void removeStatusLister(ValueChanged<PlayerStatus> listener) =>
      _statusListeners.remove(listener);

  // 记录播放记录
  Future<void>? makeHeartBeat(
    int progress, {
    HeartBeatType type = .playing,
    bool isManual = false,
    dynamic aid,
    dynamic bvid,
    dynamic cid,
    dynamic epid,
    dynamic seasonId,
    dynamic pgcType,
    VideoType? videoType,
  }) {
    if (isLive ||
        !enableHeart ||
        progress == 0 ||
        (playerStatus.isPaused && !isManual)) {
      return null;
    }

    Future<void> send() {
      return VideoHttp.heartBeat(
        aid: aid ?? _aid,
        bvid: bvid ?? _bvid,
        cid: cid ?? this.cid,
        progress: progress,
        epid: epid ?? _epid,
        seasonId: seasonId ?? _seasonId,
        subType: pgcType ?? _pgcType,
        videoType: videoType ?? _videoType,
      );
    }

    switch (type) {
      case .playing:
        if (progress - _heartDuration >= 5) {
          _heartDuration = progress;
          return send();
        }
      case .status:
        if (progress - _heartDuration >= 2) {
          _heartDuration = progress;
          return send();
        }
      case .completed:
        if (playerStatus.isCompleted &&
            (durationInMilliseconds - positionInMilliseconds) <= 1000) {
          progress = -1;
        }
        return send();
    }
    return null;
  }

  void setPlayRepeat(PlayRepeat type) {
    playRepeat = type;
    if (!tempPlayerConf) video.put(VideoBoxKey.playRepeat, type.index);
  }

  void putSubtitleSettings() {
    setting.putAllNE({
      SettingBoxKey.subtitleFontScale: subtitleFontScale,
      SettingBoxKey.subtitleFontScaleFS: subtitleFontScaleFS,
      SettingBoxKey.subtitlePaddingH: subtitlePaddingH,
      SettingBoxKey.subtitlePaddingB: subtitlePaddingB,
      SettingBoxKey.subtitleBgOpacity: subtitleBgOpacity,
      SettingBoxKey.subtitleStrokeWidth: subtitleStrokeWidth,
      SettingBoxKey.subtitleFontWeight: subtitleFontWeight,
    });
  }

  bool _isCloseAll = false;
  bool get isCloseAll => _isCloseAll;

  Future<void>? resetScreenRotation() {
    if (horizontalScreen) {
      return fullMode();
    } else {
      return portraitUpMode();
    }
  }

  void onCloseAll() {
    _isCloseAll = true;
    if (PlatformUtils.isDesktop) exitDesktopFullScreen();
    dispose();
    Get.until((route) => route.isFirst);
  }

  void dispose() {
    if (_playerCount == 0) return;
    // 每次减1，最后销毁
    resetScreenRotation();
    cancelLongPressTimer();
    if (!_isCloseAll && _playerCount > 1) {
      _playerCount -= 1;
      _heartDuration = 0;
      return;
    }

    _playerCount = 0;
    if (PlatformUtils.isMobile) WidgetsBinding.instance.removeObserver(this);
    _backgroundSetting.cancel();
    invalidateSource(closing: true);
    if (removeSafeArea) {
      showSystemBar();
    }
    danmakuController = null;
    _stopOrientationListener();
    _disableAutoEnterPip();
    setPlayCallBack(null);
    dmState.clear();
    if (showSeekPreview) {
      _clearPreview();
    }
    if (Platform.isAndroid) {
      AndroidHelper$ToDart.onUserLeaveHint = null;
    } else if (Platform.isIOS) {
      IOSPipHelper.dispose();
    }
    _timer?.cancel();
    volumeTimer?.cancel();
    // _position.close();
    // _playerEventSubs?.cancel();
    // _sliderPosition.close();
    // _sliderTempPosition.close();
    // _isSliderMoving.close();
    // _duration.close();
    // _buffered.close();
    // _showControls.close();
    // _controlsLock.close();

    // playerStatus.close();
    // dataStatus.close();

    if (PlatformUtils.isDesktop && isAlwaysOnTop.value) {
      WindowController.instance.window?.isAlwaysOnTop = false;
    }

    _removeListeners();
    _positionListeners.clear();
    _statusListeners.clear();
    _stopWakeLockTimer();
    WakelockPlus.disable();
    if (kDebugMode) {
      debugPrint('dispose player');
    }
    _videoPlayerController?.dispose();
    _videoPlayerController = null;
    _videoController = null;
    _instance = null;
    videoPlayerServiceHandler?.clear();
  }

  static void updatePlayCount() {
    if (_instance?._playerCount == 1) {
      _instance?.dispose();
    } else {
      _instance?._playerCount -= 1;
    }
  }

  void setContinuePlayInBackground() {
    continuePlayInBackground.toggle();
    if (!tempPlayerConf) {
      setting.put(
        SettingBoxKey.continuePlayInBackground,
        continuePlayInBackground.value,
      );
    }
  }

  late final previewCache = PreviewCache();
  LoadingState<VideoShotData>? videoShot;
  double? hoverDx;
  late final RxBool showPreview = false.obs;
  late final showSeekPreview = Pref.showSeekPreview;
  late final previewIndex = RxnInt();

  void updatePreviewIndex(int seconds) {
    if (videoShot == null) {
      videoShot = LoadingState.loading();
      getVideoShot();
      return;
    }
    if (videoShot case Success(:final response)) {
      showPreview.value = true;
      final index = response.previewIndexAt(seconds);
      if (previewIndex.value != index) {
        previewIndex.value = index;
      } else if (hoverDx != null) {
        previewIndex.refresh();
      }
    }
  }

  void hidePreviewIfNeeded() {
    if (showSeekPreview) {
      hidePreview();
    }
  }

  void hidePreview() {
    hoverDx = null;
    showPreview.value = false;
  }

  int _previewGeneration = 0;
  int _previewFailures = 0;
  Timer? _previewBackoff;

  void _clearPreview() {
    _previewGeneration++;
    _previewBackoff?.cancel();
    _previewBackoff = null;
    _previewFailures = 0;
    hidePreview();
    previewIndex.value = null;
    videoShot = null;
    previewCache.clear();
  }

  Future<void> getVideoShot() async {
    final generation = _previewGeneration;
    LoadingState<VideoShotData> result;
    try {
      result = await VideoHttp.videoshot(bvid: bvid, cid: cid!);
    } catch (_) {
      result = const Error(null);
    }
    if (generation != _previewGeneration || _playerCount == 0) return;
    videoShot = result;
    if (result is Success<VideoShotData>) {
      _previewFailures = 0;
    } else if (_previewFailures < 3) {
      // Unlock on demand after 2/4/8 s, never fetch in the background.
      _previewBackoff = Timer(Duration(seconds: 2 << _previewFailures++), () {
        if (_previewGeneration == generation && identical(videoShot, result)) {
          videoShot = null;
        }
      });
    }
  }

  int _screenshotState = 0;
  Future<void> takeScreenshot() async {
    if (_screenshotState > 0) return;
    _screenshotState = 1;
    SmartDialog.showToast('截图中');
    final image = await videoPlayerController?.screenshot();
    if (image != null) {
      SmartDialog.showToast('点击弹窗或按 Enter 保存截图');
      await showDialog(
        context: Get.context!,
        requestFocus: true,
        builder: (context) {
          Future<void> save() async {
            if (_screenshotState > 1) return;
            _screenshotState = 2;
            final bytes = await image.toByteData(format: .png);
            if (bytes != null) {
              final time = DurationUtils.formatDuration(
                positionInMilliseconds / 1000,
              ).replaceAll(':', '-');
              ImageUtils.saveByteImg(
                bytes: bytes.buffer.asUint8List(),
                fileName: 'screenshot_${cid}_$time',
              );
            } else {
              SmartDialog.showToast('保存失败');
            }
            Get.back();
          }

          return Focus(
            autofocus: true,
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent) {
                final key = event.logicalKey;
                if (key == .keyS || key == .enter || key == .numpadEnter) {
                  save();
                  return .handled;
                }
              }
              return .ignored;
            },
            child: GestureDetector(
              onTap: save,
              child: ScreenshotLayout(
                color: ColorScheme.of(context).onInverseSurface,
                child: RawImage(image: image),
              ),
            ),
          );
        },
      );
      image.dispose();
    } else {
      SmartDialog.showToast('截图失败');
    }
    _screenshotState = 0;
  }

  void onPopInvokedWithResult(bool didPop, Object? result) {
    if (didPop) {
      _retry.suspend();
      if (playerStatus.isPlaying) {
        pause();
      }

      setPlayCallBack(null);

      if (Platform.isAndroid && _playerCount <= 1) {
        _disableAutoEnterPip();
        if (!setSystemBrightness) {
          ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
        }
      }

      return;
    }

    if (controlsLock.value) {
      onLockControl(false);
      return;
    }
    if (isDesktopPip) {
      exitDesktopPip();
      return;
    }
    if (isFullScreen.value) {
      triggerFullScreen(status: false);
      return;
    }
    Get.back();
  }
}
