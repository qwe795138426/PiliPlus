part of 'view.dart';

Future<void> _openPortraitMore(
  BuildContext context, {
  required PlPlayerController controller,
  required VideoDetailController video,
  Widget? captionChoice,
  Widget? speedChoice,
  Widget? translationChoice,
  Widget? resolutionChoice,
  VoidCallback? previous,
  VoidCallback? next,
  VoidCallback? episodes,
  VoidCallback? chapters,
}) async {
  final action = await showModalBottomSheet<VoidCallback>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 480),
    builder: (sheetContext) {
      ListTile item(IconData icon, String title, VoidCallback? action) =>
          ListTile(
            minTileHeight: 48,
            leading: Icon(icon),
            title: Text(title),
            onTap: action == null
                ? null
                : () => Navigator.pop(sheetContext, action),
          );

      return SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * .68,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              const ListTile(title: Text('播放器操作')),
              Obx(
                () => ListTile(
                  leading: const Icon(Icons.schedule),
                  title: Text(
                    '${DurationUtils.formatDuration(controller.position.value)} / '
                    '${DurationUtils.formatDuration(controller.duration.value)}',
                  ),
                ),
              ),
              ?captionChoice,
              ?speedChoice,
              if (previous != null) item(Icons.skip_previous, '上一集', previous),
              if (next != null) item(Icons.skip_next, '下一集', next),
              if (episodes != null) item(Icons.list, '选集', episodes),
              if (controller.showViewPoints)
                Obx(
                  () => video.viewPointList.isEmpty
                      ? const SizedBox.shrink()
                      : Column(
                          children: [
                            item(Icons.segment, '分段信息', chapters),
                            SwitchListTile(
                              secondary: const Icon(
                                Icons.view_timeline_outlined,
                              ),
                              title: const Text('章节轨'),
                              value: video.showVP.value,
                              onChanged: (value) => video.showVP.value = value,
                            ),
                          ],
                        ),
                ),
              if (!controller.isFileSource && controller.showDmChart)
                Obx(() {
                  final trend = video.dmTrend.value?.dataOrNull;
                  if (trend == null || trend.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return SwitchListTile(
                    secondary: const Icon(Icons.show_chart),
                    title: const Text('高能进度条'),
                    value: video.showDmTrendChart.value,
                    onChanged: (value) => video.showDmTrendChart.value = value,
                  );
                }),
              ?resolutionChoice,
              ?translationChoice,
            ],
          ),
        ),
      );
    },
  );
  if (context.mounted) action?.call();
}
