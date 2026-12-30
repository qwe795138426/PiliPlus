import 'package:PiliPlus/plugin/pl_player/utils/playback_retry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('paused playback ignores late network errors until resumed', (
    tester,
  ) async {
    final retry = PlaybackRetry();
    var attempts = 0;
    void schedule() => retry.schedule(live: true, retry: () => attempts++);
    schedule();
    retry.suspend();
    schedule();
    await tester.pump(const Duration(seconds: 4));
    expect(attempts, 0);
    retry.resume();
    schedule();
    await tester.pump(const Duration(seconds: 3));
    expect(attempts, 1);
  });
  testWidgets('live error bursts schedule one retry and reset cancels it', (
    tester,
  ) async {
    final retry = PlaybackRetry();
    var attempts = 0;
    void schedule() => retry.schedule(live: true, retry: () => attempts++);
    schedule();
    schedule();
    await tester.pump(const Duration(seconds: 3));
    expect(attempts, 1);
    schedule();
    retry.reset();
    await tester.pump(const Duration(seconds: 3));
    expect(attempts, 1);
  });
  testWidgets('new episode does not inherit the previous retry or cooldown', (
    tester,
  ) async {
    final retry = PlaybackRetry();
    final attempts = <int>[];
    void schedule(int id) =>
        retry.schedule(live: false, retry: () => attempts.add(id));
    schedule(1);
    retry.reset();
    schedule(2);
    await tester.pump(const Duration(seconds: 3));
    schedule(2);
    await tester.pump(const Duration(seconds: 7));
    expect(attempts, [2]);
    schedule(2);
    await tester.pump(const Duration(seconds: 3));
    expect(attempts, [2], reason: 'cooldown starts at dispatch, not at error');
    schedule(2);
    await tester.pump(const Duration(seconds: 3));
    expect(attempts, [2, 2]);
    retry.reset();
  });
}
