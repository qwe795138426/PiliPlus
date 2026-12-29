import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/download/download_info.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/pages/download/download/widgets/page.dart';
import 'package:PiliPlus/pages/download/download/widgets/season.dart';
import 'package:PiliPlus/pages/download/search/controller.dart';
import 'package:PiliPlus/pages/download/search/view.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'support/visual_host.dart';

class _Library extends DownloadService {
  @override
  void initDownloadList() {
    waitForInitialization = Future.value();
  }
}

class _Selection extends Fake
    implements BaseMultiSelectMixin<DownloadSeasonInfo> {
  @override
  final enableMultiSelect = true.obs;
  @override
  void onSelect(DownloadSeasonInfo item) => item.checked = !item.checked;
}

void main() {
  registerVisualFixtures();
  for (final mode in ['light', 'dark', 'oled']) {
    testWidgets('offline search states $mode', (t) async {
      Get.put<DownloadService>(_Library());
      final progress = ChangeNotifier();
      addTearDown(progress.dispose);
      await pumpVisual(
        t,
        home: DownloadSearchPage(progress: progress),
        size: mode == 'dark' ? const Size(744, 360) : const Size(320, 640),
        textScale: mode == 'light' ? 1 : 1.6,
        brightness: mode == 'light' ? Brightness.light : Brightness.dark,
        pureBlack: mode == 'oled',
        reducedMotion: true,
      );
      await saveVisual(t, 'offline-start-$mode');
      await t.enterText(find.byType(TextField), '城市漫步');
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pump();
      final ctr = Get.find<DownloadSearchController>();
      expect(ctr.loadingState.value.data, isEmpty);
      await saveVisual(t, 'offline-empty-$mode');
      ctr.loadingState.value = const Error('暂时无法加载内容，请稍后再试');
      await t.pump();
      await saveVisual(t, 'offline-error-$mode');
      await t.tap(find.byTooltip('清空'));
      await t.pump();
      expect(ctr.editController.text, isEmpty);
      expect(ctr.focusNode.hasFocus, isTrue);
      expectVisualLayout(t);
    });
  }
  for (final large in [false, true]) {
    testWidgets('offline shelves large: $large', (t) async {
      final service = _Library();
      final progress = ChangeNotifier();
      addTearDown(progress.dispose);
      final ctr = _Selection();
      const title = '沿着城市的水岸，发现日常里的另一种风景';
      final name = large ? '城市漫步与旅行的影像记录工作室' : '水岸';
      final entry = BiliDownloadEntryInfo(
        isCompleted: true,
        totalBytes: 12582912,
        downloadedBytes: 12582912,
        title: title,
        cover: visualImage(1),
        preferedVideoQuality: 80,
        guessedTotalBytes: 12582912,
        totalTimeMilli: 1000,
        danmakuCount: 0,
        avid: 1,
        bvid: '',
        ownerName: name,
      );
      final page = DownloadPageInfo(
        pageId: '1',
        dirPath: '',
        title: title,
        cover: entry.cover,
        sortKey: 0,
        entries: [entry],
      );
      final info = SeasonInfo(
        index: 0,
        id: 1,
        title: '风景旅行纪录片：沿着运河向北走',
        cover: visualImage(2),
        mid: 1,
        uname: name,
      );
      final season = DownloadSeasonInfo(
        seasonInfo: info,
        pageId: '1',
        pages: [page],
      );
      await pumpVisual(
        t,
        size: large ? const Size(320, 640) : const Size(390, 720),
        textScale: large ? 1.6 : 1,
        reducedMotion: true,
        home: Scaffold(
          appBar: AppBar(title: const Text('离线缓存')),
          body: Builder(
            builder: (context) => GridView(
              gridDelegate: Grid.videoCardHDelegate(
                mainAxisExtent: Grid.videoCardHeight(context),
              ),
              children: [
                PageInfoItem(
                  controller: ctr,
                  downloadService: service,
                  seasonInfo: season,
                  pageInfo: page,
                  enableMultiSelect: true,
                  progress: progress,
                  updatePageDm: (_) {},
                  updatePageSeg: (_) {},
                  updatePageVolume: (_) {},
                  updatePagePlayInfo: (_) {},
                  updatePageSeasonInfo: (_) {},
                ),
                SeasonInfoItem(
                  controller: ctr,
                  downloadService: service,
                  season: season,
                  seasonInfo: info,
                  enableMultiSelect: true,
                  progress: progress,
                  updateSeasonDm: (_) {},
                  updateSeasonSeg: (_) {},
                  updateSeasonVolume: (_) {},
                  updateSeasonPlayInfo: (_) {},
                  updateSeasonSeasonInfo: (_) {},
                ),
              ],
            ),
          ),
        ),
      );
      await saveVisual(t, 'offline-list-$large');
      final images = find.byType(NetworkImgLayer);
      expect(t.getSize(images.first), t.getSize(images.last));
      await t.tap(images.first);
      expect(season.checked, isTrue);
      await t.tap(images.last);
      expect(season.checked, isFalse);
      expectVisualLayout(t);
    });
  }
}
