import 'dart:async';

import 'package:PiliPlus/pages/common/online_count_poller.dart';
import 'package:PiliPlus/utils/android/image_cache_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => AndroidImageCachePolicy.debugSetMode(0, null));

  testWidgets('slow loads coalesce episode switches and ignore stale results', (
    tester,
  ) async {
    var cid = 1;
    final replies = <Completer<String?>>[];
    final cids = <int>[];
    final published = <String>[];
    final poller =
        OnlineCountPoller(
            current: () => (aid: 1, bvid: '', cid: cid),
            fetch: (video) {
              cids.add(video.cid);
              final reply = Completer<String?>();
              replies.add(reply);
              return reply.future;
            },
            publish: published.add,
          )
          ..start()
          ..start();
    await tester.pump(const Duration(minutes: 1));
    expect(cids, [1]);
    cid = 2;
    poller.refresh();
    cid = 3;
    poller.refresh();
    replies[0].complete('old');
    await tester.pump();
    expect(cids, [1, 3]);
    expect(published, isEmpty);
    poller.stop();
    replies[1].complete('also old');
    await tester.pump(const Duration(minutes: 1));
    expect(cids, [1, 3]);
    expect(published, isEmpty);
  });

  testWidgets('failures back off to two minutes and success resets cadence', (
    tester,
  ) async {
    var calls = 0;
    final published = <String>[];
    final poller = OnlineCountPoller(
      current: () => (aid: 1, bvid: '', cid: 5),
      fetch: (_) async {
        calls++;
        if (calls == 1) throw StateError('offline');
        return calls < 6 ? null : 'ok';
      },
      publish: published.add,
    )..start();
    await tester.pump();
    for (final delay in [20, 40, 80, 120, 120, 10]) {
      final before = calls;
      await tester.pump(Duration(seconds: delay - 1));
      expect(calls, before);
      await tester.pump(const Duration(seconds: 1));
      expect(calls, before + 1);
    }
    expect(published, ['ok', 'ok']);
    poller.stop();
  });

  testWidgets('switch and foreground restart ignore previous backoff', (
    tester,
  ) async {
    var cid = 1;
    final calls = <int>[];
    final poller = OnlineCountPoller(
      current: () => (aid: 1, bvid: '', cid: cid),
      fetch: (video) async {
        calls.add(video.cid);
        return null;
      },
      publish: (_) => fail('null counts should never be published'),
    )..start();
    await tester.pump();
    await tester.pump(const Duration(seconds: 20));
    cid = 2;
    poller.refresh();
    await tester.pump();
    await tester.pump(const Duration(seconds: 20));
    expect(calls, [1, 1, 2, 2]);
    poller.stop();
    await tester.pump(const Duration(minutes: 3));
    expect(calls.length, 4);
    poller.start();
    await tester.pump();
    await tester.pump(const Duration(seconds: 20));
    expect(calls.length, 6);
    poller.stop();
  });

  testWidgets('thermal changes reschedule without a restart', (tester) async {
    var calls = 0;
    final published = <String>[];
    final poller = OnlineCountPoller(
      current: () => (aid: 1, bvid: '', cid: 1),
      fetch: (_) async => '${++calls}',
      publish: published.add,
    )..start();
    await tester.pump();
    AndroidImageCachePolicy.debugSetMode(0, 3);
    await tester.pump(const Duration(seconds: 29));
    expect(published, ['1']);
    await tester.pump(const Duration(seconds: 1));
    expect(published, ['1', '2']);
    AndroidImageCachePolicy.debugSetMode(0, 0);
    await tester.pump(const Duration(seconds: 10));
    expect(published, ['1', '2', '3']);
    poller.stop();
  });
}
