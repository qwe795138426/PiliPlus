import 'dart:async';

import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/pages/download/download/controller.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Library extends DownloadService {
  @override
  void initDownloadList() {
    waitForInitialization = Future.value();
  }
}

class _Season extends SeasonInfo {
  _Season(int id)
    : super(id: id, index: 8, title: 's$id', cover: '', mid: 1, uname: '');

  static int comparisons = 0;
  static int hashes = 0;

  @override
  bool operator ==(Object other) {
    comparisons++;
    return super == other;
  }

  @override
  int get hashCode {
    hashes++;
    return super.hashCode;
  }
}

BiliDownloadEntryInfo _entry(
  int aid, {
  int? season,
  int part = 1,
  bool done = true,
}) => BiliDownloadEntryInfo(
  isCompleted: done,
  totalBytes: 10,
  downloadedBytes: done ? 10 : 0,
  title: 'v$aid',
  cover: 'c$part',
  preferedVideoQuality: 80,
  guessedTotalBytes: 10,
  totalTimeMilli: 1000,
  danmakuCount: 0,
  avid: aid,
  bvid: '',
  seasonInfo: season == null ? null : _Season(season),
  pageData: PageInfo(
    cid: aid * 100 + part,
    page: part,
    hasAlias: false,
    tid: 0,
  ),
)..pageDirPath = 'v$aid';

void main() {
  late DownloadService service;
  setUp(() => service = Get.put<DownloadService>(_Library()));
  tearDown(Get.reset);

  test('offline grouping does not rescan all preceding seasons', () async {
    const count = 400;
    for (final part in [2, 1]) {
      for (var i = 1; i <= count; i++) {
        service.downloadList.add(_entry(i, season: i, part: part));
      }
    }
    _Season.comparisons = _Season.hashes = 0;
    final controller = Get.put(DownloadController());
    await Future<void>.delayed(Duration.zero);
    expect(controller.seasons, hasLength(count));
    expect(
      controller.seasons.every((s) => s.pages.single.entries.length == 2),
      isTrue,
    );
    debugPrint('equal=${_Season.comparisons}, hash=${_Season.hashes}');
    expect(_Season.comparisons, lessThan(count * 8));
  });

  test('first page fallback, distinct seasons, cover and playable order survive refresh', () async {
    service.downloadList.addAll([
      _entry(5, season: 9, part: 3),
      _entry(6, season: 9),
      _entry(5, season: 7, part: 4),
      _entry(5, part: 2),
      _entry(6, part: 2),
      _entry(5, season: 9, part: 1, done: false),
    ]);
    final controller = Get.put(DownloadController());
    await Future<void>.delayed(Duration.zero);
    final groups = controller.seasons;
    expect(groups.map((s) => s.seasonInfo?.id), [9, 7, null]);
    expect(groups.first.pages.map((p) => p.pageId), ['5', '6']);
    expect(groups.first.pages.first.cover, 'c1');
    expect(groups.first.pages.first.sortKey, 1);
    expect(controller.episodes.map((e) => e.cid), [502, 503, 601, 504, 602]);
    service.downloadList.clear();
    service.flagNotifier.refresh();
    await Future<void>.delayed(Duration.zero);
    expect(controller.seasons, isEmpty);
    expect(controller.flag.value, 2);
  });

  test('closing during a pending scan discards late grouping', () async {
    final scan = Completer<void>();
    service.waitForInitialization = scan.future;
    service.downloadList.add(_entry(2));
    final controller = Get.put(DownloadController());
    Get.delete<DownloadController>();
    scan.complete();
    await Future<void>.delayed(Duration.zero);
    expect(controller.seasons, isEmpty);
    expect(controller.flag.value, 0);
  });
}
