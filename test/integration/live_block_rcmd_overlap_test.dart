import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/rcmd_source.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/pages/live_dm_block/view.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/pages/rcmd/view.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import '../visual_5681/support/visual_host.dart';

const _roomId = '12345';
const _count = 20;

class _Pending {
  _Pending(this.options);
  final dio.RequestOptions options;
  final result = Completer<dio.ResponseBody>();

  Map<String, dynamic> get form =>
      Map<String, dynamic>.from(options.data as Map);

  void reply(Object? data, {bool ok = true}) => result.complete(
    dio.ResponseBody.fromString(
      jsonEncode({
        'code': ok ? 0 : -1,
        'message': 'fixture failure',
        'data': data,
      }),
      200,
      headers: {
        dio.Headers.contentTypeHeader: ['application/json'],
      },
    ),
  );

  void feedRows(int start) => reply({
    'item': [
      for (var id = start; id < start + _count; id++)
        {
          'id': id,
          'bvid': IdUtils.av2bv(id),
          'cid': id + 10000,
          'goto': 'av',
          'pic': visualImage(id),
          'title': '夹具推荐 $id',
          'duration': 48,
          'pubdate': visualTimestamp,
          'owner': {'mid': id, 'name': '测试作者'},
          'stat': {'view': 100, 'danmaku': 2},
        },
    ],
  });
}

class _Offline implements dio.HttpClientAdapter {
  final feeds = <_Pending>[];
  final live = <_Pending>[];
  final unexpected = <String>[];

  @override
  Future<dio.ResponseBody> fetch(
    dio.RequestOptions options,
    Stream<Uint8List>? bytes,
    Future<void>? cancel,
  ) {
    final pending = _Pending(options);
    switch ((options.method, options.path)) {
      case ('GET', '/x/frontend/finger/spi'):
        // Anonymous account setup also stays inside the offline adapter.
        pending.reply({'b_3': 'fixture-b3', 'b_4': 'fixture-b4'});
      case ('GET', Api.recommendListWeb):
        feeds.add(pending);
      case ('GET', Api.getLiveInfoByUser):
      case ('POST', Api.addShieldKeyword):
      case ('POST', Api.delShieldKeyword):
      case ('POST', Api.liveShieldUser):
        live.add(pending);
      default:
        unexpected.add('${options.method} ${options.path}');
        throw StateError('Unexpected request: ${unexpected.last}');
    }
    return pending.result.future;
  }

  List<(String, int, int)> get pages => [
    for (final req in feeds)
      (
        req.options.queryParameters['feed_version'].toString(),
        int.parse(req.options.queryParameters['fresh_idx'].toString()),
        int.parse(req.options.queryParameters['ps'].toString()),
      ),
  ];

  @override
  void close({bool force = false}) {}
}

Future<void> _frame(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 320));
  await t.pump();
  expectVisualLayout(t);
}

List<int?>? _ids(RcmdController f) => f.loadingState.value.dataOrNull
    ?.cast<RcmdVideoItemModel>()
    .map((v) => v.aid)
    .toList();
List<int> _rows(int start) => List.generate(_count, (i) => start + i);

void main() {
  registerVisualFixtures();
  for (final switchSource in [false, true]) {
    final kind = switchSource
        ? 'UID + source switch'
        : 'keyword + failed refresh';
    testWidgets('$kind: both production workflows survive interleaved replies', (
      t,
    ) async {
      await GStorage.setting.putAll({
        SettingBoxKey.rcmdSource: RcmdSource.web.index,
        SettingBoxKey.enableSaveLastData: true,
        SettingBoxKey.savedRcmdTip: true,
        SettingBoxKey.recommendCardWidth: 205.0,
      });
      await GStorage.localCache.putAll({
        LocalCacheKey.timeStamp: DateTime.now().millisecondsSinceEpoch,
        LocalCacheKey.mixinKey: 'synthetic-test-only',
      });
      Request();
      final http = _Offline();
      final old = Request.dio.httpClientAdapter;
      Request.dio.httpClientAdapter = http;
      addTearDown(() {
        Request.dio.httpClientAdapter = old;
        expect(http.unexpected, isEmpty);
      });
      // Keep the true recommendation controller mounted beneath the block page.
      await pumpVisual(
        t,
        home: const Scaffold(body: RcmdPage()),
        getPages: [
          GetPage(
            name: '/fixture-block/:roomId',
            page: () => const LiveDmBlockPage(),
          ),
        ],
        reducedMotion: true,
      );
      await _frame(t);
      expect(http.pages, [('V8', 0, 20)]);
      http.feeds.single.feedRows(100);
      await _frame(t);
      final feed = Get.find<RcmdController>();
      expect(_ids(feed), _rows(100));
      unawaited(feed.showRefresh());
      await _frame(t);
      await _frame(t);
      expect(http.pages, [('V8', 0, 20), ('V8', 0, 20)]);
      final pendingFeed = http.feeds.last;

      unawaited(Get.toNamed<void>('/fixture-block/$_roomId'));
      await _frame(t);
      expect(http.live, hasLength(1));
      expect(
        http.live.single.options.queryParameters['room_id'].toString(),
        _roomId,
      );
      http.live.single.reply({
        'shield_info': {
          'keyword_list': ['关键词甲'],
          'shield_user_list': [
            {'uid': 71, 'uname': '用户甲'},
          ],
        },
      });
      await _frame(t);
      if (switchSource) {
        await t.tap(find.text('用户'));
        await _frame(t);
      }
      final a = switchSource ? '用户甲' : '关键词甲';
      final b = switchSource ? '用户乙' : '关键词乙';
      await t.tap(find.text(a));
      await _frame(t);
      await t.tap(find.text('确认'));
      await _frame(t);
      expect(http.live, hasLength(2));
      final deletion = http.live.last;
      if (switchSource) {
        expect(deletion.options.path, Api.liveShieldUser);
        expect(
          (
            deletion.form['uid'],
            deletion.form['type'],
            deletion.form['roomid'],
          ),
          (71, 0, _roomId),
        );
        unawaited(feed.switchSource(RcmdSource.desktop));
        await _frame(t);
        expect(http.pages.last, ('V1', 0, 30));
        http.feeds.last.feedRows(300);
        await _frame(t);
        expect(_ids(feed), _rows(300));
      } else {
        expect(deletion.options.path, Api.delShieldKeyword);
        expect(deletion.form['keyword'], a);
      }

      await t.tap(find.byTooltip('添加'));
      await _frame(t);
      await t.enterText(find.byType(TextFormField), switchSource ? '72' : b);
      await t.tap(find.text('确认'));
      await _frame(t);
      expect(http.live, hasLength(3));
      final addition = http.live.last;
      if (switchSource) {
        expect(addition.options.path, Api.liveShieldUser);
        expect(
          (
            addition.form['uid'],
            addition.form['type'],
            addition.form['roomid'],
          ),
          ('72', 1, _roomId),
        );
        addition.reply({'uid': 72, 'uname': b});
      } else {
        expect(addition.options.path, Api.addShieldKeyword);
        expect(addition.form['keyword'], b);
        addition.reply(null);
      }
      await _frame(t);
      expect(find.text(a), findsOneWidget);
      expect(find.text(b), findsOneWidget);
      expect(
        t.getTopLeft(find.text(b)).dx,
        lessThan(t.getTopLeft(find.text(a)).dx),
      );

      if (switchSource) {
        deletion.reply({'uid': 71, 'uname': a});
        await _frame(t);
        pendingFeed.feedRows(
          200,
        ); // obsolete Web success, after desktop and deletion
      } else {
        pendingFeed.reply(
          null,
          ok: false,
        ); // failed refresh while deletion is pending
        await _frame(t);
        expect(_ids(feed), _rows(100));
        deletion.reply(null);
      }
      await _frame(t);
      expect(find.text(a), findsNothing);
      expect(find.text(b), findsOneWidget);
      expect(http.live, hasLength(3));
      Get.back<void>();
      await _frame(t);
      expect(_ids(feed), _rows(switchSource ? 300 : 100));
      feed.scrollController.jumpTo(
        feed.scrollController.position.maxScrollExtent,
      );
      await _frame(t);
      expect(http.pages, [
        ('V8', 0, 20),
        ('V8', 0, 20),
        if (switchSource) ('V1', 0, 30),
        switchSource ? ('V1', 1, 30) : ('V8', 1, 20),
      ]);
      http.feeds.last.feedRows(400);
      await _frame(t);
      expect(_ids(feed), [..._rows(switchSource ? 300 : 100), ..._rows(400)]);
      expect(feed.lastRefreshAt, isNull);
    });
  }
}
