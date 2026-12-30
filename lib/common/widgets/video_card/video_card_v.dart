import 'package:PiliPlus/common/motion.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/image/image_save.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/stat/stat.dart';
import 'package:PiliPlus/common/widgets/video_popup_menu.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/models/home/rcmd/result.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/dimension_ext.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

// 视频卡片 - 垂直布局
class VideoCardV extends StatefulWidget {
  final BaseRcmdVideoItemModel videoItem;
  final VoidCallback? onRemove;

  /// A token for the currently visible recommendation tab, or null when hidden.
  final Object? Function()? navigationToken;

  const VideoCardV({
    super.key,
    required this.videoItem,
    this.onRemove,
    this.navigationToken,
  });

  static const contentPadding = EdgeInsets.fromLTRB(6, 6, 6, 0);
  static const _titleHeight = 18 / 14;
  static const _menuSize = 44.0;
  static const _metadataPadding = EdgeInsets.only(top: 2, bottom: 7);
  static const _metadataGap = 1.0;

  // Size each line separately: accessibility scaling can be nonlinear.
  static double contentExtent(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final title = (scaler.scale(14) * _titleHeight).ceilToDouble();
    final owner = (scaler.scale(12) * 16 / 12).ceilToDouble();
    final metadata =
        owner + scaler.scale(18) + _metadataPadding.vertical + _metadataGap;
    return contentPadding.vertical +
        2 * title +
        (metadata < _menuSize ? _menuSize : metadata);
  }

  static final shortFormat = DateFormat('M-d');
  static final longFormat = DateFormat('yy-M-d');

  @override
  State<VideoCardV> createState() => _VideoCardVState();
}

class _VideoCardVState extends State<VideoCardV> {
  BaseRcmdVideoItemModel get videoItem => widget.videoItem;
  VoidCallback? get onRemove => widget.onRemove;

  Object? _lookup;
  Object? _lookupToken;

  @override
  void didUpdateWidget(VideoCardV oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.videoItem, widget.videoItem)) _lookup = null;
  }

  Future<void> onPushDetail(BuildContext context) async {
    if (ModalRoute.isCurrentOf(context) == false) return;
    final videoItem = widget.videoItem;
    final navigationToken = widget.navigationToken;
    final token = navigationToken?.call();
    if (navigationToken != null && token == null) return;
    switch (videoItem.goto) {
      case 'bangumi':
        PageUtils.viewPgc(epId: videoItem.param!);
        break;
      case 'av':
        var bvid = videoItem.bvid ?? IdUtils.av2bv(videoItem.aid!);
        var cid = videoItem.cid;
        Dimension? dimension;
        if (videoItem is RcmdVideoItemAppModel) {
          dimension = videoItem.uri?.dimension;
        }
        if (cid == null) {
          // One continuation per mounted card and visible tab visit. A new
          // visit can start immediately, even while the old request drains.
          if (_lookup != null && identical(token, _lookupToken)) return;
          final lookup = _lookup = Object();
          _lookupToken = token;
          try {
            final res = await SearchHttp.ab2cWithDimension(
              aid: videoItem.aid,
              bvid: bvid,
            );
            if (res == null ||
                !context.mounted ||
                !identical(_lookup, lookup) ||
                !identical(widget.videoItem, videoItem) ||
                ModalRoute.isCurrentOf(context) == false ||
                (navigationToken != null &&
                    !identical(token, navigationToken()))) {
              return;
            }
            cid = res.cid;
            dimension ??= res.dimension;
          } finally {
            if (identical(_lookup, lookup)) {
              _lookup = null;
              _lookupToken = null;
            }
          }
        }
        PageUtils.toVideoPage(
          aid: videoItem.aid,
          bvid: bvid,
          cid: cid,
          cover: videoItem.cover,
          title: videoItem.title,
          dimension: dimension,
        );
        break;
      // 动态
      case 'picture':
        try {
          PiliScheme.routePushFromUrl(videoItem.uri!);
        } catch (err) {
          SmartDialog.showToast(err.toString());
        }
        break;
      default:
        if (videoItem.uri?.isNotEmpty == true) {
          PiliScheme.routePushFromUrl(videoItem.uri!);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    void onLongPress() => imageSaveDialog(
      title: videoItem.title,
      cover: videoItem.cover,
      bvid: videoItem.bvid,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Card(
          color: ColorScheme.of(context).surfaceContainerLow,
          clipBehavior: Clip.antiAlias,
          child: CardInkWell(
            onTap: () => onPushDetail(context),
            onLongPress: onLongPress,
            onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
            borderRadius: Style.mdRadius,
            child: Column(
              crossAxisAlignment: .start,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AspectRatio(
                      aspectRatio: Style.aspectRatio,
                      child: NetworkImgLayer.adaptive(
                        src: videoItem.cover,
                        videoCover: true,
                        fadeInDuration: .zero,
                        fadeOutDuration: .zero,
                        borderRadius: const .vertical(top: Style.imgRadius),
                      ),
                    ),
                    _coverInfo(context),
                    _coverBadges(context),
                  ],
                ),
                content(context),
              ],
            ),
          ),
        ),
        if (videoItem.goto == 'av')
          Positioned(
            right: 0,
            bottom: 0,
            width: VideoCardV._menuSize,
            height: VideoCardV._menuSize,
            child: VideoPopupMenu(
              iconSize: 18,
              videoItem: videoItem,
              onRemove: onRemove,
            ),
          ),
      ],
    );
  }

  Widget _coverInfo(BuildContext context) {
    final date = videoItem is RcmdVideoItemModel
        ? DateFormatUtils.dateFormat(
            videoItem.pubdate,
            short: VideoCardV.shortFormat,
            long: VideoCardV.longFormat,
          )
        : '';
    final duration = videoItem.duration;
    if (date.isEmpty && duration <= 0) return const SizedBox.shrink();

    final style = Theme.of(context).textTheme.labelSmall!.copyWith(
      color: Colors.white,
      height: 1.2,
      fontWeight: FontWeight.w500,
    );
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, Color(0x99000000), Color(0xB3000000)],
            stops: [0, .36, 1],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 16, 6, 6),
          child: Row(
            spacing: Style.compactSpace,
            children: [
              if (date.isEmpty)
                const Spacer()
              else
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(date, style: style),
                  ),
                ),
              if (duration > 0)
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      DurationUtils.formatDuration(duration),
                      style: style,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _coverBadges(BuildContext context) {
    final badges = <Widget>[
      if (videoItem.goto == 'bangumi')
        PBadge(
          text: videoItem.pgcBadge,
          isStack: false,
          size: .small,
          type: .line_primary,
          fontSize: 9,
        ),
      if (videoItem.rcmdReason != null)
        PBadge(
          text: videoItem.rcmdReason,
          isStack: false,
          size: .small,
          type: .secondary,
        ),
      if (videoItem.goto == 'picture')
        const PBadge(
          text: '动态',
          isStack: false,
          size: .small,
          type: .line_primary,
          fontSize: 9,
        ),
      if (videoItem.isFollowed)
        const PBadge(
          text: '已关注',
          isStack: false,
          size: .small,
          type: .secondary,
        ),
    ];
    if (badges.isEmpty) return const SizedBox.shrink();
    return Positioned(
      top: 6,
      left: 6,
      right: 6,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: .min,
          spacing: 3,
          children: [
            for (final badge in badges)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: ColorScheme.of(context).surface,
                  borderRadius: const BorderRadius.all(Radius.circular(3)),
                ),
                child: badge,
              ),
          ],
        ),
      ),
    );
  }

  Widget content(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Padding(
        padding: VideoCardV.contentPadding,
        child: Column(
          crossAxisAlignment: .start,
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  videoItem.title,
                  maxLines: 2,
                  overflow: .ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    height: VideoCardV._titleHeight,
                    fontWeight: FontWeight.w500,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(
                right: videoItem.goto == 'av'
                    ? VideoCardV._menuSize - VideoCardV.contentPadding.right
                    : 0,
              ),
              child: Container(
                constraints: const BoxConstraints(
                  minHeight: VideoCardV._menuSize,
                ),
                padding: VideoCardV._metadataPadding,
                child: Column(
                  mainAxisSize: .min,
                  mainAxisAlignment: .center,
                  crossAxisAlignment: .start,
                  spacing: VideoCardV._metadataGap,
                  children: [
                    Text(
                      videoItem.owner.name.toString(),
                      maxLines: 1,
                      overflow: .ellipsis,
                      semanticsLabel: 'UP：${videoItem.owner.name}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(18),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: .min,
                          spacing: Style.compactSpace,
                          children: [
                            StatWidget(type: .play, value: videoItem.stat.view),
                            if (videoItem.goto != 'picture')
                              StatWidget(
                                type: .danmaku,
                                value: videoItem.stat.danmu,
                              ),
                          ],
                        ),
                      ),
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
}
