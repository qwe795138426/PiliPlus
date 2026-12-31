import 'dart:async';
import 'dart:collection';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/msg/msg_like/data.dart';
import 'package:PiliPlus/pages/msg_feed_top/like_me/controller.dart';
import 'package:flutter_test/flutter_test.dart';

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

void main() {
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
