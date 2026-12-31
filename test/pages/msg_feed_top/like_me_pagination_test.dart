import 'dart:async';
import 'dart:collection';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/msg/msg_like/data.dart';
import 'package:PiliPlus/pages/msg_feed_top/like_me/controller.dart';
import 'package:PiliPlus/pages/msg_feed_top/like_me/view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../visual_5681/support/visual_host.dart';

// Only the transport is replaced. Refresh, load-more, merging and cursor
// updates use the real controller methods called by LikeMePage.
class _ScriptedLikes extends LikeMeController {
  _ScriptedLikes(Iterable<FutureOr<LoadingState<MsgLikeData>>> pages)
    : pages = Queue.of(pages);

  final Queue<FutureOr<LoadingState<MsgLikeData>>> pages;
  final requests = <(int?, int?)>[];

  @override
  Future<LoadingState<MsgLikeData>> customGetData() async {
    requests.add((cursor, cursorTime));
    if (pages.isEmpty) throw StateError('Unexpected extra likes request');
    return pages.removeFirst();
  }

  List<int?> get latestIds =>
      loadingState.value.data.first.map((e) => e.id).toList();
  List<int?> get totalIds =>
      loadingState.value.data.second.map((e) => e.id).toList();
}

Success<MsgLikeData> _page({
  required int cursor,
  required int time,
  required bool isEnd,
  required List<int> ids,
  List<int> latest = const [],
}) => Success(
  MsgLikeData.fromJson({
    'latest': {
      'items': [
        for (final id in latest) {'id': id},
      ],
    },
    'total': {
      'cursor': {'id': cursor, 'time': time, 'is_end': isEnd},
      'items': [
        for (final id in ids) {'id': id},
      ],
    },
  }),
);

Map<String, Object?> _viewItem(int id) => {
  'id': id,
  'counts': 1,
  'like_time': 1700000000,
  'users': [
    {'mid': id, 'nickname': 'Synthetic liker $id'},
  ],
  'item': {'title': 'Like fixture $id', 'business': 'comment'},
};

Success<MsgLikeData> _likeResponse({
  required List<int> latest,
  Map<String, Object?>? total,
}) => Success(
  MsgLikeData.fromJson({
    'latest': {
      'items': [for (final id in latest) _viewItem(id)],
    },
    'total': ?total,
  }),
);

void main() {
  registerVisualFixtures();

  testWidgets(
    'latest-only refresh does not let the real view fetch page one twice',
    (tester) async {
      final ctr = _ScriptedLikes([
        _likeResponse(
          latest: [],
          total: {
            'cursor': {'id': 10, 'time': 100, 'is_end': true},
            'items': [_viewItem(1)],
          },
        ),
        _likeResponse(latest: [8]),
        // Terminal fixture for the erroneous third request. It makes a duplicate
        // visible without letting a regression keep generating requests.
        _likeResponse(
          latest: [8],
          total: {
            'cursor': {'id': 90, 'time': 900, 'is_end': true},
            'items': [],
          },
        ),
      ]);
      Get.put<LikeMeController>(ctr);
      await pumpVisual(tester, home: const LikeMePage());
      await tester.pumpAndSettle();
      expect(ctr.isEnd, isTrue);
      expect(ctr.totalIds, [1]);
      expect(ctr.requests, [(null, null)]);
      await ctr.onRefresh();
      final refreshIsEnd = ctr.isEnd;
      // The production sliver, not this test, invokes onLoadMore when it
      // builds the last item of the latest section with no total rows.
      await tester.pumpAndSettle();
      expect(find.text('Like fixture 8'), findsOneWidget);
      expect(ctr.latestIds, [8]);
      expect(ctr.totalIds, isEmpty);
      expect(refreshIsEnd, isTrue);
      expect(ctr.requests, [(null, null), (null, null)]);
      expect(ctr.pages, hasLength(1));
      expectVisualLayout(tester);
    },
  );

  for (final (label, token) in <(String, Map<String, Object?>?)>[
    ('no cursor', null),
    ('missing id', {'time': 200, 'is_end': false}),
    ('missing time', {'id': 20, 'is_end': false}),
    ('zero id', {'id': 0, 'time': 200, 'is_end': false}),
    ('nonpositive time', {'id': 20, 'time': -1, 'is_end': false}),
  ]) {
    test(
      '$label: fresh rows stay visible without permitting load-more',
      () async {
        final ctr = _ScriptedLikes([
          _page(cursor: 10, time: 100, isEnd: true, ids: [1]),
          _likeResponse(
            latest: [8],
            total: {
              'cursor': ?token,
              'items': [_viewItem(2)],
            },
          ),
          _page(cursor: 30, time: 300, isEnd: false, ids: [3]),
          _page(cursor: 40, time: 400, isEnd: true, ids: [4]),
        ]);
        addTearDown(ctr.onClose);
        await ctr.onRefresh();
        await ctr.onRefresh();
        expect(ctr.latestIds, [8]);
        expect(ctr.totalIds, [2]);
        await ctr.onLoadMore();
        expect(ctr.requests, [(null, null), (null, null)]);
        expect(ctr.isEnd, isTrue);
        expect((ctr.cursor, ctr.cursorTime), (null, null));
        // A subsequent valid response still reopens the feed normally.
        await ctr.onRefresh();
        await ctr.onLoadMore();
        expect(ctr.requests, [
          (null, null),
          (null, null),
          (null, null),
          (30, 300),
        ]);
        expect(ctr.totalIds, [3, 4]);
      },
    );
  }

  test(
    'an initial latest-only response stays terminal until a valid refresh',
    () async {
      final ctr = _ScriptedLikes([
        _likeResponse(latest: [8]),
        _page(cursor: 20, time: 200, isEnd: false, ids: [2]),
        _page(cursor: 30, time: 300, isEnd: true, ids: [3]),
      ]);
      addTearDown(ctr.onClose);
      await ctr.onRefresh();
      expect(ctr.latestIds, [8]);
      expect(ctr.totalIds, isEmpty);
      await ctr.onLoadMore();
      expect(ctr.requests, [(null, null)]);
      expect(ctr.isEnd, isTrue);
      await ctr.onRefresh();
      await ctr.onLoadMore();
      expect(ctr.requests, [(null, null), (null, null), (20, 200)]);
      expect(ctr.totalIds, [2, 3]);
    },
  );

  test(
    'last page → refresh → uses new cursor and appends only new results',
    () async {
      final ctr = _ScriptedLikes([
        _page(cursor: 10, time: 100, isEnd: false, ids: [1]),
        _page(cursor: 20, time: 200, isEnd: true, ids: [2]),
        _page(cursor: 30, time: 300, isEnd: false, ids: [3], latest: [31]),
        _page(cursor: 40, time: 400, isEnd: true, ids: [4], latest: [41]),
      ]);
      addTearDown(ctr.onClose);
      await ctr.onRefresh();
      await ctr.onLoadMore();
      expect(ctr.totalIds, [1, 2]);
      expect(ctr.isEnd, isTrue);
      await ctr.onLoadMore();
      expect(ctr.requests, [(null, null), (10, 100)]);

      await ctr.onRefresh();
      expect(ctr.totalIds, [3]);
      expect(ctr.isEnd, isFalse);
      await ctr.onLoadMore();
      expect(ctr.requests, [(null, null), (10, 100), (null, null), (30, 300)]);
      expect(ctr.totalIds, [3, 4]);
      expect(ctr.latestIds, [31, 41]);
      expect(ctr.isEnd, isTrue);
      await ctr.onLoadMore();
      expect(ctr.requests, hasLength(4));
    },
  );

  test('pending refresh does not unlock the old end; its success unlocks the new page', () async {
    final pending = Completer<LoadingState<MsgLikeData>>();
    final ctr = _ScriptedLikes([
      _page(cursor: 10, time: 100, isEnd: true, ids: [1]),
      pending.future,
      _page(cursor: 30, time: 300, isEnd: true, ids: [3]),
    ]);
    addTearDown(ctr.onClose);
    await ctr.onRefresh();
    final refresh = ctr.onRefresh();
    expect(ctr.isEnd, isTrue);
    await ctr.onLoadMore();
    expect(ctr.requests, [(null, null), (null, null)]);
    pending.complete(_page(cursor: 20, time: 200, isEnd: false, ids: [2]));
    await refresh;
    await ctr.onLoadMore();
    expect(ctr.requests.last, (20, 200));
    expect(ctr.totalIds, [2, 3]);
  });

  for (final empty in [false, true]) {
    test(
      empty
          ? 'empty refreshed page blocks load-more'
          : 'terminal refreshed page blocks load-more',
      () async {
        final ctr = _ScriptedLikes([
          _page(cursor: 10, time: 100, isEnd: false, ids: [1]),
          _page(cursor: 20, time: 200, isEnd: !empty, ids: empty ? [] : [2]),
        ]);
        addTearDown(ctr.onClose);
        await ctr.onRefresh();
        expect(ctr.isEnd, isFalse);
        await ctr.onRefresh();
        expect(ctr.isEnd, isTrue);
        expect(ctr.totalIds, empty ? isEmpty : [2]);
        // An empty total with a real cursor is still a terminal result; it is
        // distinct from an absent/partial cursor and may record that tuple.
        expect((ctr.cursor, ctr.cursorTime), (20, 200));
        await ctr.onLoadMore();
        expect(ctr.requests, [(null, null), (null, null)]);
      },
    );
  }

  test(
    'failed refresh preserves the terminal gate and a later retry can recover',
    () async {
      final ctr = _ScriptedLikes([
        _page(cursor: 10, time: 100, isEnd: true, ids: [1]),
        const Error('offline fixture'),
        _page(cursor: 30, time: 300, isEnd: false, ids: [3]),
        _page(cursor: 40, time: 400, isEnd: true, ids: [4]),
      ]);
      addTearDown(ctr.onClose);
      await ctr.onRefresh();
      await ctr.onRefresh();
      expect(ctr.loadingState.value, isA<Error>());
      expect(ctr.isEnd, isTrue);
      await ctr.onLoadMore();
      expect(ctr.requests, [(null, null), (null, null)]);
      await ctr.onReload();
      await ctr.onLoadMore();
      expect(ctr.requests, [
        (null, null),
        (null, null),
        (null, null),
        (30, 300),
      ]);
      expect(ctr.totalIds, [3, 4]);
    },
  );
}
