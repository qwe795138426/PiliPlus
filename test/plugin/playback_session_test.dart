import 'dart:async';

import 'package:PiliPlus/plugin/pl_player/utils/playback_retry.dart';
import 'package:PiliPlus/plugin/pl_player/utils/playback_session.dart';
import 'package:PiliPlus/plugin/pl_player/utils/playback_visibility.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'only the latest queued episode opens and publishes initialization',
    () async {
      final session = PlaybackSession();
      final opened = <int>[];
      final ready = <int>[];
      final slow = Completer<void>();
      Future<void> load(int id) => session.replace(
        autoplay: true,
        initialize: (current) async {
          opened.add(id);
          if (id == 1) await slow.future;
          if (current()) ready.add(id);
        },
      );
      final first = load(1);
      final second = load(2);
      final third = load(3);
      expect(session.loading, isTrue);
      expect(opened, [1]);
      slow.complete();
      await Future.wait([first, second, third]);
      expect(opened, [1, 3]);
      expect(ready, [3]);
      expect(session.loading, isFalse);
    },
  );

  test(
    'pause during init loads without playing; exit revokes callbacks',
    () async {
      final session = PlaybackSession();
      final events = <String>[];
      for (final exit in [false, true]) {
        final gate = Completer<void>();
        final pending = session.replace(
          autoplay: true,
          initialize: (current) async {
            await gate.future;
            if (!current()) return;
            events.add('ready');
            if (session.wantsPlay) events.add('play');
          },
        );
        if (exit) {
          session.invalidate();
        } else {
          session.select(false);
        }
        gate.complete();
        await pending;
      }
      expect(events, ['ready']);
      expect(session.active, isFalse);
      expect(session.loading, isFalse);
    },
  );

  test('foreground and audio focus only resume their own pause', () async {
    final session = PlaybackSession();
    await session.replace(autoplay: true, initialize: (_) async {});
    final background = session.select(false);
    expect(session.canResume(background), isTrue);
    session.select(false);
    expect(session.canResume(background), isFalse);
    session.select(true);
    final interrupt = session.select(false);
    await session.replace(autoplay: false, initialize: (_) async {});
    expect(session.canResume(interrupt), isFalse);
    expect(session.canResume(null), isFalse);
    session.invalidate();
    expect(session.canResume(session.intent), isFalse);
  });

  for (final live in [true, false]) {
    testWidgets('network recovery cannot play after pause (live: $live)', (
      tester,
    ) async {
      final session = PlaybackSession();
      final retry = PlaybackRetry();
      await session.replace(autoplay: true, initialize: (_) async {});
      final network = Completer<void>();
      final events = <String>[];
      Future<void> refresh() => session.reopen(
        openPaused: () async {
          events.add('open paused');
          await network.future;
        },
        play: () async => events.add('play'),
      );
      void error() => retry.schedule(live: live, retry: refresh);
      error();
      error();
      await tester.pump(const Duration(seconds: 3));
      await refresh();
      retry.suspend();
      session.select(false);
      error();
      network.complete();
      await tester.pump(const Duration(seconds: 12));
      expect(events, ['open paused']);
      session.select(true);
      retry.resume();
      error();
      await tester.pump(const Duration(seconds: 3));
      expect(events, ['open paused', 'open paused', 'play']);
      error();
      session.invalidate();
      retry.suspend();
      await tester.pump(const Duration(seconds: 12));
      expect(events, hasLength(3));
    });
  }

  test('late live open cannot resume after source change or exit', () async {
    for (final exit in [true, false]) {
      final session = PlaybackSession();
      await session.replace(autoplay: true, initialize: (_) async {});
      final gate = Completer<void>();
      final refresh = session.reopen(
        openPaused: () => gate.future,
        play: () async => fail('stale play'),
      );
      session.invalidate();
      final next = exit
          ? null
          : session.replace(autoplay: false, initialize: (_) async {});
      gate.complete();
      await refresh;
      await next;
      expect(session.wantsPlay, isFalse);
    }
  });

  testWidgets('manual listening, pause and PiP revoke delayed track changes', (
    tester,
  ) async {
    final policy = BackgroundVideoTrack();
    var video = '2';
    var playing = true;
    var pip = false;
    final writes = <String>[];
    void sync({bool audio = false}) => policy.sync(
      visible: false,
      audioOnly: audio,
      playing: true,
      canDisable: () => playing,
      eligible: () => !pip,
      read: (key) => key == 'vid' ? video : '1',
      select: (id) {
        writes.add(id);
        video = id;
      },
    );
    const delay = Duration(seconds: 2);
    sync();
    playing = false;
    await tester.pump(delay);
    expect(writes, isEmpty);
    playing = true;
    sync();
    await tester.pump(delay);
    pip = true;
    sync();
    expect(writes, ['no', '2']);
    pip = false;
    sync();
    await tester.pump(delay);
    sync(audio: true);
    pip = true;
    sync();
    expect(writes, ['no', '2', 'no']);
    policy.reset();
  });
}
