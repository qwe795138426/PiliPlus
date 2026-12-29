import 'dart:async' show StreamSubscription;
import 'dart:io' show File;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/pages/video/introduction/local/controller.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;

class LocalIntroPanel extends StatefulWidget {
  const LocalIntroPanel({
    super.key,
    this.dismissOnChanged = false,
  });

  final bool dismissOnChanged;

  @override
  State<LocalIntroPanel> createState() => _LocalIntroPanelState();
}

class _LocalIntroPanelState extends State<LocalIntroPanel> {
  late final LocalIntroController _controller;
  late final StreamSubscription _listener;

  late ColorScheme colorScheme;

  @override
  void initState() {
    super.initState();
    _controller = Get.putOrFind(
      LocalIntroController.new,
      tag: Get.arguments['heroTag'],
    );
    _listener = _controller.index.listen((_) => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = ColorScheme.of(context);
  }

  @override
  void dispose() {
    _listener.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currIndex = _controller.index.value;
    return SliverList.builder(
      itemCount: _controller.list.length,
      itemBuilder: (context, index) {
        final item = _controller.list[index];
        return _buildItem(currIndex == index, index, item);
      },
    );
  }

  Widget _buildItem(
    bool isCurr,
    int index,
    BiliDownloadEntryInfo entry,
  ) {
    final outline = colorScheme.onSurfaceVariant;
    final coverWidth = (MediaQuery.sizeOf(context).width * .36).clamp(
      96.0,
      160.0,
    );
    final cover = File(path.join(entry.entryDirPath, PathUtils.coverName));
    final cacheWidth = entry.pageData?.isCacheWidth ?? false;
    return Padding(
      padding: const .only(bottom: 2),
      child: Material(
        color: isCurr ? colorScheme.secondaryContainer : Colors.transparent,
        child: InkWell(
          onTap: () {
            if (isCurr) return;
            if (widget.dismissOnChanged) Get.back();
            _controller.playIndex(index, entry: entry);
          },
          child: Padding(
            padding: const .symmetric(
              horizontal: Style.safeSpace,
              vertical: 5,
            ),
            child: Row(
              spacing: 10,
              children: [
                Stack(
                  clipBehavior: .none,
                  children: [
                    cover.existsSync()
                        ? ClipRRect(
                            borderRadius: Style.mdRadius,
                            child: Image.file(
                              cover,
                              width: coverWidth,
                              height: coverWidth / 1.6,
                              fit: .cover,
                              cacheWidth: cacheWidth
                                  ? 160.cacheSize(context)
                                  : null,
                              cacheHeight: cacheWidth
                                  ? null
                                  : 110.cacheSize(context),
                            ),
                          )
                        : NetworkImgLayer(
                            src: entry.cover,
                            width: coverWidth,
                            height: coverWidth / 1.6,
                          ),
                    PBadge(
                      text: DurationUtils.formatDuration(
                        entry.totalTimeMilli ~/ 1000,
                      ),
                      right: 6.0,
                      bottom: 6.0,
                      type: .gray,
                    ),
                    entry.qaBadge,
                  ],
                ),
                Expanded(
                  child: Column(
                    spacing: 6,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: isCurr
                              ? colorScheme.onSecondaryContainer
                              : null,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (entry.pageData?.part case final part?)
                        if (part != entry.title)
                          Text(
                            part,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      if (entry.ep?.showTitle case final showTitle?)
                        Text(
                          showTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              entry.ownerName ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: outline),
                            ),
                          ),
                          entry.moreBtn(colorScheme),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
