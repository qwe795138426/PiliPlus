import 'dart:async';

import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/download/download_info.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart'
    show BaseMultiSelectMixin;
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' show Text;

class DownloadController extends GetxController
    with BaseMultiSelectMixin<DownloadSeasonInfo> {
  final _downloadService = Get.find<DownloadService>();
  final seasons = RxList<DownloadSeasonInfo>();
  final flag = RxInt(0);

  @override
  List<DownloadSeasonInfo> get list => seasons;
  @override
  RxList<DownloadSeasonInfo> get state => seasons;

  List<BiliDownloadEntryInfo> get episodes {
    final episodes = <BiliDownloadEntryInfo>[];
    for (final seaon in seasons) {
      for (final page in seaon.pages) {
        final items = page.entries..sort(downloadEntrySort);
        final completed = items.where((e) => e.isCompleted);
        episodes.addAllIf(completed.isNotEmpty, completed);
      }
    }
    return episodes;
  }

  @override
  void onInit() {
    super.onInit();
    _loadList();
    _downloadService.flagNotifier.add(_loadList);
  }

  @override
  void onClose() {
    _downloadService.flagNotifier.remove(_loadList);
    super.onClose();
  }

  Future<void> _loadList() async {
    await _downloadService.waitForCurrentScan();
    if (isClosed) return;
    if (_downloadService.downloadList.isEmpty) {
      seasons.clear();
      flag.value++;
      return;
    }
    final list = <DownloadSeasonInfo>[];
    final bySeason = <SeasonInfo, DownloadSeasonInfo>{};
    final byFirstPage = <String, DownloadSeasonInfo>{};
    final pages = <(SeasonInfo?, String), DownloadPageInfo>{};
    for (final entry in _downloadService.downloadList) {
      final pageId = entry.pageId;
      final info = entry.seasonInfo;
      var season = info == null ? byFirstPage[pageId] : bySeason[info];
      if (season == null) {
        season = DownloadSeasonInfo(
          pageId: pageId,
          seasonInfo: info,
          pages: [],
        );
        list.add(season);
        if (info != null) bySeason[info] = season;
        // Missing metadata matches the first group headed by this page only.
        byFirstPage[pageId] ??= season;
      }
      final key = (season.seasonInfo, pageId);
      final page = pages[key];
      if (page == null) {
        final first = entry.toDownloadPageInfo(pageId, sortKey: info?.index);
        pages[key] = first;
        season.pages.add(first);
      } else {
        final sortKey = entry.sortKey;
        if (sortKey < page.sortKey) {
          page
            ..cover = entry.cover
            ..sortKey = sortKey;
        }
        page.entries.add(entry);
      }
    }
    seasons.value = list;
    flag.value++;
  }

  @override
  void onRemove() {
    showConfirmDialog(
      context: Get.context!,
      title: const Text('确定删除选中视频？'),
      onConfirm: () async {
        SmartDialog.showLoading();
        final watchProgress = GStorage.watchProgress;
        for (final season in allChecked) {
          for (final page in season.pages) {
            await watchProgress.deleteAll(
              page.entries.map((e) => e.cid.toString()),
            );
            await _downloadService.deletePage(
              pageDirPath: page.dirPath,
              refresh: false,
            );
          }
        }
        _downloadService.flagNotifier.refresh();
        if (enableMultiSelect.value) {
          rxCount.value = 0;
          enableMultiSelect.value = false;
        }
        SmartDialog.dismiss();
      },
    );
  }
}
