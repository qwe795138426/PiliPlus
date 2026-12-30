import 'dart:async';

import 'package:PiliPlus/pages/live_room/interaction_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'late tokens, history and events stay with their original visit',
    () async {
      final visits = LiveMessageSession();
      final events = <String>[];
      final token = Completer<String>();
      final old = visits.start(1)!;
      final pending = token.future.then((value) {
        if (old()) events.add(value);
      });
      expect(visits.start(1), isNull);
      visits.stop();
      final resumed = visits.start(1)!;
      if (resumed()) events.add('room 1 resumed');
      final other = visits.start(2)!;
      if (resumed()) events.add('stale history');
      if (other()) events.add('room 2 message');
      token.complete('late token');
      await pending;
      visits.stop();
      expect(other(), isFalse);
      expect(events, ['room 1 resumed', 'room 2 message']);
    },
  );

  testWidgets(
    'old like reply cannot clear newer taps or show the wrong toast',
    (tester) async {
      final batch = LiveLikeBatch();
      final sends = <(int, int)>[];
      final replies = <bool Function()>[];
      void send(int room, int clicks, bool Function() current) {
        sends.add((room, clicks));
        replies.add(current);
      }

      const delay = Duration(milliseconds: 800);
      batch
        ..down(4)
        ..up(send)
        ..down(4)
        ..up(send);
      await tester.pump(delay);
      expect(sends, [(4, 2)]);
      expect(replies.first(), isTrue);
      batch
        ..down(4)
        ..up(send);
      expect(replies.first(), isFalse);
      expect(batch.count.value, 1);
      await tester.pump(delay);
      expect(sends, [(4, 2), (4, 1)]);
      expect(replies.last(), isTrue);
      batch.reset();
      expect(replies.last(), isFalse);
    },
  );

  testWidgets(
    'a completed hold replaces one tap; cancelled and stale holds do not send',
    (tester) async {
      final batch = LiveLikeBatch();
      final sends = <(int, int)>[];
      void send(int room, int clicks, bool Function() current) {
        if (current()) sends.add((room, clicks));
      }

      final old = batch.down(4);
      batch.reset();
      final current = batch.down(5);
      batch.finishPress(old, send, clicks: 30);
      expect(batch.count.value, 1);
      batch.finishPress(current, send, clicks: 30);
      expect(sends, [(5, 30)]);
      expect(batch.count.value, 0);
      batch.finishPress(batch.down(5), send, clicks: 0);
      await tester.pump(const Duration(seconds: 1));
      expect(sends, [(5, 30)]);
      batch.finishPress(batch.down(5), send, clicks: 1);
      batch.finishPress(batch.down(5), send, clicks: 0);
      await tester.pump(const Duration(seconds: 1));
      expect(sends, [(5, 30), (5, 1)]);
    },
  );

  testWidgets('background cancels likes; new room starts a fresh batch', (
    tester,
  ) async {
    final batch = LiveLikeBatch();
    final sends = <(int, int)>[];
    void send(int room, int clicks, bool Function() current) {
      if (current()) sends.add((room, clicks));
    }

    batch
      ..down(5)
      ..up(send);
    await tester.pump(const Duration(milliseconds: 799));
    batch
      ..reset()
      ..up(send);
    await tester.pump(const Duration(seconds: 1));
    expect(sends, isEmpty);
    batch
      ..down(5)
      ..up(send)
      ..down(6)
      ..up(send)
      ..up(send);
    await tester.pump(const Duration(seconds: 1));
    expect(sends, [(6, 1)]);
    expect(batch.count.value, 0);
  });
}
