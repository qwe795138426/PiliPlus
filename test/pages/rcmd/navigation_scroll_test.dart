import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/common/motion.dart';
import 'package:PiliPlus/common/skeleton/skeleton.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/models/model_hot_video_item.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/pages/home/controller.dart';
import 'package:PiliPlus/pages/home/view.dart';
import 'package:PiliPlus/pages/hot/controller.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/pages/rcmd/view.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/pages/setting/models/style_settings.dart';
import 'package:PiliPlus/router/video_detail_route.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter/rendering.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Feed extends RcmdController {
  final first = Completer<LoadingState>();
  bool withoutFirstCid = false;

  @override
  Future<LoadingState> customGetData() => first.future;

  void complete([Completer<LoadingState>? request]) {
    (request ?? first).complete(
      Success(
        List.generate(
          240,
          (index) => RcmdVideoItemModel.fromJson({
            'id': index + 1,
            if (index != 0 || !withoutFirstCid) 'cid': index + 101,
            'goto': 'av',
            'title': 'fixture $index',
            'duration': 60,
            'pubdate': 1600000000,
            'owner': {'mid': 42, 'name': 'author'},
            'stat': {'view': index * 10, 'danmaku': index},
          }),
        ),
      ),
    );
  }
}

class _RetryFeed extends _Feed {
  final retry = Completer<LoadingState>();
  final refreshResult = Completer<LoadingState>();
  int requests = 0;

  @override
  Future<LoadingState> customGetData() =>
      [first, retry, refreshResult][requests++].future;
}

class _Hot extends HotController {
  @override
  Future<LoadingState<List<HotVideoItemModel>>> customGetData() async =>
      const Success([]);
}

class _DelayedCidHttp implements dio.HttpClientAdapter {
  final requests = <Completer<dio.ResponseBody>>[];

  @override
  Future<dio.ResponseBody> fetch(
    dio.RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) {
    if (options.path != Api.ab2c) {
      throw StateError('Unexpected HTTP in navigation test: ${options.path}');
    }
    final request = Completer<dio.ResponseBody>();
    requests.add(request);
    return request.future;
  }

  void complete([int index = 0]) => requests[index].complete(
    dio.ResponseBody.fromString(
      '{"code":0,"data":[{"cid":991}]}',
      200,
      headers: {
        dio.Headers.contentTypeHeader: ['application/json'],
      },
    ),
  );

  @override
  void close({bool force = false}) {}
}

Future<_DelayedCidHttp> _tabbedHome(
  WidgetTester tester, {
  bool mainTabBarView = false,
}) async {
  await tester.binding.setSurfaceSize(const Size(420, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await GStorage.setting.putAll({
    SettingBoxKey.autoUpdate: false,
    SettingBoxKey.enableSearchWord: false,
    SettingBoxKey.checkDynamic: false,
    SettingBoxKey.mainTabBarView: mainTabBarView,
    SettingBoxKey.navBarSort: [
      NavigationBarType.home.index,
      NavigationBarType.mine.index,
    ],
    SettingBoxKey.tabBarSort: [HomeTabType.rcmd.index, HomeTabType.hot.index],
  });
  Get.put<AccountService>(AccountService());
  final main = Get.put(MainController());
  final feed = _Feed()..withoutFirstCid = true;
  Get
    ..put<RcmdController>(feed)
    ..put<HotController>(_Hot());
  Request();
  final oldAdapter = Request.dio.httpClientAdapter;
  final http = _DelayedCidHttp();
  Request.dio.httpClientAdapter = http;
  addTearDown(() => Request.dio.httpClientAdapter = oldAdapter);
  await tester.pumpWidget(
    GetMaterialApp(
      defaultTransition: Transition.noTransition,
      initialRoute: '/',
      getPages: [
        GetPage(
          name: '/',
          page: () => Scaffold(
            body: mainTabBarView
                ? TabBarView(
                    controller: main.controller,
                    physics: const NeverScrollableScrollPhysics(),
                    children: const [
                      HomePage(),
                      Center(child: Text('我的页面')),
                    ],
                  )
                : PageView(
                    controller: main.controller,
                    physics: const NeverScrollableScrollPhysics(),
                    children: const [
                      HomePage(),
                      Center(child: Text('我的页面')),
                    ],
                  ),
            bottomNavigationBar: Row(
              children: [
                TextButton(
                  onPressed: () => main.setIndex(0),
                  child: const Text('首页导航'),
                ),
                TextButton(
                  onPressed: () => main.setIndex(1),
                  child: const Text('我的导航'),
                ),
              ],
            ),
          ),
        ),
        GetPage(
          name: VideoDetailRoute.name,
          page: () => Scaffold(body: Text('cid ${Get.arguments['cid']}')),
        ),
      ],
    ),
  );
  feed.complete();
  await tester.pumpAndSettle();
  return http;
}

Future<_Feed> _home(
  WidgetTester tester, {
  Transition transition = Transition.native,
  bool reduced = false,
  bool loading = false,
  bool listWidthSettings = false,
  _Feed? fixture,
  Widget Function()? detail,
}) async {
  await tester.binding.setSurfaceSize(Size(listWidthSettings ? 416 : 420, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final feed = fixture ?? _Feed();
  Get.put<RcmdController>(feed);
  await tester.pumpWidget(
    GetMaterialApp(
      defaultTransition: transition,
      builder: (context, child) {
        if (listWidthSettings) {
          child = FlutterSmartDialog.init()(context, child);
        }
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: child!,
        );
      },
      initialRoute: '/',
      getPages: [
        GetPage(
          name: '/',
          page: () => const Scaffold(body: RcmdPage()),
        ),
        GetPage(
          name: VideoDetailRoute.name,
          page:
              detail ??
              () => Scaffold(
                body: Text('cid ${Get.arguments['cid']}'),
              ),
        ),
      ],
    ),
  );
  if (!loading) {
    feed.complete();
    await tester.pumpAndSettle();
  }
  return feed;
}

double _opacity(WidgetTester tester) => tester
    .widget<SliverFadeTransition>(
      find.descendant(
        of: find.byType(SliverLoadReveal),
        matching: find.byType(SliverFadeTransition),
      ),
    )
    .opacity
    .value;

RenderSliverGrid _recommendationGrid(WidgetTester tester) =>
    tester.renderObject<RenderSliverGrid>(
      find.byWidgetPredicate((widget) => widget is SliverGrid),
    );

void _expectColumns(WidgetTester tester, int count) {
  final grid = _recommendationGrid(tester);
  expect(grid.constraints.crossAxisExtent, 400);
  final layout = grid.gridDelegate.getLayout(
    grid.constraints,
  ) as SliverGridRegularTileLayout;
  expect(layout.crossAxisCount, count);
}

int _leadingGridIndex(WidgetTester tester) {
  final grid = _recommendationGrid(tester);
  return grid.gridDelegate
      .getLayout(grid.constraints)
      .getMinChildIndexForScrollOffset(grid.constraints.scrollOffset);
}

Future<void> _saveListWidth(
  WidgetTester tester, {
  double? home,
  double? other,
}) async {
  final saved = Completer<void>();
  unawaited(
    Navigator.of(tester.element(find.byType(RcmdPage))).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () {
              final setting = styleSettings
                  .whereType<NormalModel>()
                  .singleWhere(
                    (item) => item.title == '列表宽度（dp）限制',
                  );
              setting.onTap!(context, saved.complete);
            },
            child: const Text('调整列宽'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('调整列宽'));
  await tester.pumpAndSettle();
  if (home != null) {
    tester.widget<Slider>(find.byType(Slider).first).onChanged!(home);
  }
  if (other != null) {
    tester.widget<Slider>(find.byType(Slider).last).onChanged!(other);
  }
  await tester.pump();
  await tester.tap(find.text('确定'));
  await tester.pumpAndSettle();
  expect(saved.isCompleted, isTrue);
  Navigator.of(tester.element(find.text('调整列宽'))).pop();
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    appSupportDirPath = Directory.systemTemp.path;
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.userInfo = await Hive.openBox('userInfo', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  tearDown(Get.reset);

  testWidgets(
    'initial recommendation failure offers retry; refresh keeps an existing feed',
    (tester) async {
      final feed = _RetryFeed();
      await _home(tester, loading: true, reduced: true, fixture: feed);
      expect(feed.enableSaveLastData, isTrue);
      feed.first.complete(const Error('synthetic failure'));
      await tester.pump();
      expect(find.text('点击重试'), findsOneWidget);
      await tester.tap(find.text('点击重试'));
      await tester.pump();
      expect(feed.requests, 2);
      feed.complete(feed.retry);
      await tester.pumpAndSettle();
      expect(find.text('fixture 0'), findsOneWidget);
      final response = feed.loadingState.value.data;
      final refreshing = feed.onRefresh();
      feed.refreshResult.complete(const Error('synthetic refresh failure'));
      await refreshing;
      await tester.pumpAndSettle();
      expect(feed.loadingState.value.data, same(response));
      expect(find.text('点击重试'), findsNothing);
    },
  );

  testWidgets('saved home width reflows the mounted recommendation feed', (
    tester,
  ) async {
    await GStorage.setting.putAll({
      SettingBoxKey.recommendCardWidth: 150.0,
      SettingBoxKey.smallCardWidth: 240.0,
    });
    addTearDown(
      () => GStorage.setting.deleteAll([
        SettingBoxKey.recommendCardWidth,
        SettingBoxKey.smallCardWidth,
      ]),
    );
    final feed = await _home(tester, listWidthSettings: true);
    final state = tester.state(find.byType(RcmdPage));
    final scroll = feed.scrollController.position;
    final response = feed.loadingState.value.data;
    _expectColumns(tester, 3);
    feed.scrollController.jumpTo(600);
    await tester.pumpAndSettle();

    final grid = _recommendationGrid(tester);
    final delegate = grid.gridDelegate;
    final anchor = _leadingGridIndex(tester);
    final offset = scroll.pixels;
    await _saveListWidth(tester, other: 500);
    expect(Pref.smallCardWidth, 500);
    expect(Pref.recommendCardWidth, 150);
    _expectColumns(tester, 3);
    expect(scroll.pixels, offset);
    expect(grid.gridDelegate, same(delegate));

    await _saveListWidth(tester, home: 500);
    expect(Pref.recommendCardWidth, 500);
    expect(Pref.smallCardWidth, 500);
    expect(tester.state(find.byType(RcmdPage)), same(state));
    expect(Get.find<RcmdController>(), same(feed));
    expect(feed.loadingState.value.data, same(response));
    expect(feed.scrollController.position, same(scroll));
    _expectColumns(tester, 1);
    expect(_recommendationGrid(tester), same(grid));
    expect(_leadingGridIndex(tester), anchor);

    await _saveListWidth(tester, home: 150);
    _expectColumns(tester, 3);
    expect(_leadingGridIndex(tester), anchor);
    expect(scroll.pixels, closeTo(offset, 0.001));
  });

  testWidgets('recommendation skeleton reads and follows the home width', (
    tester,
  ) async {
    await GStorage.setting.putAll({
      SettingBoxKey.recommendCardWidth: 500.0,
      SettingBoxKey.smallCardWidth: 150.0,
    });
    addTearDown(
      () => GStorage.setting.deleteAll([
        SettingBoxKey.recommendCardWidth,
        SettingBoxKey.smallCardWidth,
      ]),
    );
    final feed = await _home(
      tester,
      listWidthSettings: true,
      loading: true,
      reduced: true,
    );
    _expectColumns(tester, 1);
    await _saveListWidth(tester, home: 150);
    _expectColumns(tester, 3);
    feed.complete();
    await tester.pumpAndSettle();
    _expectColumns(tester, 3);
    expect(feed.scrollController.offset, 0);
  });

  for (final selection in [
    'stay',
    'hot',
    'mine',
    'hot-return',
    'mine-return',
  ]) {
    testWidgets('missing CID respects navigation selection: $selection', (
      tester,
    ) async {
      final http = await _tabbedHome(tester);
      final card = tester.widget<VideoCardV>(
        find.ancestor(
          of: find.text('fixture 0'),
          matching: find.byType(VideoCardV),
        ),
      );
      expect(card.videoItem.cid, isNull);
      expect(card.navigationToken!(), isNotNull);
      await tester.tap(find.text('fixture 0'));
      await tester.pumpAndSettle();
      expect(http.requests, hasLength(1));
      if (selection.startsWith('hot')) {
        await tester.tap(find.text('热门'));
        await tester.pumpAndSettle();
        if (selection.endsWith('return')) {
          await tester.tap(find.text('推荐'));
          await tester.pumpAndSettle();
        }
      } else if (selection.startsWith('mine')) {
        await tester.tap(find.text('我的导航'));
        await tester.pumpAndSettle();
        expect(find.text('我的页面'), findsOneWidget);
        if (selection.endsWith('return')) {
          await tester.tap(find.text('首页导航'));
          await tester.pumpAndSettle();
        }
      }
      http.complete();
      await tester.pumpAndSettle();
      if (selection == 'stay') {
        expect(find.text('cid 991'), findsOneWidget);
        expect(Get.currentRoute, VideoDetailRoute.name);
      } else {
        expect(find.text('cid 991'), findsNothing);
        expect(Get.currentRoute, '/');
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('main TabBarView rejects CID after switching to mine', (
    tester,
  ) async {
    final http = await _tabbedHome(tester, mainTabBarView: true);
    await tester.tap(find.text('fixture 0'));
    await tester.pumpAndSettle();
    expect(http.requests, hasLength(1));
    await tester.tap(find.text('我的导航'));
    await tester.pumpAndSettle();
    expect(find.text('我的页面'), findsOneWidget);
    http.complete();
    await tester.pumpAndSettle();
    expect(find.text('cid 991'), findsNothing);
    expect(Get.currentRoute, '/');
  });

  testWidgets('swiping to hot rejects the late CID', (tester) async {
    final http = await _tabbedHome(tester);
    await tester.tap(find.text('fixture 0'));
    await tester.pumpAndSettle();
    expect(http.requests, hasLength(1));
    await tester.timedDrag(
      find.byType(RcmdPage),
      const Offset(-330, 0),
      const Duration(milliseconds: 350),
    );
    await tester.pumpAndSettle();
    expect(Get.find<HomeController>().tabController.index, 1);
    http.complete();
    await tester.pumpAndSettle();
    expect(find.text('cid 991'), findsNothing);
    expect(Get.currentRoute, '/');
  });

  testWidgets('same missing CID: one request, one route, deliberate revisit', (
    tester,
  ) async {
    final http = await _tabbedHome(tester);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('fixture 0'));
      await tester.pumpAndSettle();
    }
    expect(http.requests, hasLength(1));
    http.complete();
    await tester.pumpAndSettle();
    expect(find.text('cid 991'), findsOneWidget);
    Get.back();
    await tester.pumpAndSettle();
    expect(Get.currentRoute, '/');
    expect(find.text('cid 991'), findsNothing);
    await tester.tap(find.text('fixture 0'));
    await tester.pumpAndSettle();
    expect(http.requests, hasLength(2));
    http.complete(1);
    await tester.pumpAndSettle();
    expect(find.text('cid 991'), findsOneWidget);
  });

  testWidgets('two visits: late CID after quick back cannot reopen detail', (
    tester,
  ) async {
    final http = await _tabbedHome(tester);
    for (final label in ['fixture 0', '热门', '推荐', 'fixture 0']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(http.requests, hasLength(2));
    http.complete(1);
    await tester.pumpAndSettle();
    expect(find.text('cid 991'), findsOneWidget);
    Get.back();
    await tester.pumpAndSettle();
    http.complete(0);
    await tester.pumpAndSettle();
    expect(Get.currentRoute, '/');
    expect(find.text('cid 991'), findsNothing);
  });

  testWidgets('distinct cards still resolve independently but open one route', (
    tester,
  ) async {
    final http = await _tabbedHome(tester);
    final second = find.ancestor(
      of: find.text('fixture 1'),
      matching: find.byType(VideoCardV),
    );
    tester.widget<VideoCardV>(second).videoItem.cid = null;
    for (final i in [0, 1]) {
      await tester.tap(find.text('fixture $i'));
      await tester.pumpAndSettle();
    }
    expect(http.requests, hasLength(2));
    http
      ..complete(0)
      ..complete(1);
    await tester.pumpAndSettle();
    expect(find.text('cid 991'), findsOneWidget);
    Get.back();
    await tester.pumpAndSettle();
    expect(Get.currentRoute, '/');
    expect(find.text('cid 991'), findsNothing);
  });

  testWidgets('real card honors slide and quick back keeps the feed offset', (
    tester,
  ) async {
    final feed = await _home(tester, transition: .rightToLeft);
    feed.scrollController.jumpTo(600);
    await tester.pump();
    final card = find.byType(VideoCardV).hitTestable().first;
    final cid = tester.widget<VideoCardV>(card).videoItem.cid;
    await tester.tap(card);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 55));
    final route = Get.routing.route! as VideoDetailRoute;
    expect(route.transitionDuration, AppMotion.reveal);
    expect(route.reverseTransitionDuration, AppMotion.feedback);
    expect(
      tester.getTopLeft(find.text('cid $cid')).dx,
      inExclusiveRange(0, 420),
    );
    Get.back();
    await tester.pump();
    await tester.pump(AppMotion.feedback);
    await tester.pumpAndSettle();
    expect(find.text('cid $cid'), findsNothing);
    expect(Get.currentRoute, '/');
    expect(feed.scrollController.offset, 600);
    expect(_opacity(tester), 1);
    expect(Get.defaultTransition, Transition.rightToLeft);
  });

  testWidgets('late detail data cannot restart a reveal during pop', (
    tester,
  ) async {
    final loading = ValueNotifier(true);
    addTearDown(loading.dispose);
    await _home(
      tester,
      detail: () => Scaffold(
        body: ValueListenableBuilder(
          valueListenable: loading,
          builder: (_, value, _) => CustomScrollView(
            slivers: [
              SliverLoadReveal(
                loading: value,
                sliver: SliverToBoxAdapter(
                  child: Text(value ? 'loading' : 'ready'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('fixture 0'));
    await tester.pumpAndSettle();
    expect(find.text('loading'), findsOneWidget);
    Get.back();
    loading.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('ready'), findsOneWidget);
    final detail = find.ancestor(
      of: find.text('ready'),
      matching: find.byType(SliverFadeTransition),
    );
    expect(tester.widget<SliverFadeTransition>(detail).opacity.value, 1);
    await tester.pumpAndSettle();
    expect(Get.currentRoute, '/');
  });

  for (final reduced in [false, true]) {
    testWidgets('instant navigation and replacement (reduced=$reduced)', (
      tester,
    ) async {
      final selected = reduced ? Transition.fadeIn : Transition.noTransition;
      await _home(tester, transition: selected, reduced: reduced);
      await tester.tap(find.text('fixture 0'));
      await tester.pump();
      final route = Get.routing.route! as VideoDetailRoute;
      expect(route.transitionDuration, Duration.zero);
      expect(route.reverseTransitionDuration, Duration.zero);
      expect(route.animation!.isCompleted, isTrue);
      expect(find.text('cid 101'), findsOneWidget);
      PageUtils.toVideoPage(aid: 1, cid: 202, off: true);
      await tester.pumpAndSettle();
      expect(find.text('cid 202'), findsOneWidget);
      Get.back();
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/');
      expect(Get.defaultTransition, selected);
    });
  }

  testWidgets('reduced motion stops shimmer and skips loading fade', (
    tester,
  ) async {
    final feed = await _home(tester, reduced: true, loading: true);
    expect(find.byType(Skeleton), findsWidgets);
    expect(find.byType(ShaderMask), findsNothing);
    await tester.pumpAndSettle();
    feed.complete();
    await tester.pump();
    await tester.pump();
    expect(find.byType(VideoCardV), findsWidgets);
    expect(_opacity(tester), 1);
  });

  testWidgets('fixed scroll: 240 cards, one reveal, bounded live children', (
    tester,
  ) async {
    final feed = await _home(tester, loading: true);
    expect(find.byType(ShaderMask), findsWidgets);
    feed.complete();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(_opacity(tester), inExclusiveRange(.72, 1));
    await tester.pumpAndSettle();
    final first = tester.element(find.text('fixture 0'));
    var peak = 0;
    for (final step in [
      for (var i = 1; i <= 48; i++) i,
      for (var i = 47; i >= 0; i--) i,
    ]) {
      feed.scrollController.jumpTo(step * 360.0);
      await tester.pump(const Duration(milliseconds: 16));
      final count = find
          .byType(VideoCardV, skipOffstage: false)
          .evaluate()
          .length;
      if (count > peak) peak = count;
      expect(count, inInclusiveRange(1, 20));
      expect(_opacity(tester), 1);
      if (step == 48) {
        expect(first.mounted, isFalse);
        feed.loadingState.refresh();
        await tester.pump();
        expect(_opacity(tester), 1);
      }
    }
    await tester.pumpAndSettle();
    expect(find.text('fixture 0'), findsOneWidget);
    expect(feed.scrollController.offset, 0);
    for (final cover in tester.widgetList<NetworkImgLayer>(
      find.byType(NetworkImgLayer),
    )) {
      expect(cover.fadeInDuration, Duration.zero);
      expect(cover.fadeOutDuration, Duration.zero);
    }
    debugPrint('Fixed scroll: 96 steps, peak $peak mounted cards');
  });
}
