import 'dart:async';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/rcmd_source.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/pages/rcmd/view.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/pages/setting/models/recommend_settings.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import '../../visual_5681/support/visual_host.dart';

typedef _Fetch = (RcmdSource, int);
const _size = 24;

class _Request {
  _Request(this.key);
  final _Fetch key;
  final answer = Completer<LoadingState<List<RcmdVideoItemModel>>>();

  void rows(int start, int count) => answer.complete(
    Success([
      for (var i = start; i < start + count; i++)
        RcmdVideoItemModel.fromJson({
          'id': i,
          'bvid': IdUtils.av2bv(i),
          'cid': i + 10000,
          'goto': 'av',
          'pic': visualImage(i),
          'title': '推荐夹具 $i',
          'duration': 48,
          'pubdate': visualTimestamp,
          'owner': {'mid': i, 'name': '测试作者'},
          'stat': {'view': 100, 'danmaku': 2},
        }),
    ]),
  );

  void fail() =>
      answer.complete(const Error('fixture: offline response failed'));
}

// Only the transport boundary is scripted. RcmdPage, the settings dialog,
// RcmdController and CommonListController dispatch and merge the real state.
class _Feed extends RcmdController {
  final requests = <_Request>[];

  @override
  Future<LoadingState> customGetData() {
    final request = _Request((rcmdSource, page));
    requests.add(request);
    return request.answer.future;
  }

  List<_Fetch> get sent => [for (final r in requests) r.key];
  List<int?>? get ids => loadingState.value.dataOrNull
      ?.cast<RcmdVideoItemModel>()
      .map((item) => item.aid)
      .toList();

  _Request? requestFor(RcmdSource source) =>
      requests.where((r) => r.key.$1 == source).firstOrNull;
}

List<int> _ids(int start, [int count = _size]) =>
    List.generate(count, (i) => start + i);

Future<_Feed> _mount(
  WidgetTester t,
  RcmdSource source, {
  bool retain = true,
}) async {
  await GStorage.setting.putAll({
    SettingBoxKey.rcmdSource: source.index,
    SettingBoxKey.enableSaveLastData: retain,
    SettingBoxKey.savedRcmdTip: true,
    SettingBoxKey.recommendCardWidth: 205.0,
  });
  final feed = _Feed();
  Get.put<RcmdController>(feed);
  await pumpVisual(
    t,
    home: Scaffold(
      appBar: AppBar(
        actions: [
          Builder(
            builder: (context) => TextButton(
              onPressed: () => (recommendSettings.first as NormalModel).onTap!(
                context,
                () {},
              ),
              child: const Text('打开来源设置'),
            ),
          ),
        ],
      ),
      body: const RcmdPage(),
    ),
    builder: FlutterSmartDialog.init(),
    observers: [FlutterSmartDialog.observer],
    size: const Size(390, 760),
    reducedMotion: true,
  );
  expect(feed.sent, [(source, 0)]);
  return feed;
}

Future<void> _frame(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 260));
  await t.pump();
  expectVisualLayout(t);
}

Future<void> _refresh(WidgetTester t, _Feed f) async {
  f.scrollController.jumpTo(0);
  await _frame(t);
  // Starts the production RefreshIndicator through its actual callback.
  unawaited(f.showRefresh());
  await _frame(t);
  await _frame(t);
}

Future<void> _bottom(WidgetTester t, _Feed f) async {
  expect(f.scrollController.position.maxScrollExtent, greaterThan(0));
  f.scrollController.jumpTo(f.scrollController.position.maxScrollExtent);
  await _frame(t);
}

Future<void> _choose(WidgetTester t, RcmdSource source) async {
  await t.tap(find.text('打开来源设置'));
  await _frame(t);
  await t.tap(find.text(source.label));
  await _frame(t);
  await t.pump(const Duration(seconds: 4)); // settle the settings toast
  await _frame(t);
  expect(GStorage.setting.get(SettingBoxKey.rcmdSource), source.index);
}

void main() {
  registerVisualFixtures();

  for (final (source, count) in [
    (RcmdSource.app, 24),
    (RcmdSource.web, 20),
    (RcmdSource.desktop, 30),
  ]) {
    testWidgets(
      '${source.name}: failed refresh followed by real grid load-more continues page',
      (t) async {
        final f = await _mount(t, source);
        f.requests.single.rows(100, count);
        await _frame(t);
        expect(f.ids, _ids(100, count));
        await _refresh(t, f);
        expect(f.sent, [(source, 0), (source, 0)]);
        f.requests.last.fail();
        await _frame(t);
        expect(f.ids, _ids(100, count));
        await _bottom(t, f);
        expect(f.requests, hasLength(3));
        final sent = f.sent;
        f.requests.last.rows(200, count);
        await _frame(t);
        expect(
          sent,
          [(source, 0), (source, 0), (source, 1)],
          reason:
              'rendered ${f.ids!.length} rows, ${f.ids!.toSet().length} unique',
        );
        expect((f.ids!.length, f.ids!.toSet().length), (count * 2, count * 2));
        expect(f.ids, [..._ids(100, count), ..._ids(200, count)]);
        expect(f.lastRefreshAt, isNull);
      },
    );
  }

  testWidgets(
    'later refresh failure restores the next page and retains the existing boundary',
    (t) async {
      final f = await _mount(t, RcmdSource.app);
      f.requests.single.rows(100, _size);
      await _frame(t);
      await _refresh(t, f);
      f.requests.last.rows(200, _size);
      await _frame(t);
      expect(f.lastRefreshAt, _size);
      expect(f.ids, [..._ids(200), ..._ids(100)]);
      // Exercise a deeper cursor directly; the three earlier cases already
      // drive the real grid's end-of-list trigger.
      final pageOne = f.onLoadMore();
      expect(f.sent.last, (RcmdSource.app, 1));
      f.requests.last.rows(300, _size);
      await pageOne;
      await _frame(t);
      await _refresh(t, f);
      expect(f.sent.last, (RcmdSource.app, 0));
      await f.onRefresh(); // concurrent refresh is still ignored
      expect(f.requests, hasLength(4));
      f.requests.last.fail();
      await _frame(t);
      final pageTwo = f.onLoadMore();
      final next = f.sent.last;
      f.requests.last.rows(400, _size);
      await pageTwo;
      await _frame(t);
      expect(
        (next, f.lastRefreshAt, f.ids!.length),
        ((RcmdSource.app, 2), _size, 4 * _size),
      );
      expect(f.ids, [..._ids(200), ..._ids(100), ..._ids(300), ..._ids(400)]);
    },
  );

  for (final lateError in [false, true]) {
    testWidgets(
      'actual source selector: ${lateError ? 'late old failure cannot reset new cursor' : 'late old success cannot fill new source'}',
      (t) async {
        final f = await _mount(t, RcmdSource.app);
        f.requests.single.rows(100, _size);
        await _frame(t);
        await _refresh(t, f);
        expect(f.sent, [(RcmdSource.app, 0), (RcmdSource.app, 0)]);
        final old = f.requests.last;
        await _choose(t, RcmdSource.web);
        final fresh = f.requestFor(RcmdSource.web);
        if (lateError && fresh != null) {
          fresh.rows(300, _size);
          await _frame(t);
          expect(f.ids, _ids(300));
        }
        if (lateError) {
          old.fail();
        } else {
          old.rows(200, _size);
        }
        await _frame(t);
        if (!lateError && fresh != null) {
          expect(f.loadingState.value, isA<Loading>());
          expect(f.isLoading, isTrue);
          fresh.rows(300, _size);
          await _frame(t);
        }
        expect(
          f.sent,
          [(RcmdSource.app, 0), (RcmdSource.app, 0), (RcmdSource.web, 0)],
          reason:
              'after the source switch, rendered list starts with ${f.ids?.firstOrNull}',
        );
        expect(f.ids, _ids(300));
        expect(f.lastRefreshAt, isNull);
        await _bottom(t, f);
        expect(f.sent.last, (RcmdSource.web, 1));
        f.requests.last.rows(400, _size);
        await _frame(t);
        expect(f.ids, [..._ids(300), ..._ids(400)]);
      },
    );
  }

  testWidgets(
    'idle source switch still replaces old rows and starts at page zero',
    (t) async {
      final f = await _mount(t, RcmdSource.app);
      f.requests.single.rows(100, _size);
      await _frame(t);
      await _choose(t, RcmdSource.desktop);
      expect(f.sent, [(RcmdSource.app, 0), (RcmdSource.desktop, 0)]);
      f.requests.last.rows(300, _size);
      await _frame(t);
      expect(f.ids, _ids(300));
      expect(f.lastRefreshAt, isNull);
    },
  );

  testWidgets('first-page failure remains retryable', (t) async {
    final f = await _mount(t, RcmdSource.web);
    f.requests.single.fail();
    await _frame(t);
    expect(f.loadingState.value, isA<Error>());
    expect(f.ids, isNull);
    final reload = f.onReload();
    expect(f.sent, [(RcmdSource.web, 0), (RcmdSource.web, 0)]);
    f.requests.last.rows(300, _size);
    await reload;
    await _frame(t);
    expect(f.ids, _ids(300));
  });

  testWidgets(
    'retention disabled: failed refresh does not keep rows or restore a stale cursor',
    (t) async {
      final f = await _mount(t, RcmdSource.web, retain: false);
      f.requests.single.rows(100, _size);
      await _frame(t);
      await _refresh(t, f);
      f.requests.last.fail();
      await _frame(t);
      expect(f.loadingState.value, isA<Error>());
      expect(f.ids, isNull);
      expect(f.page, 0);
    },
  );

  testWidgets(
    'empty successful refresh does not restore a discarded list or cursor',
    (t) async {
      final f = await _mount(t, RcmdSource.web);
      f.requests.single.rows(100, _size);
      await _frame(t);
      await _refresh(t, f);
      f.requests.last.rows(0, 0);
      await _frame(t);
      expect(f.loadingState.value, isA<Success>());
      expect(f.ids, isEmpty);
      expect(f.page, 0);
    },
  );
}
