import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/pages/common/common_intro_controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/triple_mixin.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Controller extends GetxController
    with GetSingleTickerProviderStateMixin, TripleMixin, FavMixin {
  int count = 0;
  @override
  bool get isLogin => true;
  @override
  int get copyright => 1;
  @override
  void actionTriple() {}
  @override
  void actionLikeVideo() {}
  @override
  void onPayCoin(int coin, bool coinWithLike) {}
  @override
  (Object, int) get getFavRidType => (42, 2);
  @override
  void updateFavCount(int delta) => count += delta;
}

class _Offline implements dio.HttpClientAdapter {
  _Offline(this.data, this.ok);
  final Map<String, Object?> data;
  final bool ok;
  final writes = <(String, Object?, Object?)>[];
  final unexpected = <String>[];
  int reads = 0;

  static dio.ResponseBody reply(Map<String, Object?> body) =>
      dio.ResponseBody.fromString(
        jsonEncode(body),
        200,
        headers: {
          dio.Headers.contentTypeHeader: ['application/json'],
        },
      );

  @override
  Future<dio.ResponseBody> fetch(
    dio.RequestOptions options,
    Stream<Uint8List>? bytes,
    Future<void>? cancel,
  ) async {
    if (options.method == 'GET' && options.path == Api.favFolder) {
      reads++;
      return reply({'code': 0, 'data': data});
    }
    if (options.method == 'POST' && options.path == Api.favVideo) {
      final form = options.data as Map;
      writes.add(('add/delete', form['add_media_ids'], form['del_media_ids']));
      expect(form['resources'], '42:2');
      expect(form['csrf'], '');
      return reply({'code': ok ? 0 : -1, 'message': 'fixture rejected'});
    }
    if (options.method == 'POST' && options.path == Api.unfavAll) {
      final form = options.data as Map;
      writes.add(('remove-all', form['rid'], form['type']));
      expect(form['csrf'], '');
      return reply({'code': ok ? 0 : -1, 'message': 'fixture rejected'});
    }
    if (options.method == 'GET' && options.path == '/x/frontend/finger/spi') {
      return reply({
        'code': 0,
        'data': {'b_3': 'fixture', 'b_4': 'fixture'},
      });
    }
    unexpected.add('${options.method} ${options.path}');
    throw StateError('Unscripted synthetic favorite request');
  }

  @override
  void close({bool force = false}) {}
}

Future<void> _check(
  WidgetTester tester, {
  required Map<String, Object?> data,
  int? cached,
  int? pref,
  bool initial = false,
  bool ok = true,
  bool multi = false,
  required List<(String, Object?, Object?)> expectedWrites,
  required String expectedToast,
  required int count,
  required bool after,
}) async {
  final controller = _Controller()
    ..quickFavId = cached
    ..hasFav.value = initial;
  final http = _Offline(data, ok);
  final old = Request.dio.httpClientAdapter;
  Request.dio.httpClientAdapter = http;
  addTearDown(() {
    Request.dio.httpClientAdapter = old;
    controller.onClose();
    expect(http.unexpected, isEmpty);
  });

  if (pref != null) {
    await GStorage.setting.put(SettingBoxKey.quickFavId, pref);
  } else {
    await GStorage.setting.delete(SettingBoxKey.quickFavId);
  }
  await tester.pumpWidget(
    GetMaterialApp(
      navigatorObservers: [FlutterSmartDialog.observer],
      builder: FlutterSmartDialog.init(
        loadingBuilder: (msg) => Text(msg),
        toastBuilder: (msg) => Text(msg),
      ),
      home: const Scaffold(body: Text('fixture home')),
    ),
  );
  await tester.pump();
  if (multi) {
    await tester.runAsync(() async {
      final result = await controller.queryVideoInFolder();
      expect(result.isSuccess, isTrue);
    });
    // Change two different folders with identical labels. Leave a third alone.
    for (final folder in controller.favFolderData.value.list!) {
      if (folder.id == 11) folder.favState = 0;
      if (folder.id == 81) folder.favState = 1;
    }
    unawaited(
      Get.to<void>(() => const Scaffold(body: Text('fixture selection'))),
    );
    await tester.pumpAndSettle();
  }
  // Drive the actual controller and HTTP code under the real async event loop;
  // the only transport is the synthetic adapter above.
  await tester.runAsync(() async {
    await controller
        .actionFavVideo(isQuick: !multi)
        .timeout(const Duration(seconds: 5));
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  expect(tester.takeException(), isNull);
  expect(http.reads, 1);
  expect(http.writes, expectedWrites);
  expect(controller.count, count);
  expect(controller.hasFav.value, after);
  expect(
    SmartDialog.checkExist(dialogTypes: {SmartAllDialogType.loading}),
    isFalse,
  );
  expect(find.text(expectedToast), findsOneWidget);
  if (pref != null &&
      (data['list'] == null || (data['list'] as List).isEmpty)) {
    expect(GStorage.setting.get(SettingBoxKey.quickFavId), pref);
  }
  unawaited(SmartDialog.dismiss(status: SmartStatus.allToast));
  await tester.pump(const Duration(seconds: 4));
  await tester.pumpAndSettle();
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
  Get.reset();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Memory-only settings. Keep Accounts.main anonymous and never enable its
    // cookie interceptor. All GET/POSTs go to the offline adapter.
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    await GStorage.setting.putAll({
      SettingBoxKey.enableHttp2: false,
      SettingBoxKey.enableSystemProxy: false,
      SettingBoxKey.retryCount: 0,
    });
    Request();
  });
  tearDownAll(Hive.close);
  for (final (label, data) in <(String, Map<String, Object?>)>[
    ('missing list', {}),
    ('null list', {'list': null}),
    ('empty list', {'list': []}),
  ]) {
    testWidgets(
      'cached ID + $label: succeeds with ID fallback',
      (t) => _check(
        t,
        data: data,
        cached: 7,
        expectedWrites: [('add/delete', '7', '')],
        expectedToast: '已收藏到收藏夹 #7',
        count: 1,
        after: true,
      ),
    );
    testWidgets(
      'uncached + $label: no mutation or stuck loading',
      (t) => _check(
        t,
        data: data,
        pref: 7,
        expectedWrites: [],
        expectedToast: '未找到可用收藏夹',
        count: 0,
        after: false,
      ),
    );
  }
  testWidgets(
    'failed write never emits success',
    (t) => _check(
      t,
      data: {},
      cached: 7,
      ok: false,
      expectedWrites: [('add/delete', '7', '')],
      expectedToast: 'fixture rejected',
      count: 0,
      after: false,
    ),
  );
  testWidgets(
    'quick remove-all works without folder metadata',
    (t) => _check(
      t,
      data: {},
      initial: true,
      expectedWrites: [('remove-all', 42, 2)],
      expectedToast: '取消收藏成功',
      count: -1,
      after: false,
    ),
  );
  testWidgets(
    'same-title quick destinations include stable ID',
    (t) => _check(
      t,
      data: {
        'list': [
          {'id': 11, 'title': '同名', 'fav_state': 0},
          {'id': 81, 'title': '同名 ', 'fav_state': 0},
        ],
      },
      cached: 81,
      expectedWrites: [('add/delete', '81', '')],
      expectedToast: '已收藏到「同名」 #81',
      count: 1,
      after: true,
    ),
  );
  testWidgets(
    'multi add/remove distinguishes same labels',
    (t) => _check(
      t,
      data: {
        'list': [
          {'id': 11, 'title': '同名', 'fav_state': 1},
          {'id': 81, 'title': '同名 ', 'fav_state': 0},
          {'id': 9, 'title': '未变', 'fav_state': 1},
        ],
      },
      initial: true,
      multi: true,
      expectedWrites: [('add/delete', '81', '11')],
      expectedToast: '已收藏到「同名」 #81；已从「同名」 #11移除',
      count: 0,
      after: true,
    ),
  );
}
