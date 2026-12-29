import 'package:PiliPlus/common/motion.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/image/image_save.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/progress_bar/video_progress_indicator.dart';
import 'package:PiliPlus/common/widgets/stat/stat.dart';
import 'package:PiliPlus/common/widgets/video_card/horizontal_layout.dart';
import 'package:PiliPlus/common/widgets/video_popup_menu.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/models/horizontal_video_model.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

// 视频卡片 - 水平布局
class VideoCardH extends StatelessWidget {
  const VideoCardH({
    super.key,
    required this.videoItem,
    this.onTap,
    this.onViewLater,
    this.onRemove,
    this.insetByList = false,
  });
  final HorizontalVideoModel videoItem;
  final VoidCallback? onTap;
  final ValueChanged<int>? onViewLater;
  final VoidCallback? onRemove;
  // Search places rows on one continuous surface with a shared outer inset.
  final bool insetByList;

  void onLongPress() => imageSaveDialog(
    bvid: videoItem.bvid,
    title: videoItem.title,
    cover: videoItem.cover,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = videoItem.progress;
    return Material(
      type: .transparency,
      child: CardInkWell(
        onLongPress: onLongPress,
        onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
        onTap:
            onTap ??
            () => pushVideoH(
              context,
              videoItem,
              () => identical(
                (context.widget as VideoCardH).videoItem,
                videoItem,
              ),
            ),
        borderRadius: Style.mdRadius,
        child: VideoCardHLayout(
          flush: insetByList,
          cover: Stack(
            fit: StackFit.expand,
            children: [
              NetworkImgLayer.adaptive(
                src: videoItem.cover,
                videoCover: true,
              ),
              if (videoItem.badge case final badge?)
                PBadge(
                  fitCover: true,
                  text: badge,
                  top: 6.0,
                  right: 6.0,
                  type: switch (badge) {
                    '充电专属' => .error,
                    _ => .primary,
                  },
                ),
              if (progress != null && progress != 0) ...[
                PBadge(
                  fitCover: true,
                  text: progress == -1
                      ? '已看完'
                      : '${DurationUtils.formatDuration(progress)}/${DurationUtils.formatDuration(videoItem.duration)}',
                  right: 6,
                  bottom: 8,
                  type: .gray,
                ),
                Positioned(
                  left: 0,
                  bottom: 0,
                  right: 0,
                  child: VideoProgressIndicator(
                    color: theme.colorScheme.primary,
                    backgroundColor: theme.colorScheme.secondaryContainer,
                    progress: progress == -1
                        ? 1
                        : progress / videoItem.duration,
                  ),
                ),
              ] else if (videoItem.duration > 0)
                PBadge(
                  fitCover: true,
                  text: DurationUtils.formatDuration(
                    videoItem.duration,
                  ),
                  right: 6.0,
                  bottom: 6.0,
                  type: .gray,
                ),
            ],
          ),
          details: content(theme),
        ),
      ),
    );
  }

  Widget _byline(ThemeData theme, String date) {
    final name = videoItem.owner.name ?? '';
    final label = date.isEmpty || name.isEmpty
        ? '$name$date'
        : '$name  ·  $date';
    final style = theme.textTheme.labelMedium!.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    if (!insetByList || date.isEmpty || name.isEmpty) {
      return Text(label, maxLines: 1, overflow: .ellipsis, style: style);
    }
    // Shape the same single line Text will render. A date is all or nothing;
    // the available width belongs to this grid cell, not the screen.
    return LayoutBuilder(
      builder: (context, constraints) {
        final effective = DefaultTextStyle.of(context).style.merge(style);
        final measuredStyle = effective.copyWith(
          fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
          letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
          wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
        );
        final width = TextPainter.computeWidth(
          text: TextSpan(text: label, style: measuredStyle),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
          maxLines: 1,
        );
        return Text(
          width <= constraints.maxWidth ? label : name,
          semanticsLabel: label,
          maxLines: 1,
          overflow: .ellipsis,
          style: style,
        );
      },
    );
  }

  Widget content(ThemeData theme) {
    final date = DateFormatUtils.dateFormat(videoItem.pubdate!);
    return Column(
      crossAxisAlignment: .start,
      children: [
        Expanded(
          child: videoItem.titleList?.isNotEmpty == true
              ? Text.rich(
                  overflow: .ellipsis,
                  maxLines: 2,
                  TextSpan(
                    children: videoItem.titleList!
                        .map(
                          (e) => TextSpan(
                            text: e.text,
                            style: TextStyle(
                              fontSize: theme.textTheme.bodyMedium!.fontSize,
                              height: 1.42,
                              fontWeight: FontWeight.w500,
                              color: e.isEm
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurface,
                            ),
                          ),
                        )
                        .toList(),
                  ),
                )
              : Text(
                  videoItem.title,
                  textAlign: .start,
                  style: TextStyle(
                    fontSize: theme.textTheme.bodyMedium!.fontSize,
                    height: 1.42,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 2,
                  overflow: .ellipsis,
                ),
        ),
        if (!insetByList) const SizedBox(height: 3),
        _byline(theme, date),
        Row(
          children: [
            Expanded(
              child: videoItem.isLive == true
                  ? const SizedBox.shrink()
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: [
                          StatWidget(type: .play, value: videoItem.stat.view),
                          StatWidget(
                            type: .danmaku,
                            value: videoItem.stat.danmu,
                          ),
                        ],
                      ),
                    ),
            ),
            SizedBox.square(
              dimension: insetByList ? Style.actionExtent : 36,
              child: VideoPopupMenu(
                iconSize: 18,
                videoItem: videoItem,
                onRemove: onRemove,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

Future<void> pushVideoH(
  BuildContext context,
  HorizontalVideoModel videoItem,
  bool Function() sameItem,
) async {
  if (ModalRoute.isCurrentOf(context) == false) return;
  if (videoItem.isPugv ?? false) {
    PageUtils.viewPugv(seasonId: videoItem.seasonId);
    return;
  }

  if (videoItem.isLive ?? false) {
    if (videoItem.roomId case final roomId?) {
      PageUtils.toLiveRoom(roomId);
    }
    return;
  }

  if (videoItem.redirectUrl?.isNotEmpty == true &&
      PageUtils.viewPgcFromUri(videoItem.redirectUrl!)) {
    return;
  }

  int? cid = videoItem.cid;
  Dimension? dimension = videoItem.dimension;
  if (cid == null) {
    if (await SearchHttp.ab2cWithDimension(
          aid: videoItem.aid,
          bvid: videoItem.bvid,
        )
        case final res?) {
      if (!context.mounted ||
          !sameItem() ||
          ModalRoute.isCurrentOf(context) == false) {
        return;
      }
      cid = res.cid;
      dimension = res.dimension;
    }
  }
  if (cid != null) {
    PageUtils.toVideoPage(
      bvid: videoItem.bvid,
      cid: cid,
      cover: videoItem.cover,
      title: videoItem.title,
      dimension: dimension,
    );
  }
}
