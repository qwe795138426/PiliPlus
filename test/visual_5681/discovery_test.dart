import 'dart:typed_data';

import 'package:PiliPlus/common/skeleton/video_card_v.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/models_new/history/list.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/pages/fav/video/widgets/item.dart';
import 'package:PiliPlus/pages/history/widgets/item.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_h.dart';
import 'package:PiliPlus/models_new/live/live_follow/item.dart';
import 'package:PiliPlus/models_new/live/live_search/room_item.dart';
import 'package:PiliPlus/pages/live_follow/widgets/live_item_follow.dart';
import 'package:PiliPlus/pages/live_search/widgets/live_search_room.dart';
import 'package:PiliPlus/pages/search_panel/live/widgets/item.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/pages/home/view.dart';
import 'package:PiliPlus/models/common/dynamic/up_panel_position.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/models/dynamics/up.dart';
import 'package:PiliPlus/pages/dynamics/controller.dart';
import 'package:PiliPlus/pages/dynamics/widgets/up_panel.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/models_new/live/live_feed_index/card_data_list_item.dart';
import 'package:PiliPlus/pages/dynamics/widgets/author_panel.dart';
import 'package:PiliPlus/pages/dynamics/widgets/dynamic_panel.dart';
import 'package:PiliPlus/pages/live/widgets/live_item_app.dart';
import 'package:PiliPlus/pages/live/widgets/live_card_layout.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/grid.dart' show Grid;
import 'package:PiliPlus/pages/rcmd/view.dart';
import 'package:PiliPlus/pages/search/view.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'support/visual_host.dart';

class _Selection extends Fake implements MultiSelectBase<HistoryItemModel> {
  @override
  final enableMultiSelect = false.obs;
  @override
  void onSelect(HistoryItemModel item) => item.checked = !item.checked;
}

class _FeedController extends Fake implements DynamicsController {
  _FeedController(this.upPanelPosition);
  @override
  final UpPanelPosition upPanelPosition;
  @override
  final scrollController = ScrollController();
  @override
  final accountService = AccountService()..face.value = visualImage(0);
  @override
  bool showLiveUp = true;
  @override
  int currentMid = -1;
  @override
  void onSelectUp(int mid) => currentMid = mid;
}

class _DiscoveryHttp implements dio.HttpClientAdapter {
  final unexpected = <String>[];

  @override
  Future<dio.ResponseBody> fetch(
    dio.RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    if (options.path == '/x/frontend/finger/spi') {
      return dio.ResponseBody.fromString(
        '{"code":0,"data":{"b_3":"fixture-3","b_4":"fixture-4"}}',
        200,
        headers: {
          dio.Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (options.path == '/x/web-interface/nav') {
      return dio.ResponseBody.fromString(
        '{"code":0,"data":{"isLogin":false,"mid":0,"uname":"","face":""}}',
        200,
        headers: {
          dio.Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    unexpected.add(options.path);
    throw StateError('Unexpected discovery HTTP: ${options.path}');
  }

  @override
  void close({bool force = false}) {}
}

// These fixtures only exercise production widgets. Controllers that normally
// call a service are replaced by local responses below; no URL leaves the test.

Widget _page(Widget child) => Scaffold(
  body: SafeArea(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: child,
    ),
  ),
);

RcmdVideoItemModel _recommendation(int index) => RcmdVideoItemModel.fromJson({
  'id': 42 + index,
  'bvid': 'BV1fixture0$index',
  'cid': 1 + index,
  'goto': 'av',
  'uri': 'bilibili://video/${42 + index}',
  'pic': visualImage(index),
  'title': index == 0 ? '沿着城市的水岸，发现日常里的另一种风景' : '把一段普通的路，走成值得收藏的城市观察记录 $index',
  'duration': 488 + index * 31,
  'pubdate': visualTimestamp,
  'owner': {'mid': 42 + index, 'name': index == 0 ? '水岸观察室' : '沿途记录'},
  'stat': {'view': 125600 + index * 800, 'danmaku': 862 + index * 12},
  'is_followed': index == 1 ? 1 : 0,
  'rcmd_reason': index == 0 ? {'content': '编辑精选'} : null,
});

SearchVideoItemModel _searchVideo(int index) {
  final item = SearchVideoItemModel.fromJson({
    'id': 100 + index,
    'aid': 100 + index,
    'bvid': 'BV1search0$index',
    'title': index == 0
        ? '搜索结果中的长标题：沿河步行与清晨光线的完整记录'
        : '从城市边缘出发，寻找一条可以慢慢走完的路 $index',
    'description': 'fixture',
    'pic': visualImage(index + 1),
    'pubdate': visualTimestamp,
    'senddate': visualTimestamp,
    'duration': '08:08',
    'author': index == 0 ? '水岸观察室' : '城市漫步者',
    'mid': 42 + index,
    'upic': visualImage(index),
    'play': 102400 + index * 100,
    'danmaku': 640 + index,
    'type': 'video',
  })..cid = 1 + index;
  return item;
}

DynamicItemModel _dynamicFixture({bool note = false}) =>
    DynamicItemModel.fromJson({
      'id_str': note ? 'dynamic-note' : 'dynamic-fixture-1',
      'visible': true,
      'type': note ? 'DYNAMIC_TYPE_WORD' : 'DYNAMIC_TYPE_AV',
      'basic': {
        'comment_id_str': '42',
        'comment_type': 17,
        'rid_str': '42',
      },
      'modules': {
        'module_author': {
          'mid': 42,
          'name': note ? '巷口书店' : '水岸观察室',
          'face': visualImage(note ? 3 : 1),
          'pub_time': '今天 08:30',
          'type': 'AUTHOR_TYPE_NORMAL',
        },
        'module_dynamic': {
          'desc': {
            'text': note
                ? '今天收到一箱新书，周末读书会见！'
                : '从清晨出发，记录步行可以抵达的风景。慢下来，看见生活的细节。',
            'rich_text_nodes': [
              {
                'type': 'RICH_TEXT_NODE_TYPE_TEXT',
                'orig_text': note
                    ? '今天收到一箱新书，周末读书会见！'
                    : '从清晨出发，记录步行可以抵达的风景。慢下来，看见生活的细节。',
              },
            ],
          },
          if (!note)
            'major': {
              'type': 'MAJOR_TYPE_ARCHIVE',
              'archive': {
                'aid': 42,
                'bvid': 'BV1fixture01',
                'cover': visualImage(2),
                'duration_text': '08:08',
                'title': '沿着城市的水岸，发现日常里的另一种风景',
                'stat': {'play': '12.5万', 'danmaku': '862'},
              },
            },
        },
        'module_stat': {
          'forward': {'count': 12, 'status': false},
          'comment': {'count': 32, 'status': false},
          'like': {'count': 128, 'status': false},
        },
        if (!note)
          'module_fold': {
            'statement': '展开更多动态',
            'ids': ['dynamic-fixture-2'],
          },
      },
    });

CardLiveItem _liveFixture(int index) => CardLiveItem(
  roomid: 900 + index,
  uid: 42 + index,
  uname: index == 0 ? '城市漫步直播间' : '沿途的光线',
  face: visualImage(index),
  cover: visualImage(index + 1),
  title: index == 0 ? '一起看见今天的风景：沿河走走吧' : '晚风里的城市观察与轻松聊天 $index',
  areaName: index == 0 ? '户外·生活' : '聊天·互动',
);

void main() {
  registerVisualFixtures();
  final http = _DiscoveryHttp();
  setUp(() {
    Request();
    Request.dio.httpClientAdapter = http;
    http.unexpected.clear();
  });
  tearDown(() => expect(http.unexpected, isEmpty));

  testWidgets(
    'home search entry keeps callback and readable narrow/desktop rhythm',
    (
      tester,
    ) async {
      for (final mode in [
        (name: 'narrow', size: const Size(320, 680), scale: 1.7),
        (name: 'wide', size: const Size(1024, 640), scale: 1.0),
      ]) {
        var taps = 0;
        await pumpVisual(
          tester,
          size: mode.size,
          textScale: mode.scale,
          home: _page(
            HomeSearchBar(
              label: '沿着城市的水岸，发现日常里的另一种风景',
              onTap: () => taps++,
            ),
          ),
          reducedMotion: true,
        );
        expect(find.textContaining('沿着城市的水岸'), findsOneWidget);
        await tester.tap(find.textContaining('沿着城市的水岸'));
        expect(taps, 1);
        await saveVisual(tester, 'discovery-home-search-${mode.name}');
      }
    },
  );

  testWidgets(
    'recommendation cards use the production vertical card and menu',
    (
      tester,
    ) async {
      for (final mode in [
        (name: 'narrow', size: const Size(320, 820), scale: 1.6),
        (name: 'wide', size: const Size(1024, 720), scale: 1.0),
      ]) {
        await pumpVisual(
          tester,
          size: mode.size,
          textScale: mode.scale,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(8),
              child: Builder(
                builder: (context) => GridView.builder(
                  gridDelegate: RcmdPage.grid(context),
                  itemCount: 8,
                  itemBuilder: (_, index) => VideoCardV(
                    videoItem: _recommendation(index % 3),
                    onRemove: () {},
                  ),
                ),
              ),
            ),
          ),
          reducedMotion: true,
        );
        expect(find.byType(VideoCardV), findsWidgets);
        expect(find.text('水岸观察室'), findsWidgets);
        await saveVisual(tester, 'discovery-recommendation-${mode.name}');
      }
    },
  );

  testWidgets('search input submits locally and preserves result handoff', (
    tester,
  ) async {
    await GStorage.setting.putAll({
      SettingBoxKey.enableHotKey: false,
      SettingBoxKey.enableSearchRcmd: false,
      SettingBoxKey.searchSuggestion: false,
    });
    for (final mode in [
      (name: 'narrow', size: const Size(320, 720), scale: 1.6),
      (name: 'wide', size: const Size(1024, 640), scale: 1.0),
    ]) {
      await pumpVisual(
        tester,
        size: mode.size,
        textScale: mode.scale,
        home: const SearchPage(),
        getPages: [
          GetPage(
            name: '/searchResult',
            page: () => Scaffold(
              appBar: AppBar(title: const Text('本地搜索结果')),
              body: Center(child: Text('结果：${Get.parameters['keyword']}')),
            ),
          ),
        ],
        reducedMotion: true,
      );
      final field = find.byType(TextField);
      expect(field, findsOneWidget);
      await tester.enterText(field, '城市漫步');
      await saveVisual(tester, 'discovery-search-input-${mode.name}');
      await tester.tap(find.byTooltip('搜索'));
      await tester.pumpAndSettle();
      expect(find.text('结果：城市漫步'), findsOneWidget);
      await saveVisual(tester, 'discovery-search-result-${mode.name}');
      Get.reset();
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets(
    'history and favorites match search covers without losing selection',
    (tester) async {
      final selection = _Selection();
      final entry = HistoryItemModel.fromJson({
        'title': '风景旅行纪录片：沿着运河向北走',
        'videos': 1,
        'history': {'business': 'pgc'},
        'cover': visualImage(1),
        'duration': 10800,
        'progress': 7200,
        'author_name': '城市观察室',
        'show_title': '第二集 出发',
        'view_at': 1700000000,
      });
      var opened = 0;
      await pumpVisual(
        tester,
        size: const Size(320, 720),
        reducedMotion: true,
        textScale: 1.6,
        home: Scaffold(
          body: Builder(
            builder: (context) => GridView(
              gridDelegate: Grid.videoCardHDelegate(
                mainAxisExtent: Grid.videoCardHeight(context),
              ),
              children: [
                HistoryItem(item: entry, ctr: selection, onDelete: (_, _) {}),
                FavVideoItem(
                  heroTag: 'test',
                  item: FavFolderInfo(
                    title: '周末旅行',
                    cover: visualImage(0),
                    intro: '下次想去的地方',
                    mediaCount: 28,
                  ),
                  onTap: () => opened++,
                ),
                VideoCardH(videoItem: _searchVideo(1)),
              ],
            ),
          ),
        ),
      );
      await saveVisual(tester, 'library-5687');
      final images = find.byType(NetworkImgLayer);
      expect(images, findsNWidgets(3));
      for (final i in [0, 1]) {
        expect(tester.getSize(images.at(i)), tester.getSize(images.last));
        expect(
          tester.getTopLeft(images.at(i)).dx,
          tester.getTopLeft(images.last).dx,
        );
      }
      final progress = tester.getRect(find.text('02:00:00/03:00:00'));
      final cover = tester.getRect(images.first);
      expect(progress.left, greaterThanOrEqualTo(cover.left));
      expect(progress.right, lessThanOrEqualTo(cover.right));
      await tester.longPressAt(tester.getCenter(images.first));
      expect(entry.checked, isTrue);
      await tester.tap(images.at(1));
      expect(opened, 1);
    },
  );

  testWidgets('search results render real horizontal cards with local data', (
    tester,
  ) async {
    for (final mode in [
      (name: 'narrow', size: const Size(320, 820), scale: 1.6),
      (name: 'wide', size: const Size(1024, 720), scale: 1.0),
    ]) {
      var opened = 0;
      await pumpVisual(
        tester,
        size: mode.size,
        textScale: mode.scale,
        home: Scaffold(
          body: Builder(
            builder: (context) => GridView.builder(
              gridDelegate: Grid.videoCardHDelegate(
                mainAxisExtent: Grid.videoCardHeight(context),
              ),
              itemCount: 3,
              itemBuilder: (_, index) => VideoCardH(
                videoItem: _searchVideo(index),
                onTap: () => opened++,
              ),
            ),
          ),
        ),
        reducedMotion: true,
      );
      expect(find.textContaining('搜索结果中的长标题'), findsOneWidget);
      expect(find.byType(VideoCardH), findsWidgets);
      await tester.tap(find.textContaining('搜索结果中的长标题'));
      expect(opened, 1);
      await saveVisual(tester, 'discovery-search-cards-${mode.name}');
    }
  });

  for (final position in [
    UpPanelPosition.leftFixed,
    UpPanelPosition.rightFixed,
    UpPanelPosition.top,
  ]) {
    testWidgets('dynamic rail selects authors and toggles live: $position', (
      tester,
    ) async {
      final controller = _FeedController(position);
      addTearDown(controller.scrollController.dispose);
      final data = FollowUpModel.fromUpList(null)
        ..upList = [
          for (final (i, name) in ['水岸观察室', '巷口书店', '晚风', '城市散步'].indexed)
            UpItem(
              mid: i + 42,
              face: visualImage(i + 1),
              uname: name,
              hasUpdate: i < 2,
            ),
        ]
        ..liveUsers = LiveUsers(
          count: 1,
          items: [
            LiveUserItem.fromJson({
              'mid': 22,
              'uname': '小岛电台',
              'face': visualImage(2),
            }),
          ],
        );
      final top = position == UpPanelPosition.top;
      final right = position == UpPanelPosition.rightFixed;
      final rail = SizedBox(
        width: top ? null : 64,
        height: top ? 76 : null,
        child: UpPanel(upData: data, dynamicsController: controller),
      );
      final list = Expanded(
        child: ListView(
          padding: const EdgeInsets.only(top: 4),
          children: [
            DynamicPanel(item: _dynamicFixture(), onUnfold: () {}),
            DynamicPanel(item: _dynamicFixture(note: true)),
          ],
        ),
      );
      await pumpVisual(
        tester,
        reducedMotion: true,
        brightness: right ? Brightness.dark : Brightness.light,
        size: top ? const Size(320, 900) : const Size(390, 800),
        textScale: top ? 1.6 : 1,
        home: Builder(
          builder: (context) => Scaffold(
            backgroundColor: DynamicPanel.feedBackground(
              ColorScheme.of(context),
            ),
            body: top
                ? Column(children: [rail, list])
                : Row(children: right ? [list, rail] : [rail, list]),
          ),
        ),
      );
      final author = find.descendant(
        of: find.byType(UpPanel),
        matching: find.text('水岸观察室'),
      );
      await tester.ensureVisible(author);
      await tester.pump();
      await tester.tap(author);
      await tester.pump();
      expect(controller.currentMid, 42);
      expect(data.upList!.first.hasUpdate, isFalse);
      await saveVisual(tester, 'rail-5686-${position.name.toLowerCase()}');
      if (top) {
        controller.scrollController.jumpTo(0);
        await tester.pump();
      }
      final live = find.text('直播 1');
      await tester.ensureVisible(live);
      await tester.pump();
      await tester.tap(live);
      await tester.pump();
      expect(controller.showLiveUp, isFalse);
    });
  }

  for (final mode in ['light', 'dark', 'oled']) {
    testWidgets('dynamic feed separates adjacent posts: $mode', (tester) async {
      await pumpVisual(
        tester,
        brightness: mode == 'light' ? Brightness.light : Brightness.dark,
        pureBlack: mode == 'oled',
        reducedMotion: true,
        size: const Size(390, 820),
        home: Builder(
          builder: (context) => Scaffold(
            backgroundColor: DynamicPanel.feedBackground(
              ColorScheme.of(context),
            ),
            body: ListView(
              padding: const EdgeInsets.only(top: 4),
              children: [
                DynamicPanel(item: _dynamicFixture(), onUnfold: () {}),
                DynamicPanel(item: _dynamicFixture(note: true)),
              ],
            ),
          ),
        ),
      );
      await saveVisual(tester, 'feed-5686-$mode');
      expect(find.text('巷口书店'), findsOneWidget);
      final cards = find.ancestor(
        of: find.byType(AuthorPanel),
        matching: find.byWidgetPredicate(
          (w) => w is Material && w.shape is RoundedRectangleBorder,
        ),
      );
      expect(cards, findsNWidgets(2));
      final canvas = tester
          .widget<Scaffold>(find.byType(Scaffold))
          .backgroundColor!;
      final colors = ColorScheme.of(tester.element(cards.first));
      expect(canvas, colors.surface);
      if (mode == 'oled') expect(canvas, Colors.black);
      for (final card in tester.widgetList<Material>(cards)) {
        expect(card.color, isNot(canvas));
        expect(card.color, colors.surfaceContainer);
        expect(card.elevation, 0);
        final shape = card.shape! as RoundedRectangleBorder;
        expect(shape.borderRadius, BorderRadius.circular(12));
        if (mode == 'oled') {
          expect(shape.side.width, 0.8);
          expect(shape.side.color.a, inExclusiveRange(0, 0.6));
        } else {
          expect(shape.side, BorderSide.none);
        }
      }
      final rects = [tester.getRect(cards.first), tester.getRect(cards.last)]
        ..sort((a, b) => a.top.compareTo(b.top));
      expect(rects.last.top - rects.first.bottom, 8);
    });
  }

  for (final mode in ['light', 'dark', 'oled']) {
    for (final size in [const Size(320, 680), const Size(680, 320)]) {
      final tag = 'forward-$mode-${size.width.toInt()}';
      testWidgets('$tag: nested byline, original route and saved time', (t) async {
        const name = '水岸观察室沿着城市的水岸发现日常里的另一种风景';
        final original = _dynamicFixture(note: true);
        original.modules.moduleAuthor!
          ..mid = 73
          ..name = name
          ..pubTs = visualTimestamp;
        final post = _dynamicFixture(note: true)
          ..idStr = 'forward'
          ..type = 'DYNAMIC_TYPE_FORWARD'
          ..orig = original;
        final saving = ValueNotifier(false);
        addTearDown(saving.dispose);
        final right = size.width > size.height ? 24.0 : 0.0;
        t.view
          ..viewPadding = FakeViewPadding(right: right)
          ..padding = FakeViewPadding(right: right);
        addTearDown(() {
          t.view
            ..resetViewPadding()
            ..resetPadding();
        });
        await pumpVisual(
          t,
          size: size,
          textScale: 1.6,
          brightness: mode == 'light' ? Brightness.light : Brightness.dark,
          pureBlack: mode == 'oled',
          reducedMotion: true,
          home: Scaffold(
            body: SafeArea(
              child: ListView(
                children: [
                  ValueListenableBuilder<bool>(
                    valueListenable: saving,
                    builder: (_, save, _) => DynamicPanel(
                      item: post,
                      isSave: save,
                      isDetail: save,
                    ),
                  ),
                ],
              ),
            ),
          ),
          getPages: [
            GetPage(
              name: '/member',
              page: () => Scaffold(body: Text('member ${Get.parameters['mid']}')),
            ),
            GetPage(
              name: '/dynamicDetail',
              page: () => Scaffold(
                body: Text('original ${Get.arguments['item'].idStr}'),
              ),
            ),
          ],
        );
        final byline = find.text('@$name');
        final date = find.text(DateFormatUtils.dateFormat(visualTimestamp));
        final colors = ColorScheme.of(t.element(byline));
        expect(colors.brightness, mode == 'light' ? Brightness.light : Brightness.dark);
        if (mode == 'oled') expect(colors.surface, Colors.black);
        expect(t.widget<Text>(date).style!.color, colors.onSurfaceVariant);
        final hit = t.element(byline).findAncestorWidgetOfExactType<InkWell>()!;
        final target = find.byWidget(hit);
        expect(t.getSize(target).height, greaterThanOrEqualTo(44));
        expect(t.getSize(target).width, greaterThanOrEqualTo(44));
        expect(t.getRect(target).overlaps(t.getRect(date)), isFalse);
        if (size.width == 320) {
          expect(t.getRect(date).top, greaterThanOrEqualTo(t.getRect(target).bottom));
        }
        await saveVisual(t, tag);
        await t.ensureVisible(byline);
        await t.pumpAndSettle();
        await t.tap(byline);
        await t.pumpAndSettle();
        expect(find.text('member 73'), findsOneWidget);
        Get.back();
        await t.pumpAndSettle();
        await t.ensureVisible(date);
        await t.pumpAndSettle();
        await t.tap(date);
        await t.pumpAndSettle();
        expect(find.text('original dynamic-note'), findsOneWidget);
        Get.back();
        await t.pumpAndSettle();
        saving.value = true;
        await t.pump();
        final timestamp = find.text(DateFormatUtils.format(
          visualTimestamp,
          format: DateFormatUtils.longFormatDs,
        ));
        expect(date, findsNothing);
        await t.ensureVisible(timestamp);
        await t.pumpAndSettle();
        for (final label in [byline, timestamp]) {
          final rect = t.getRect(label);
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(size.width - right));
        }
        expect(t.getRect(byline).overlaps(t.getRect(timestamp)), isFalse);
        await saveVisual(t, '$tag-saved');
      });
    }
  }

  testWidgets('dynamics card keeps expand callback and content hierarchy', (
    tester,
  ) async {
    for (final mode in [
      (name: 'narrow', size: const Size(320, 900), scale: 1.6),
      (name: 'wide', size: const Size(1024, 900), scale: 1.0),
    ]) {
      var unfolded = 0;
      final item = _dynamicFixture();
      await pumpVisual(
        tester,
        size: mode.size,
        textScale: mode.scale,
        home: _page(
          ListView(
            children: [
              DynamicPanel(
                item: item,
                onUnfold: () => unfolded++,
                onBlock: () {},
              ),
            ],
          ),
        ),
        reducedMotion: true,
      );
      expect(find.text('水岸观察室'), findsOneWidget);
      final fold = find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText().startsWith('展开更多动态'),
        skipOffstage: false,
      );
      expect(fold, findsOneWidget);
      await tester.scrollUntilVisible(fold, 300, maxScrolls: 8);
      await tester.tap(fold);
      expect(unfolded, 1);
      await saveVisual(tester, 'discovery-dynamics-${mode.name}');
    }
  });

  testWidgets('home hint refreshes without replacing the search bar', (
    tester,
  ) async {
    final hint = ValueNotifier('旧提示');
    addTearDown(hint.dispose);
    await pumpVisual(
      tester,
      home: _page(
        ValueListenableBuilder<String>(
          valueListenable: hint,
          builder: (context, label, _) =>
              HomeSearchBar(label: label, onTap: () {}),
        ),
      ),
    );
    expect(find.text('旧提示'), findsOneWidget);
    hint.value = '新提示';
    await tester.pump();
    expect(find.text('新提示'), findsOneWidget);
    expect(find.text('旧提示'), findsNothing);
  });

  testWidgets('live card opens its room without network', (tester) async {
    final room = _liveFixture(0);
    await pumpVisual(
      tester,
      home: _page(
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 200,
            height: 230,
            child: LiveCardVApp(item: room),
          ),
        ),
      ),
      getPages: [
        GetPage(
          name: '/liveRoom',
          page: () => const Scaffold(body: Text('直播入口')),
        ),
      ],
    );
    await settleVisualImages(tester);
    await tester.tap(find.text('城市漫步直播间'));
    await tester.pumpAndSettle();
    expect(find.text('直播入口'), findsOneWidget);
    expect(Get.arguments, room.roomid);
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets(
      'live variants fit long metadata and match placeholders at $scale',
      (tester) async {
        const title = '沿着运河散步，去看看老城的傍晚';
        const category = '城市观察与户外生活';
        final follow = LiveCardVFollow(
          liveItem: LiveFollowItem(
            roomCover: visualImage(0),
            uname: '水岸观察室',
            title: title,
            areaName: category,
            textSmall: '12.3万',
          ),
        );
        final room = LiveCardVSearch(
          item: LiveSearchRoomItemModel(
            cover: visualImage(1),
            title: title,
            name: '城市漫步直播间',
          ),
        );
        final search = LiveItem(
          liveItem: SearchLiveItemModel(
            title: [(text: title, isEm: false)],
            cover: visualImage(2),
            cateName: category,
            online: 54321,
            uname: '巷口书店',
          ),
        );
        await pumpVisual(
          tester,
          size: const Size(320, 880),
          textScale: scale,
          brightness: scale > 1 ? Brightness.dark : Brightness.light,
          reducedMotion: true,
          home: Scaffold(
            body: Builder(
              builder: (context) => CustomScrollView(
                slivers: [
                  for (final (layout, card) in [
                    (LiveGrid.withAuthor, follow),
                    (LiveGrid.withAuthor, search),
                    (LiveGrid.titleOnly, room),
                  ])
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      sliver: SliverGrid(
                        gridDelegate: layout.delegate(context),
                        delegate: SliverChildListDelegate([
                          card,
                          VideoCardVSkeleton(
                            skeleton: false,
                            metadataRows: layout == LiveGrid.titleOnly ? 0 : 1,
                          ),
                        ]),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
        await saveVisual(
          tester,
          scale > 1 ? 'live-variants-large' : 'live-variants',
        );
        for (final (i, card) in [follow, search, room].indexed) {
          expect(
            tester.getSize(find.byWidget(card)),
            tester.getSize(find.byType(VideoCardVSkeleton).at(i)),
          );
        }
        expect(find.text('12.3万围观'), findsOneWidget);
      },
    );
  }

  testWidgets('live list cards keep room navigation surface and local covers', (
    tester,
  ) async {
    for (final mode in [
      (name: 'narrow', size: const Size(320, 820), scale: 1.6),
      (name: 'wide', size: const Size(1024, 720), scale: 1.0),
    ]) {
      await pumpVisual(
        tester,
        size: mode.size,
        textScale: mode.scale,
        home: _page(
          Builder(
            builder: (context) => GridView.builder(
              gridDelegate: LiveGrid.feed.delegate(context),
              itemCount: 3,
              itemBuilder: (_, index) =>
                  LiveCardVApp(item: _liveFixture(index)),
            ),
          ),
        ),
        reducedMotion: true,
      );
      expect(find.byType(LiveCardVApp), findsWidgets);
      expect(find.text('城市漫步直播间'), findsOneWidget);
      await saveVisual(tester, 'discovery-live-${mode.name}');
    }
  });
}
