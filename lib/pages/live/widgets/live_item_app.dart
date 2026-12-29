import 'package:PiliPlus/common/motion.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/image/image_save.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/models_new/live/live_feed_index/card_data_list_item.dart';
import 'package:PiliPlus/models_new/live/live_feed_index/feedback.dart';
import 'package:PiliPlus/pages/search/widgets/search_text.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/pages/live/widgets/live_card_layout.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

// 视频卡片 - 垂直布局
class LiveCardVApp extends StatelessWidget {
  final CardLiveItem item;
  final bool showFirstFrame;

  const LiveCardVApp({
    super.key,
    required this.item,
    this.showFirstFrame = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    void onLongPress() => imageSaveDialog(
      title: item.title,
      cover: showFirstFrame ? item.systemCover : item.cover,
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: CardInkWell(
        onTap: () => PageUtils.toLiveRoom(item.roomid),
        onLongPress: onLongPress,
        onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
        borderRadius: Style.mdRadius,
        child: Column(
          crossAxisAlignment: .start,
          children: [
            Stack(
              children: [
                AspectRatio(
                  aspectRatio: Style.aspectRatio,
                  child: NetworkImgLayer.adaptive(
                    src: showFirstFrame ? item.systemCover : item.cover,
                    borderRadius: const .vertical(top: Style.imgRadius),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: LiveCoverInfo(
                    label: item.areaName,
                    audience: item.watchedShow?.textLarge,
                  ),
                ),
              ],
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 6, 3),
                child: Column(
                  crossAxisAlignment: .start,
                  children: [
                    Expanded(
                      child: Text(
                        item.title ?? '',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.35,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 2,
                        overflow: .ellipsis,
                      ),
                    ),
                    SizedBox(
                      height: 36,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.uname ?? '',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: .ellipsis,
                            ),
                          ),
                          if (!item.feedback.isNullOrEmpty)
                            SizedBox.square(
                              dimension: 36,
                              child: IconButton(
                                tooltip: '更多',
                                padding: .zero,
                                onPressed: () => _showFeedback(context, theme),
                                icon: const Icon(
                                  Icons.more_vert_outlined,
                                  size: 18,
                                ),
                              ),
                            ),
                        ],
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

  void _showFeedback(BuildContext context, ThemeData theme) {
    Widget actionButton(Reason r) => SearchText(
      text: r.name!,
      onTap: (_) async {
        Get.back();
        SmartDialog.showLoading(msg: '正在提交');
        final res = await LiveHttp.liveFeedback(
          item.roomid!,
          r.id!,
          r.idType!,
        );
        SmartDialog.dismiss();
        if (res.isSuccess) {
          SmartDialog.showToast('提交成功');
        } else {
          res.toast();
        }
      },
    );

    final feedback = item.feedback!;
    showDialog(
      context: context,
      builder: (context) {
        return SimpleDialog(
          contentPadding: const .fromLTRB(24, 16, 24, 19),
          children: [
            for (var i in feedback) ...[
              const SizedBox(height: 5),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: i.title,
                      style: theme.textTheme.titleMedium,
                    ),
                    TextSpan(
                      text: '\n${i.subtitle}',
                      style: TextStyle(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 5),
              Wrap(
                spacing: 8.0,
                runSpacing: 8.0,
                children: i.reasons!.map(actionButton).toList(),
              ),
            ],
            const Divider(),
            Center(
              child: FilledButton.tonal(
                onPressed: Get.back,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('取消'),
              ),
            ),
          ],
        );
      },
    );
  }
}
