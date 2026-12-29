// Copy to test/visual_5681/ in a disposable, dependency-ready project.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/custom_toast.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart' as pull;
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/pendant_avatar.dart';
import 'package:PiliPlus/common/widgets/video_card/horizontal_layout.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_h.dart';
import 'package:PiliPlus/common/widgets/video_popup_menu.dart';
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/pages/search_panel/all/controller.dart';
import 'package:PiliPlus/pages/search_panel/all/view.dart';
import 'package:PiliPlus/pages/search_panel/all/widgets/activity.dart';
import 'package:PiliPlus/pages/search_panel/pgc/widgets/item.dart';
import 'package:PiliPlus/pages/search_result/view.dart';
import 'package:PiliPlus/router/video_detail_route.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'support/visual_host.dart';

dio.ResponseBody _json(Object data) => dio.ResponseBody.fromString(
  jsonEncode({'code': 0, 'data': data}),
  200,
  headers: {
    dio.Headers.contentTypeHeader: ['application/json'],
  },
);

class _Call {
  _Call(this.path, this.order, this.page, this.type);
  final String path, order, type;
  final int page;
  final response = Completer<dio.ResponseBody>();
  void send(
    String tag, {
    bool mixed = false,
    bool empty = false,
    int videoCount = 30,
    String? csrf,
  }) {
    final videos = List.generate(
      empty ? 0 : videoCount,
      (i) => {
        'type': 'video',
        'id': 100 + i,
        'aid': 100 + i,
        'bvid': IdUtils.av2bv(100 + i),
        'title': '$tag $i 沿着<em>城市</em>的水岸，发现日常里的另一种风景',
        'pic': visualImage(i),
        'upic': visualImage(i + 1),
        'author': '水岸观察室',
        'mid': 42 + i,
        'pubdate': visualTimestamp,
        'senddate': visualTimestamp,
        'duration': '08:08',
        'play': 102400 + i,
        'danmaku': 640 + i,
        'description': 'fixture',
      },
    );
    void complete(dio.ResponseBody body) {
      if (csrf != null) {
        body.headers['set-cookie'] = [
          'bili_jct=$csrf; Domain=.bilibili.com; Path=/',
        ];
      }
      response.complete(body);
    }

    complete(
      _json({
        'numResults': videos.length,
        'result': path == Api.searchAll
            ? [
                if (mixed) ...[
                  {
                    'result_type': 'activity',
                    'data': [
                      {
                        'id': 1,
                        'url': 'https://live.bilibili.com/1',
                        'cover': visualImage(2),
                        'title': '城市',
                      },
                    ],
                  },
                  {
                    'result_type': 'bili_user',
                    'data': [
                      {
                        'mid': 33,
                        'uname': '水岸观察室',
                        'upic': visualImage(3),
                        'level': 4,
                        'fans': 10,
                        'videos': 30,
                      },
                    ],
                  },
                  {
                    'result_type': 'media_bangumi',
                    'data': [_season],
                  },
                ],
                {'result_type': 'video', 'data': videos},
              ]
            : type == 'media_bangumi'
            ? List.filled(30, _season)
            : videos,
      }),
    );
  }
}

final _season = {
  'season_id': 17,
  'title': '城市',
  'cover': visualImage(1),
  'season_type_name': '番剧',
  'media_score': {'score': 8.0},
  'pubtime': visualTimestamp,
};

class _Local implements dio.HttpClientAdapter {
  // AnonymousAccount initializes once per isolate, not once per menu.
  static bool pendingAnonymousInit = false;

  final calls = <_Call>[];
  void Function(dio.RequestOptions)? onSearch;
  final unexpected = <String>[];
  int lookups = 0;
  @override
  Future<dio.ResponseBody> fetch(
    dio.RequestOptions opts,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) {
    if (pendingAnonymousInit &&
        opts.method == 'GET' &&
        opts.extra['account'] is NoAccount &&
        opts.uri.toString() ==
            '${HttpString.apiBaseUrl}/x/frontend/finger/spi') {
      pendingAnonymousInit = false;
      return Future.value(_json({'b_3': 'fixture-3', 'b_4': 'fixture-4'}));
    }
    if (opts.path == Api.ab2c) {
      lookups++;
      return Future.value(
        _json([
          {'cid': 725},
        ]),
      );
    }
    if ((opts.path != Api.searchAll && opts.path != Api.searchByType) ||
        calls.length >= 6) {
      unexpected.add(opts.path);
      throw StateError('non-fixture request');
    }
    final q = opts.queryParameters;
    final c = _Call(
      opts.path,
      q['order']?.toString() ?? '',
      int.parse(q['page'].toString()),
      q['search_type'].toString(),
    );
    calls.add(c);
    onSearch?.call(opts);
    return c.response.future;
  }

  @override
  void close({bool force = false}) {}
}

Future<void> _frames(WidgetTester t) async {
  await t.pump(Duration.zero);
  await t.pump(const Duration(milliseconds: 350));
  await t.pump(Duration.zero);
  expectVisualLayout(t);
}

Future<_Local> _open(
  WidgetTester t,
  double width,
  double scale,
  Brightness mode,
  bool oled, {
  double cardWidth = 240,
  Future<void> Function(_Local)? beforeSearch,
}) async {
  await GStorage.setting.putAll({
    SettingBoxKey.smallCardWidth: cardWidth,
    SettingBoxKey.retryCount: 0,
  });
  await GStorage.localCache.putAll({
    LocalCacheKey.timeStamp: DateTime.now().millisecondsSinceEpoch,
    LocalCacheKey.mixinKey: 'synthetic-test-only',
  });
  Request();
  final previous = Request.dio.httpClientAdapter;
  final stub = _Local();
  Request.dio.httpClientAdapter = stub;
  addTearDown(() {
    Request.dio.httpClientAdapter = previous;
    expect(stub.unexpected, isEmpty);
  });
  if (beforeSearch != null) await beforeSearch(stub);
  Get.put(AccountService());
  await pumpVisual(
    t,
    home: const Scaffold(),
    size: Size(width, 780),
    textScale: scale,
    brightness: mode,
    pureBlack: oled,
    reducedMotion: true,
    builder: FlutterSmartDialog.init(
      toastBuilder: CustomToast.new,
      loadingBuilder: LoadingWidget.new,
      notifyStyle: const FlutterSmartNotifyStyle(
        warningBuilder: NotifyWarning.new,
      ),
    ),
    observers: [FlutterSmartDialog.observer],
    getPages: [
      GetPage(name: '/fixture-search', page: () => const SearchResultPage()),
      GetPage(
        name: VideoDetailRoute.name,
        page: () => Scaffold(body: Text('detail ${Get.arguments['cid']}')),
      ),
    ],
  );
  expect(find.byType(FlutterSmartDialog), findsOneWidget);
  Get.toNamed('/fixture-search?keyword=city');
  await _frames(t);
  expect(stub.calls.single.path, Api.searchAll);
  return stub;
}

Rect _cover(WidgetTester t) {
  final layout = t.widget<VideoCardHLayout>(
    find.byType(VideoCardHLayout).first,
  );
  return t.getRect(find.byWidget(layout.cover).first);
}

void _expectByline(WidgetTester t, {required bool showDate}) {
  final first = find.byType(VideoCardH).first;
  const author = '水岸观察室';
  final label = '$author  ·  ${DateFormatUtils.dateFormat(visualTimestamp)}';
  final semantics = find.descendant(
    of: first,
    matching: find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label == label,
    ),
  );
  expect(semantics, findsOneWidget);
  final line = find.descendant(of: semantics, matching: find.byType(RichText));
  final paragraph = t.renderObject<RenderParagraph>(line);
  expect(paragraph.text.toPlainText(), showDate ? label : author);
  expect(paragraph.didExceedMaxLines, isFalse);
  expect(
    t.getRect(line).right,
    lessThanOrEqualTo(t.getRect(first).right + .01),
  );
}

void main() {
  registerVisualFixtures();
  for (final (w, k, mode, oled) in [
    (360.0, 1.0, Brightness.light, false),
    (320.0, 1.6, Brightness.dark, false),
    (390.0, 1.3, Brightness.dark, true),
    (520.0, 1.0, Brightness.light, false),
    (1024.0, 1.0, Brightness.light, false),
  ]) {
    testWidgets('results geometry and handoff $w', (t) async {
      final stub = await _open(t, w, k, mode, oled);
      final before = _cover(t);
      stub.calls.single.send('current');
      await _frames(t);
      expect(find.byType(VideoCardH), findsWidgets);
      final after = _cover(t);
      _expectByline(t, showDate: w != 320);
      await saveVisual(t, 'search-flow-${w.toInt()}');
      debugPrint('width=$w loading=$before loaded=$after');
      expect(after.left, closeTo(Style.pageInset(w), .01));
      expect(before, after);
      expect(
        t.getSize(find.byType(VideoPopupMenu).first),
        const Size.square(44),
      );
      final button = find.widgetWithIcon(
        IconButton,
        Icons.filter_list_outlined,
      );
      expect(t.getSize(button), const Size.square(44));
      final fixed = t.getCenter(button);
      if (find.text('评论多').hitTestable().evaluate().isEmpty) {
        await t.drag(find.text('播放多'), const Offset(-420, 0));
        await _frames(t);
      }
      expect(find.text('评论多').hitTestable(), findsOneWidget);
      expect(t.getCenter(button), fixed);
      expect(stub.calls.length, 1);
      await t.tapAt(after.center);
      await _frames(t);
      await _frames(t);
      expect(stub.lookups, 1);
      expect(find.text('detail 725'), findsOneWidget);
      Get.back();
      await _frames(t);
      await _frames(t);
      expect(find.text('detail 725', skipOffstage: false), findsNothing);
      expect(button.hitTestable(), findsOneWidget);
      expect(stub.calls.length, 1);
      expect(find.byType(VideoCardH), findsWidgets);
    });
  }
  // Complete the 3x3 matrix above, then change scale at fixed widths.
  for (final (width, scale, theme, showDate) in [
    (320, 1.6, 'light', false),
    (320, 1.6, 'oled', false),
    (390, 1.3, 'light', true),
    (390, 1.3, 'dark', true),
    (520, 1.0, 'dark', true),
    (520, 1.0, 'oled', true),
    (320, 1.0, 'dark', true),
    (390, 1.0, 'oled', true),
    (520, 1.6, 'light', true),
  ]) {
    final tag = 'byline-$theme-$width-${(scale * 10).round()}';
    testWidgets('$tag: complete date or author only', (t) async {
      final stub = await _open(
        t,
        width.toDouble(),
        scale,
        theme == 'light' ? Brightness.light : Brightness.dark,
        theme == 'oled',
      );
      stub.calls.single.send('current');
      await _frames(t);
      _expectByline(t, showDate: showDate);
      await saveVisual(t, tag);
    });
  }
  _refreshCases();
  _mixedCases();
  _navigationCase();
  for (final olderFirst in [true, false]) {
    testWidgets('production sort supersedes first page, oldFirst=$olderFirst', (
      t,
    ) async {
      final stub = await _open(t, 360, 1, Brightness.light, false);
      final sort = find.text('播放多');
      await t.tap(sort);
      await t.pump(Duration.zero);
      await t.tap(sort);
      await t.pump(Duration.zero);
      expect(stub.calls.length, 2);
      expect(stub.calls.last.order, 'click');
      expect(stub.calls.last.page, 1);
      if (olderFirst) {
        stub.calls.first.send('obsolete');
        await _frames(t);
        expect(find.byType(VideoCardH), findsNothing);
      }
      stub.calls.last.send('fresh');
      await _frames(t);
      if (!olderFirst) {
        stub.calls.first.send('obsolete');
        await _frames(t);
      }
      expect(
        t.widget<VideoCardH>(find.byType(VideoCardH).first).videoItem.title,
        startsWith('fresh'),
      );
      expect(stub.calls.length, 2);
      expect(find.text('综合 30'), findsOneWidget);
      await settleVisualImages(t);
    });
  }

  testWidgets('late unsorted search cannot undo a same-ID login or sort', (
    t,
  ) async {
    LoginAccount session(String value) => LoginAccount(
      cookieJar: BiliCookieJar.fromJson({
        'DedeUserID': '123',
        'bili_jct': value,
      }),
      buvid: 'search-fixture',
    )..activated = true;

    final old = session('old');
    final fresh = session('fresh');
    final sent = <Object?>[];
    final cookies = <Object?>[];
    final stub = await _open(
      t,
      390,
      1.3,
      Brightness.dark,
      true,
      beforeSearch: (http) async {
        // Install the production binding only after swapping in the local
        // transport. Search uses the recommend role, not the main login.
        Request.installAccountManager();
        _Local.pendingAnonymousInit = true;
        final previous = Accounts.get(AccountType.recommend);
        addTearDown(() {
          Request.dio.interceptors.remove(Request.accountManager);
          Accounts.accountMode[AccountType.recommend.index] = previous;
          _Local.pendingAnonymousInit = false;
        });
        await old.onChange();
        await Accounts.set(AccountType.recommend, old);
        http.onSearch = (request) {
          sent.add(request.extra['account']);
          cookies.add(request.headers['cookie']);
        };
      },
    );
    expect(sent.single, same(old));
    expect(cookies.single, contains('bili_jct=old'));
    await fresh.onChange();
    await t.tap(find.text('播放多'));
    await _frames(t);
    expect(stub.calls, hasLength(2));
    expect(stub.calls.last.path, Api.searchByType);
    expect(stub.calls.last.order, 'click');
    expect(sent.last, same(fresh));
    expect(cookies.last, contains('bili_jct=fresh'));
    expect(cookies.last, isNot(contains('bili_jct=old')));

    stub.calls.last.send('fresh', csrf: 'rotated');
    await _frames(t);
    expect(fresh.csrf, 'rotated');
    stub.calls.first.send('obsolete', empty: true, csrf: 'late');
    await _frames(t);
    expect(stub.calls, hasLength(2));
    expect(Accounts.get(AccountType.recommend), same(fresh));
    expect(Accounts.account.get('123'), same(fresh));
    expect(fresh.csrf, 'rotated');
    expect(old.cookieJar.toJson()['bili_jct'], 'old');
    expect(find.text('综合 30'), findsOneWidget);
    expect(
      t.widget<VideoCardH>(find.byType(VideoCardH).first).videoItem.title,
      startsWith('fresh'),
    );
    _expectByline(t, showDate: true);
    await settleVisualImages(t);
  });
}

SearchAllController _controller(WidgetTester t) {
  final panel = t.widget<SearchAllPanel>(find.byType(SearchAllPanel));
  return Get.find<SearchAllController>(tag: panel.searchType.name + panel.tag);
}

void _refreshCases() {
  for (final stale in ['success', 'empty', 'exception']) {
    for (final oldFirst in [true, false]) {
      testWidgets('pull during page 2: $stale oldFirst=$oldFirst', (t) async {
        final fixture = await _open(t, 390, 1, Brightness.light, false);
        fixture.calls.single.send('A', mixed: true);
        await _frames(t);
        final c = _controller(t);
        c.scrollController.jumpTo(c.scrollController.position.maxScrollExtent);
        await _frames(t);
        expect(fixture.calls.length, 2);
        final page = fixture.calls.last;
        expect((page.type, page.page), ('video', 2));
        c.scrollController.jumpTo(0);
        await _frames(t);
        final indicator = t.state<pull.RefreshIndicatorState>(
          find.descendant(
            of: find.byType(SearchAllPanel),
            matching: find.byType(pull.RefreshIndicator),
          ),
        );
        var finished = false;
        indicator.show().then((_) {
          finished = true;
        });
        await _frames(t);
        expect(fixture.calls.length, 3);
        final reload = fixture.calls.last;
        expect((reload.type, reload.page), ('all', 1));
        expect(finished, isFalse);
        Future<void> finishStale() async {
          if (stale == 'exception') {
            page.response.completeError(StateError('synthetic page 2'));
          } else {
            page.send('obsolete', empty: stale == 'empty');
          }
          await _frames(t);
        }

        if (oldFirst) {
          await finishStale();
          expect(c.isLoading, isTrue);
          expect(finished, isFalse);
        }
        reload.send('R', mixed: true);
        await _frames(t);
        if (!oldFirst) await finishStale();
        expect(finished, isTrue);
        expect(c.page, 2);
        expect(c.isEnd, isFalse);
        expect(c.searchUser, hasLength(1));
        expect(c.loadingState.value.data!.first.title, startsWith('R 0 '));
        c.scrollController.jumpTo(c.scrollController.position.maxScrollExtent);
        await _frames(t);
        expect(fixture.calls.length, 4);
        expect(
          (fixture.calls.last.type, fixture.calls.last.page),
          ('video', 2),
        );
        fixture.calls.last.send('B');
        await _frames(t);
        final rows = c.loadingState.value.data!;
        expect(rows, hasLength(60));
        expect(rows[30].title, startsWith('B 0 '));
        expect(c.page, 3);
        expect(fixture.calls.length, 4);
        await settleVisualImages(t);
      });
    }
  }
}

void _mixedCases() {
  for (final w in [360.0, 520.0, 1024.0]) {
    testWidgets('mixed activity author PGC and videos align $w', (t) async {
      final fixture = await _open(t, w, 1, Brightness.light, false);
      fixture.calls.single.send('mixed', mixed: true);
      await _frames(t);
      final expected = Style.pageInset(w);
      await saveVisual(t, 'search-mixed-${w.toInt()}');
      for (final type in [SearchActivityItem, SearchPgcItem]) {
        final cover = find
            .descendant(
              of: find.byType(type),
              matching: find.byType(NetworkImgLayer),
            )
            .first;
        expect(t.getTopLeft(cover).dx, closeTo(expected, .01));
      }
      expect(
        t.getTopLeft(find.byType(PendantAvatar).first).dx,
        closeTo(expected, .01),
      );
      expect(_cover(t).left, closeTo(expected, .01));
      expect(fixture.calls.length, 1);
    });
  }
}

void _navigationCase() {
  testWidgets(
    'classification roundtrip retains active sort and returns to mixed',
    (t) async {
      final fixture = await _open(t, 520, 1, Brightness.light, false);
      fixture.calls.single.send('initial');
      await _frames(t);
      await t.tap(find.text('播放多'));
      await _frames(t);
      expect(fixture.calls.last.order, 'click');
      fixture.calls.last.send('rank');
      await _frames(t);
      await _frames(t);
      await t.tap(find.text('番剧'));
      await _frames(t);
      await _frames(t);
      expect(fixture.calls.last.type, 'media_bangumi');
      fixture.calls.last.send('pgc');
      await _frames(t);
      expect(find.byType(SearchPgcItem), findsWidgets);
      await t.tap(find.text('综合 30'));
      await _frames(t);
      await _frames(t);
      expect(_controller(t).order, 'click');
      expect(fixture.calls.length, 3);
      await t.tap(find.text('默认排序'));
      await _frames(t);
      expect(fixture.calls.last.type, 'all');
      fixture.calls.last.send('reset', mixed: true);
      await _frames(t);
      await _frames(t);
      expect(find.byType(SearchActivityItem), findsOneWidget);
      expect(fixture.calls.length, 4);
      await settleVisualImages(t);
    },
  );
}

// Grid.smallCardWidth is a static final preference. Run via a separate test file.
void denseGridCases() {
  registerVisualFixtures();
  _Local.pendingAnonymousInit = true;
  for (final (w, k, columns) in [
    (333.0, 1.0, 1),
    (360.0, 1.6, 1),
    (390.0, 1.0, 1),
    (520.0, 1.6, 2),
    (1024.0, 1.0, 4),
  ]) {
    testWidgets('150 preference $w scale $k menu and header edge hits', (
      t,
    ) async {
      final fixture = await _open(
        t,
        w,
        k,
        Brightness.dark,
        false,
        cardWidth: 150,
      );
      final loading = _cover(t);
      // Four columns: keep the last row beyond the initial 250 dp cache.
      fixture.calls.single.send('dense', videoCount: columns == 4 ? 40 : 30);
      await _frames(t);
      // Same width and scale as the single-column control, less local space.
      if (w == 520) _expectByline(t, showDate: false);
      await saveVisual(t, 'search-150-${w.toInt()}');
      expect(_cover(t), loading);
      final cell = t.getRect(find.byType(VideoCardH).first);
      expect(
        cell.width,
        closeTo(
          (w - 2 * Style.pageInset(w) - 8 * (columns - 1)) / columns,
          .01,
        ),
      );
      final menu = t.getRect(find.byType(VideoPopupMenu).first);
      expect(menu.size, const Size.square(44));
      expect(menu.right, lessThanOrEqualTo(cell.right + .01));
      for (final point in [
        menu.topLeft + const Offset(4, 4),
        menu.bottomRight - const Offset(4, 4),
      ]) {
        await t.tapAt(point);
        await _frames(t);
        expect(_Local.pendingAnonymousInit, isFalse);
        expect(find.text(IdUtils.av2bv(100)), findsOneWidget);
        Get.back();
        await _frames(t);
        await _frames(t);
        expect(
          find.text(IdUtils.av2bv(100), skipOffstage: false),
          findsNothing,
        );
        expect(find.byType(VideoPopupMenu).first.hitTestable(), findsOneWidget);
        expect(fixture.lookups, 0);
      }
      final filter = t.getRect(
        find.widgetWithIcon(IconButton, Icons.filter_list_outlined),
      );
      await t.tapAt(filter.bottomRight - const Offset(4, 4));
      await _frames(t);
      await _frames(t);
      expect(find.text('发布时间'), findsOneWidget);
      Get.back();
      await _frames(t);
      await _frames(t);
      expect(find.text('发布时间', skipOffstage: false), findsNothing);
      expect(
        find
            .widgetWithIcon(IconButton, Icons.filter_list_outlined)
            .hitTestable(),
        findsOneWidget,
      );
      expect(fixture.calls.length, 1);
      expectVisualLayout(t);
    });
  }
}
