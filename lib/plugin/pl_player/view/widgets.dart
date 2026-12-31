part of 'view.dart';

Widget buildDmChart(
  Color color,
  List<double> dmTrend,
  VideoDetailController videoDetailController, [
  double offset = 0,
]) {
  return IgnorePointer(
    child: Container(
      height: 12,
      margin: EdgeInsets.only(
        bottom:
            videoDetailController.viewPointList.isNotEmpty &&
                videoDetailController.showVP.value
            ? 19.25 + offset
            : 4.25 + offset,
      ),
      child: LineChart(
        LineChartData(
          titlesData: const FlTitlesData(show: false),
          lineTouchData: const LineTouchData(enabled: false),
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          minX: 0,
          maxX: (dmTrend.length - 1).toDouble(),
          minY: 0,
          maxY: dmTrend.max,
          lineBarsData: [
            LineChartBarData(
              spots: List.generate(
                dmTrend.length,
                (index) => FlSpot(
                  index.toDouble(),
                  dmTrend[index],
                ),
              ),
              isCurved: true,
              barWidth: 1,
              color: color,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                color: color.withValues(alpha: 0.4),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

const _kBarMargin = 20.0;

Widget buildSeekPreviewWidget(
  PlPlayerController plPlayerController,
  ValueGetter<Size> getSize,
) {
  return Obx(
    () {
      if (!plPlayerController.showPreview.value) {
        return const SizedBox.shrink();
      }

      try {
        final size = getSize();
        final maxWidth = size.width;
        final maxHeight = size.height;

        final data = plPlayerController.videoShot!.data;

        final double scale = PlatformUtils.isDesktop
            ? maxHeight > maxWidth
                  ? 3
                  : 4
            : plPlayerController.isFullScreen.value &&
                  !plPlayerController.isVertical
            ? 4
            : 3;
        double height = 27 * scale;
        final compatHeight = maxHeight - 140;
        if (compatHeight > 50) {
          height = math.min(height, compatHeight);
        }

        final int imgXLen = data.imgXLen;
        final int imgYLen = data.imgYLen;
        final int totalPerImage = data.totalPerImage;
        double imgXSize = data.imgXSize;
        double imgYSize = data.imgYSize;

        return Obx(
          () {
            final index = plPlayerController.previewIndex.value!;
            int pageIndex = (index ~/ totalPerImage).clamp(
              0,
              data.image.length - 1,
            );
            int align = index % totalPerImage;
            int x = align % imgXLen;
            int y = align ~/ imgYLen;
            final url = data.image[pageIndex];

            final dx = plPlayerController.hoverDx;
            final hovering = dx != null;
            final position = hovering
                ? DurationUtils.formatDuration(
                    plPlayerController.seekPosition.value,
                  )
                : null;

            final child = ClipRRect(
              borderRadius: Style.mdRadius,
              child: VideoShotImage(
                url: url,
                x: x,
                y: y,
                imgXSize: imgXSize,
                imgYSize: imgYSize,
                height: height,
                imageCache: plPlayerController.previewCache,
                onSetSize: (xSize, ySize) => data
                  ..imgXSize = imgXSize = xSize
                  ..imgYSize = imgYSize = ySize,
                position: position,
              ),
            );

            if (hovering) {
              final width = height * imgXSize / imgYSize;
              final left = clampDouble(
                dx - width / 2 + _kBarMargin,
                _kBarMargin,
                maxWidth - width - _kBarMargin,
              );

              return Positioned(
                left: left,
                bottom: 80,
                child: child,
              );
            }
            return Center(child: child);
          },
        );
      } catch (e) {
        if (kDebugMode) rethrow;
        return const SizedBox.shrink();
      }
    },
  );
}

class VideoShotImage extends StatefulWidget {
  const VideoShotImage({
    super.key,
    required this.imageCache,
    required this.url,
    required this.x,
    required this.y,
    required this.imgXSize,
    required this.imgYSize,
    required this.height,
    required this.onSetSize,
    this.position,
  });

  final PreviewCache imageCache;
  final String url;
  final int x;
  final int y;
  final double imgXSize;
  final double imgYSize;
  final double height;
  final Function(double imgXSize, double imgYSize) onSetSize;
  final String? position;

  @override
  State<VideoShotImage> createState() => _VideoShotImageState();
}

Future<ui.Image?> _getImg(String url) async {
  final cacheKey = Utils.getFileName(url, fileExt: false);
  try {
    final fileInfo = await CacheManager.manager.getSingleFile(
      ImageUtils.safeThumbnailUrl(url),
      key: cacheKey,
      headers: Constants.baseHeaders,
    );
    return await _loadImg(fileInfo.path);
  } catch (_) {
    return null;
  }
}

Future<ui.Image?> _loadImg(String path) async {
  final codec = await ui.instantiateImageCodecFromBuffer(
    await ImmutableBuffer.fromFilePath(path),
  );
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

class _VideoShotImageState extends State<VideoShotImage> {
  late Size _size;
  late Rect _srcRect;
  late Rect _dstRect;
  late RRect _rrect;
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    _initSize();
    _loadImg();
  }

  void _initSizeIfNeeded() {
    if (_size.width.isNaN) {
      _initSize();
    }
  }

  void _initSize() {
    if (widget.imgXSize == 0) {
      if (_image != null) {
        final imgXSize = _image!.width / 10;
        final imgYSize = _image!.height / 10;
        final height = widget.height;
        final width = height * imgXSize / imgYSize;
        _setRect(width, height);
        _setSrcRect(imgXSize, imgYSize);
        widget.onSetSize(imgXSize, imgYSize);
      } else {
        _setRect(double.nan, double.nan);
        _setSrcRect(widget.imgXSize, widget.imgYSize);
      }
    } else {
      final height = widget.height;
      final width = height * widget.imgXSize / widget.imgYSize;
      _setRect(width, height);
      _setSrcRect(widget.imgXSize, widget.imgYSize);
    }
  }

  void _setRect(double width, double height) {
    _size = Size(width, height);
    _dstRect = Rect.fromLTRB(0, 0, width, height);
    _rrect = RRect.fromRectAndRadius(_dstRect, const Radius.circular(10));
  }

  void _setSrcRect(double imgXSize, double imgYSize) {
    _srcRect = Rect.fromLTWH(
      widget.x * imgXSize,
      widget.y * imgYSize,
      imgXSize,
      imgYSize,
    );
  }

  int _request = 0;

  void _loadImg() {
    final request = ++_request;
    final url = widget.url;
    final cache = widget.imageCache;
    _image?.dispose();
    _image = cache.lookup(url);
    if (_image != null) {
      _initSizeIfNeeded();
      return;
    }
    cache.load(url, _getImg).then((image) {
      if (image == null) return;
      if (!mounted || request != _request) {
        image.dispose();
        return;
      }
      setState(() {
        _image = image;
        _initSize();
      });
    });
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(VideoShotImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url ||
        oldWidget.imageCache != widget.imageCache) {
      _loadImg();
    }
    if (oldWidget.x != widget.x ||
        oldWidget.y != widget.y ||
        oldWidget.height != widget.height) {
      _initSize();
    }
  }

  late final _imgPaint = Paint()..filterQuality = FilterQuality.medium;
  late final _borderPaint = Paint()
    ..color = Colors.white
    ..style = PaintingStyle.stroke
    ..strokeWidth = kPreviewStroke;

  @override
  Widget build(BuildContext context) {
    if (_image != null) {
      return CroppedImage(
        size: _size,
        image: _image!,
        srcRect: _srcRect,
        dstRect: _dstRect,
        rrect: _rrect,
        imgPaint: _imgPaint,
        borderPaint: _borderPaint,
        position: widget.position,
      );
    }
    return const SizedBox.shrink();
  }
}

const double _triangleHeight = 5.6;

class _DanmakuTip extends SingleChildRenderObjectWidget {
  const _DanmakuTip({this.offset = 0, super.child});

  final double offset;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderDanmakuTip(offset: offset);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderDanmakuTip renderObject,
  ) {
    renderObject.offset = offset;
  }
}

class _RenderDanmakuTip extends RenderProxyBox {
  _RenderDanmakuTip({
    required this._offset,
  });

  double _offset;
  double get offset => _offset;
  set offset(double value) {
    if (_offset == value) return;
    _offset = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final paint = Paint()
      ..color = const Color(0xB3000000)
      ..style = .fill;

    final radius = size.height / 2;
    const triangleBase = _triangleHeight * 2 / 3;

    final triangleCenterX = (size.width / 2 + _offset).clamp(
      radius + triangleBase,
      size.width - radius - triangleBase,
    );
    final path = Path()
      // triangle (exceed)
      ..moveTo(triangleCenterX - triangleBase, 0)
      ..lineTo(triangleCenterX, -_triangleHeight)
      ..lineTo(triangleCenterX + triangleBase, 0)
      // top
      ..lineTo(size.width - radius, 0)
      // right
      ..arcToPoint(
        Offset(size.width - radius, size.height),
        radius: Radius.circular(radius),
      )
      // bottom
      ..lineTo(radius, size.height)
      // left
      ..arcToPoint(
        Offset(radius, 0),
        radius: Radius.circular(radius),
      )
      ..close();

    context.canvas
      ..save()
      ..translate(offset.dx, offset.dy)
      ..drawPath(path, paint)
      ..drawPath(
        path,
        paint
          ..color = const Color(0x7EFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.25,
      )
      ..restore();

    super.paint(context, offset);
  }
}

/// Production control entries, without the native texture or gesture surface.
/// Session ownership and all callbacks stay with the existing controllers.
class VideoBottomControls extends StatelessWidget {
  const VideoBottomControls({
    super.key,
    required this.plPlayerController,
    required this.videoDetailController,
    required this.introController,
    this.showEpisodes,
    this.showViewPoints,
    this.portrait = false,
    this.inlineTimeline,
  });

  final PlPlayerController plPlayerController;
  final VideoDetailController videoDetailController;
  final CommonIntroController introController;
  final ugc.ShowEpisodes? showEpisodes;
  final VoidCallback? showViewPoints;
  final bool portrait;
  final Widget? inlineTimeline;

  @override
  Widget build(BuildContext context) =>
      portrait ? Obx(() => _buildControls(context)) : _buildControls(context);

  Widget _buildControls(BuildContext context) {
    final videoDetail = introController.videoDetail.value;
    final isSeason = videoDetail.ugcSeason != null;
    final isPart = videoDetail.hasParts;
    final isPgc = !videoDetailController.isUgc;
    final isPlayAll = videoDetailController.isPlayAll;
    final hasEpisodes =
        plPlayerController.isFileSource ||
        isSeason ||
        isPart ||
        isPgc ||
        isPlayAll;
    final isFullScreen = plPlayerController.isFullScreen.value;
    const double widgetWidth = 44;
    final extent = portrait ? PortraitPlayerLayout.actionExtent : widgetWidth;

    void skipEpisode({required bool previous}) {
      if (!(previous
          ? introController.prevPlay()
          : introController.nextPlay())) {
        SmartDialog.showToast(previous ? '已经是第一集了' : '已经是最后一集了');
      }
    }

    void openEpisodes() => showEpisodes?.call(
      type: videoDetailController.isFileSource || (isPlayAll && !isPart)
          ? null
          : isSeason
          ? .season
          : isPgc
          ? .pgc
          : .part,
    );

    Widget progressWidget(
      BottomControlType bottomControl, {
      bool compact = false,
      bool inMore = false,
    }) => switch (bottomControl) {
      /// 播放暂停
      BottomControlType.playOrPause => PlayOrPauseButton(
        plPlayerController: plPlayerController,
        extent: extent,
      ),

      /// 上/下一集
      BottomControlType.skip => Row(
        mainAxisSize: .min,
        children: [
          ComBtn(
            width: widgetWidth,
            height: 44,
            tooltip: '上一集',
            icon: const Icon(
              Icons.skip_previous,
              size: 22,
              color: Colors.white,
            ),
            onTap: () => skipEpisode(previous: true),
          ),
          ComBtn(
            width: widgetWidth,
            height: 44,
            tooltip: '下一集',
            icon: const Icon(
              Icons.skip_next,
              size: 22,
              color: Colors.white,
            ),
            onTap: () => skipEpisode(previous: false),
          ),
        ],
      ),

      /// 时间进度
      BottomControlType.time => Obx(
        () => PlayerTime(
          compact: compact,
          limitLines: portrait,
          position: DurationUtils.formatDuration(
            plPlayerController.position.value,
          ),
          duration: DurationUtils.formatDuration(
            plPlayerController.duration.value,
          ),
        ),
      ),

      /// 高能进度条
      BottomControlType.dmChart => Obx(
        () {
          final list = videoDetailController.dmTrend.value?.dataOrNull;
          if (list != null && list.isNotEmpty) {
            final show = videoDetailController.showDmTrendChart.value;
            return ComBtn(
              width: widgetWidth,
              height: 44,
              tooltip: '高能进度条',
              icon: DisabledIcon(
                disable: !show,
                child: const Icon(
                  Icons.show_chart,
                  size: 22,
                  color: Colors.white,
                ),
              ),
              onTap: () => videoDetailController.showDmTrendChart.value = !show,
            );
          }
          return const SizedBox.shrink();
        },
      ),

      /// 超分辨率
      BottomControlType.superResolution => Obx(
        () {
          final type = plPlayerController.superResolutionType.value;
          return PopupMenuButton<SuperResolutionType>(
            tooltip: '超分辨率',
            requestFocus: false,
            initialValue: type,
            color: const Color(0xF01C1C1C),
            itemBuilder: (context) {
              return SuperResolutionType.values
                  .map(
                    (type) => PopupMenuItem<SuperResolutionType>(
                      height: 48,
                      padding: const EdgeInsets.only(left: 30),
                      value: type,
                      onTap: () => plPlayerController.setShader(type),
                      child: Text(
                        type.label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  )
                  .toList();
            },
            child: inMore
                ? PlayerMoreChoice(
                    icon: Icons.auto_awesome,
                    label: '超分辨率 · ${type.label}',
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 12,
                    ),
                    child: Text(
                      type.label,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
          );
        },
      ),

      /// 分段信息
      BottomControlType.viewPoints => Obx(
        () {
          if (videoDetailController.viewPointList.isNotEmpty) {
            return ComBtn(
              width: widgetWidth,
              height: 44,
              tooltip: '分段信息',
              icon: DisabledIcon(
                disable: !videoDetailController.showVP.value,
                child: const Icon(
                  CustomIcons.view_headline_rotate_90,
                  size: 22,
                  color: Colors.white,
                ),
              ),
              onTap: showViewPoints,
              onLongPress: () {
                Feedback.forLongPress(context);
                videoDetailController.showVP.toggle();
              },
              onSecondaryTap: PlatformUtils.isMobile
                  ? null
                  : () => videoDetailController.showVP.toggle(),
            );
          }
          return const SizedBox.shrink();
        },
      ),

      /// 选集
      BottomControlType.episode => ComBtn(
        width: widgetWidth,
        height: 44,
        tooltip: '选集',
        icon: const Icon(
          Icons.list,
          size: 22,
          color: Colors.white,
        ),
        onTap: openEpisodes,
      ),

      /// 画面比例
      BottomControlType.fit => Obx(
        () {
          final fit = plPlayerController.videoFit.value;
          return PopupMenuButton<VideoFitType>(
            tooltip: '画面比例',
            requestFocus: false,
            initialValue: fit,
            color: const Color(0xF01C1C1C),
            itemBuilder: (context) {
              return VideoFitType.values
                  .map(
                    (boxFit) => PopupMenuItem<VideoFitType>(
                      height: 48,
                      padding: const EdgeInsets.only(left: 30),
                      value: boxFit,
                      onTap: () => plPlayerController.toggleVideoFit(boxFit),
                      child: Text(
                        boxFit.desc,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  )
                  .toList();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              child: Text(
                fit.desc,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          );
        },
      ),

      BottomControlType.aiTranslate => Obx(
        () {
          final list = videoDetailController.languages.value;
          if (list != null && list.isNotEmpty) {
            return PopupMenuButton<String>(
              tooltip: '翻译',
              requestFocus: false,
              initialValue: videoDetailController.currLang.value,
              onSelected: videoDetailController.setLanguage,
              color: const Color(0xF01C1C1C),
              itemBuilder: (context) => [
                const PopupMenuItem<String>(
                  height: 48,
                  value: '',
                  child: Text(
                    "关闭翻译",
                    style: TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
                ...list.map(
                  (e) => PopupMenuItem<String>(
                    height: 48,
                    value: e.lang,
                    child: Text(
                      e.title!,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ),
              ],
              child: inMore
                  ? const PlayerMoreChoice(icon: Icons.translate, label: '翻译')
                  : const SizedBox(
                      width: widgetWidth,
                      height: 44,
                      child: Icon(
                        Icons.translate,
                        size: 18,
                        color: Colors.white,
                      ),
                    ),
            );
          }
          return const SizedBox.shrink();
        },
      ),

      /// 字幕
      BottomControlType.subtitle => Obx(
        () {
          if (videoDetailController.subtitles.isNotEmpty) {
            final val = videoDetailController.vttSubtitlesIndex.value;
            return PopupMenuButton<int>(
              tooltip: '字幕',
              requestFocus: false,
              initialValue: val,
              color: const Color(0xF01C1C1C),
              itemBuilder: (context) {
                return [
                  PopupMenuItem<int>(
                    value: 0,
                    height: 48,
                    onTap: () => videoDetailController.setSubtitle(0),
                    child: const Text(
                      "关闭字幕",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  ...videoDetailController.subtitles.mapIndexed((i, e) {
                    return PopupMenuItem<int>(
                      value: i + 1,
                      height: 48,
                      onTap: () => videoDetailController.setSubtitle(i + 1),
                      child: Text(
                        e.lanDoc ?? e.lan,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const .new(color: Colors.white, fontSize: 13),
                      ),
                    );
                  }),
                ];
              },
              child: inMore
                  ? PlayerMoreChoice(
                      icon: Icons.closed_caption,
                      label: val == 0 ? '字幕 · 关闭' : '字幕',
                    )
                  : SizedBox.square(
                      dimension: extent,
                      child: Icon(
                        val == 0
                            ? Icons.closed_caption_off_outlined
                            : Icons.closed_caption_off_rounded,
                        size: 22,
                        color: Colors.white,
                      ),
                    ),
            );
          }
          return const SizedBox.shrink();
        },
      ),

      /// 播放速度
      BottomControlType.speed => Obx(
        () => PopupMenuButton<double>(
          tooltip: '倍速',
          requestFocus: false,
          initialValue: plPlayerController.playbackSpeed,
          color: const Color(0xF01C1C1C),
          itemBuilder: (context) {
            return plPlayerController.speedList
                .map(
                  (double speed) => PopupMenuItem<double>(
                    height: 48,
                    padding: const EdgeInsets.only(left: 30),
                    value: speed,
                    onTap: () => plPlayerController.setPlaybackSpeed(speed),
                    child: Text(
                      "${speed}X",
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      semanticsLabel: "$speed倍速",
                    ),
                  ),
                )
                .toList();
          },
          child: inMore
              ? PlayerMoreChoice(
                  icon: Icons.speed,
                  label: '倍速 · ${plPlayerController.playbackSpeed}X',
                )
              : portrait
              ? SizedBox(
                  width: 56,
                  height: extent,
                  child: Center(
                    child: Text(
                      '${plPlayerController.playbackSpeed}X',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      semanticsLabel: '${plPlayerController.playbackSpeed}倍速',
                    ),
                  ),
                )
              : Container(
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  padding: compact
                      ? EdgeInsets.zero
                      : const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 12,
                        ),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(
                      "${plPlayerController.playbackSpeed}X",
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      semanticsLabel: "${plPlayerController.playbackSpeed}倍速",
                    ),
                  ),
                ),
        ),
      ),

      BottomControlType.qa => Obx(
        () {
          final currentVideoQa = videoDetailController.currentVideoQa.value;
          if (currentVideoQa == null) return const SizedBox.shrink();
          return PopupMenuButton<int>(
            tooltip: '画质',
            requestFocus: false,
            initialValue: currentVideoQa.code,
            color: const Color(0xF01C1C1C),
            itemBuilder: (context) {
              final videoInfo = videoDetailController.data;
              if (videoInfo.dash == null) return const [];
              final videoFormat = videoInfo.supportFormats!;
              final availableQa =
                  videoInfo.dash!.video!.availableVideoQualities;
              return List.generate(
                videoFormat.length,
                (index) {
                  final item = videoFormat[index];
                  final enabled = availableQa.contains(item.quality);
                  return PopupMenuItem<int>(
                    enabled: enabled,
                    height: 48,
                    padding: const EdgeInsets.only(left: 15, right: 10),
                    value: item.quality,
                    onTap: () async {
                      if (currentVideoQa.code == item.quality) {
                        return;
                      }
                      final int quality = item.quality!;
                      final newQa = VideoQuality.fromCode(quality);
                      videoDetailController
                        ..plPlayerController.cacheVideoQa = newQa.code
                        ..currentVideoQa.value = newQa
                        ..updatePlayer();

                      SmartDialog.showToast("画质已变为：${newQa.desc}");

                      // update
                      if (!plPlayerController.tempPlayerConf) {
                        GStorage.setting.put(
                          await ConnectivityUtils.isWiFi
                              ? SettingBoxKey.defaultVideoQa
                              : SettingBoxKey.defaultVideoQaCellular,
                          quality,
                        );
                      }
                    },
                    child: Text(
                      item.newDesc ?? item.quality.toString(),
                      style: enabled
                          ? const TextStyle(color: Colors.white, fontSize: 13)
                          : const TextStyle(
                              color: Color(0x62FFFFFF),
                              fontSize: 13,
                            ),
                    ),
                  );
                },
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              child: Text(
                currentVideoQa.shortDesc,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          );
        },
      ),

      /// 全屏
      BottomControlType.fullscreen => ComBtn(
        width: extent,
        height: extent,
        tooltip: isFullScreen ? '退出全屏' : '全屏',
        icon: isFullScreen
            ? const Icon(Icons.fullscreen_exit, size: 24, color: Colors.white)
            : const Icon(Icons.fullscreen, size: 24, color: Colors.white),
        onTap: () =>
            plPlayerController.triggerFullScreen(status: !isFullScreen),
        secondaryActionLabel: isFullScreen ? '退出应用内全屏' : '应用内全屏',
        onSecondaryTap: () => plPlayerController.triggerFullScreen(
          status: !isFullScreen,
          inAppFullScreen: true,
        ),
      ),
    };

    final isNotFileSource = !plPlayerController.isFileSource;

    final expandedControls = isFullScreen || plPlayerController.isDesktopPip;
    if (portrait) {
      return PortraitPlayerActions(
        play: progressWidget(.playOrPause),
        fullscreen: progressWidget(.fullscreen),
        time: progressWidget(.time, compact: true),
        captions: videoDetailController.subtitles.isEmpty
            ? null
            : progressWidget(.subtitle),
        speed: progressWidget(.speed),
        inlineTimeline: inlineTimeline,
        openMore: ({required captions, required speed}) => _openPortraitMore(
          context,
          controller: plPlayerController,
          video: videoDetailController,
          captionChoice: captions
              ? progressWidget(.subtitle, inMore: true)
              : null,
          speedChoice: speed ? progressWidget(.speed, inMore: true) : null,
          translationChoice: isNotFileSource
              ? progressWidget(.aiTranslate, inMore: true)
              : null,
          resolutionChoice: plPlayerController.isAnim
              ? progressWidget(.superResolution, inMore: true)
              : null,
          previous: hasEpisodes ? () => skipEpisode(previous: true) : null,
          next: hasEpisodes ? () => skipEpisode(previous: false) : null,
          episodes: hasEpisodes && showEpisodes != null ? openEpisodes : null,
          chapters: showViewPoints,
        ),
      );
    }
    final middle = <BottomControlType>[
      .time,
      if (hasEpisodes) .skip,
      if (isNotFileSource && plPlayerController.showDmChart) .dmChart,
      if (plPlayerController.isAnim) .superResolution,
      if (plPlayerController.showViewPoints) .viewPoints,
      if (hasEpisodes) .episode,
      if (expandedControls) .fit,
      if (isNotFileSource) .aiTranslate,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = !expandedControls && constraints.maxWidth < 480;
        final play = progressWidget(.playOrPause);
        final fullscreen = progressWidget(.fullscreen);
        final bar = PlayerControlBar(
          compact: compact,
          children: [
            if (!compact) play,
            for (final type in middle) progressWidget(type, compact: compact),
            if (compact)
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  progressWidget(.subtitle),
                  progressWidget(.speed, compact: true),
                ],
              )
            else ...[
              progressWidget(.subtitle),
              progressWidget(.speed),
              if (isNotFileSource && expandedControls) progressWidget(.qa),
              if (!plPlayerController.isDesktopPip) fullscreen,
            ],
          ],
        );
        // Only the middle may wrap; keep both primary actions at the edges.
        return compact
            ? Row(
                children: [
                  play,
                  Expanded(child: bar),
                  fullscreen,
                ],
              )
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: bar,
              );
      },
    );
  }
}
