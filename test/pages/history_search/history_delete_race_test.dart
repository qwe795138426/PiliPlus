import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/history_search/controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

// The same fixture runs on 5799; only the controller method arity differs.
const _baseline = bool.fromEnvironment('HISTORY_DELETE_5799_BASELINE');
typedef _Row = (int kid, String business);
const _target = (7, 'archive');
const _neighbor = (8, 'archive');
const _other = (9, 'archive');
const _collision = (7, 'live');

class _HistoryTransport implements dio.HttpClientAdapter {
  _HistoryTransport({required this.first, required this.second});

  final List<_Row> first;
  final List<_Row>? second; // null represents an API-level search failure.
  final deleteSeen = Completer<void>();
  final deleteReply = Completer<dio.ResponseBody>();
  final searches = <String>[];
  final deletedKeys = <String>[];
  final unexpected = <String>[];

  static dio.ResponseBody _json(Map<String, Object?> body) =>
      dio.ResponseBody.fromString(
        jsonEncode(body),
        200,
        headers: {
          dio.Headers.contentTypeHeader: ['application/json'],
        },
      );

  void finishDelete(bool success) => deleteReply.complete(
    _json(
      success ? {'code': 0} : {'code': -1, 'message': 'fixture: delete failed'},
    ),
  );

  @override
  Future<dio.ResponseBody> fetch(
    dio.RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.method == 'GET' && options.path == '/x/frontend/finger/spi') {
      return _json({
        'code': 0,
        'data': {'b_3': 'fixture', 'b_4': 'fixture'},
      });
    }
    if (options.method == 'GET' && options.path == Api.searchHistory) {
      final query = options.queryParameters;
      final keyword = query['keyword'];
      if ((keyword == 'A' || keyword == 'B') &&
          query['pn'] == 1 &&
          query['business'] == 'all' &&
          identical(options.extra['account'], Accounts.history)) {
        searches.add(keyword as String);
        final results = keyword == 'A' ? first : second;
        return results == null
            ? _json({'code': -1, 'message': 'fixture: search failed'})
            : _json({
                'code': 0,
                'data': {
                  'list': [
                    for (final (kid, business) in results)
                      {
                        'kid': kid,
                        'title': 'fixture $business $kid',
                        'history': {'business': business},
                      },
                  ],
                },
              });
      }
    }
    if (options.method == 'POST' && options.path == Api.delHistory) {
      final data = options.data;
      if (data is Map &&
          data['kid'] == 'archive_7' &&
          data['jsonp'] == 'jsonp' &&
          data['csrf'] == Accounts.history.csrf &&
          identical(options.extra['account'], Accounts.history) &&
          !deleteSeen.isCompleted) {
        deletedKeys.add(data['kid'] as String);
        deleteSeen.complete();
        return deleteReply.future;
      }
    }
    unexpected.add('${options.method} ${options.path}');
    throw StateError('Unscripted history request');
  }

  @override
  void close({bool force = false}) {}
}

List<_Row>? _rows(HistorySearchController controller) => controller
    .loadingState
    .value
    .dataOrNull
    ?.map((e) => (e.kid!, e.history.business!))
    .toList();

Future<void> _check(
  WidgetTester tester, {
  required List<_Row> expected,
  List<_Row> first = const [_target, _neighbor],
  List<_Row>? second,
  bool changeSearch = true,
  bool deleteSuccess = true,
  required bool expectRefresh,
}) async {
  late final HistorySearchController controller;
  late final _HistoryTransport transport;
  final previous = Request.dio.httpClientAdapter;
  await tester.pumpWidget(
    MaterialApp(
      navigatorObservers: [FlutterSmartDialog.observer],
      builder: FlutterSmartDialog.init(),
      home: const Scaffold(),
    ),
  );
  Object? deleteError;
  var notifications = 0;
  late int afterSearch;
  Object? searchState;
  await tester.runAsync(() async {
    // Create the delayed HTTP completers and listeners in this same real
    // event loop; do not wait here on futures owned by the fake frame clock.
    controller = HistorySearchController();
    transport = _HistoryTransport(first: first, second: second);
    Request.dio.httpClientAdapter = transport;
    final sub = controller.loadingState.listen((_) => notifications++);
    addTearDown(() async {
      Request.dio.httpClientAdapter = previous;
      await sub.cancel();
      controller.onClose();
      expect(transport.unexpected, isEmpty);
    });
    controller.editController.text = 'A';
    await controller.onRefresh();
    expect(_rows(controller), first);
    final oldIndex = first.indexOf(_target);
    // Mirrors the historical and current callback signatures without stubbing
    // either implementation of onDelHistory.
    final result = Function.apply(
      controller.onDelHistory,
      _baseline ? [oldIndex, _target.$1, _target.$2] : [_target.$1, _target.$2],
    ) as Future<void>;
    final delete = result.then<void>(
      (_) {},
      onError: (Object error) {
        deleteError = error;
      },
    );
    try {
      await transport.deleteSeen.future.timeout(const Duration(seconds: 3));
      if (changeSearch) {
        controller.editController.text = 'B';
        await controller.onRefresh();
        expect(_rows(controller), second);
        if (second == null) expect(controller.loadingState.value, isA<Error>());
      }
      searchState = controller.loadingState.value;
      afterSearch = notifications;
    } finally {
      transport.finishDelete(deleteSuccess);
      await delete.timeout(const Duration(seconds: 3));
    }
  });
  await tester.pump(const Duration(seconds: 4));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  expect(
    deleteError,
    isNull,
    reason: 'delayed deletion must not throw on the current state',
  );
  expect(transport.searches, changeSearch ? ['A', 'B'] : ['A']);
  expect(transport.deletedKeys, ['archive_7']);
  if (changeSearch && second == null) {
    expect(controller.loadingState.value, isA<Error>());
    expect(_rows(controller), isNull);
  } else {
    expect(_rows(controller), expected);
  }
  expect(notifications - afterSearch, expectRefresh ? 1 : 0);
  if (!expectRefresh) expect(controller.loadingState.value, same(searchState));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // No local Hive/account files and no real network requests.
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    await GStorage.setting.putAll({
      SettingBoxKey.enableHttp2: false,
      SettingBoxKey.enableSystemProxy: false,
      SettingBoxKey.retryCount: 0,
    });
    Request();
  });
  tearDownAll(Hive.close);

  testWidgets(
    'switching search before delete completes leaves unrelated rows intact',
    (t) => _check(
      t,
      second: const [_neighbor, _other],
      expected: const [_neighbor, _other],
      expectRefresh: false,
    ),
  );
  testWidgets(
    'if the same history appears at a new index, only that entry disappears',
    (t) => _check(
      t,
      second: const [_other, _target],
      expected: const [_other],
      expectRefresh: true,
    ),
  );
  testWidgets(
    'the same kid in another business is not the deleted history',
    (t) => _check(
      t,
      second: const [_collision, _neighbor],
      expected: const [_collision, _neighbor],
      expectRefresh: false,
    ),
  );
  testWidgets(
    'a shorter result cannot make the stale index throw',
    (t) => _check(
      t,
      first: const [_neighbor, _target],
      second: const [],
      expected: const [],
      expectRefresh: false,
    ),
  );
  testWidgets(
    'search error remains an error after a delayed delete succeeds',
    (t) => _check(t, expected: const [], expectRefresh: false),
  );
  testWidgets(
    'failed delete does not touch the current list or publish a list refresh',
    (t) => _check(
      t,
      second: const [_other, _target],
      expected: const [_other, _target],
      deleteSuccess: false,
      expectRefresh: false,
    ),
  );
  testWidgets(
    'ordinary delete still removes only the chosen row and publishes one refresh',
    (t) => _check(
      t,
      changeSearch: false,
      expected: const [_neighbor],
      expectRefresh: true,
    ),
  );
}
