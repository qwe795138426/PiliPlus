import 'dart:async';

import 'package:PiliPlus/utils/android/video_refresh.dart';
import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const display = MethodChannel('flutter_display_mode');
  const hints = MethodChannel('piliplus/video-rate');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  DisplayMode mode(int hz) => DisplayMode(
    id: hz,
    width: 1080,
    height: 2400,
    refreshRate: hz.toDouble(),
  );
  Map<String, Object> json(int hz) => {
    'id': hz,
    'width': 1080,
    'height': 2400,
    'refreshRate': hz.toDouble(),
  };
  final calls = <Object>[];
  late Future<bool> Function() request;
  late Future<Map<String, Object>> Function() active;
  setUp(() {
    calls.clear();
    request = () async => true;
    active = () async => json(60);
    messenger
      ..setMockMethodCallHandler(
        display,
        (call) async => switch (call.method) {
          'getActiveMode' => await active(),
          'getSupportedModes' => [json(60), json(90), json(120)],
          _ => fail('unexpected display write: ${call.method}'),
        },
      )
      ..setMockMethodCallHandler(hints, (call) async {
        calls.add(call.arguments ?? call.method);
        return call.method == 'release' || await request();
      });
  });
  tearDown(() async {
    VideoRefresh.bind(null);
    await VideoRefresh.update(null);
    messenger
      ..setMockMethodCallHandler(display, null)
      ..setMockMethodCallHandler(hints, null);
  });

  test(
    '60/90/120 cadence and speed changes respect manual and power policy',
    () {
      final modes = [mode(60), mode(90), mode(120)];
      expect(matchRefreshRate(24, mode(60), modes), 120);
      expect(matchRefreshRate(30 * 1.5, mode(60), modes), 90);
      expect(matchRefreshRate(30 * 2, mode(90), modes), 60);
      expect(matchRefreshRate(30 * 2, mode(120), modes), isNull);
      bool allowed({
        bool enabled = false,
        bool pip = false,
        bool save = false,
        String? pref,
      }) => VideoRefresh.allowed(
        enabled: enabled,
        preference: pref,
        pip: pip,
        powerSave: save,
      );
      expect(allowed(), isFalse);
      expect(allowed(enabled: true, pref: DisplayMode.auto.toString()), isTrue);
      expect(allowed(enabled: true, pref: mode(90).toString()), isFalse);
      expect(allowed(enabled: true, pip: true), isFalse);
      expect(allowed(enabled: true, save: true), isFalse);
    },
  );

  test(
    'rejected requests retry; accepted hints release once and can reenter',
    () async {
      request = () async => false;
      await VideoRefresh.update(24);
      request = () async => true;
      await VideoRefresh.update(24);
      await VideoRefresh.update(24);
      await VideoRefresh.update(null);
      await VideoRefresh.update(null);
      await VideoRefresh.update(24);
      expect(calls, [120, 120, 'release', 120]);
    },
  );

  test('older display lookup cannot replace newer speed request', () async {
    final late = Completer<Map<String, Object>>();
    active = () => late.future;
    final old = VideoRefresh.update(24);
    active = () async => json(60);
    await VideoRefresh.update(45);
    late.complete(json(60));
    await old;
    expect(calls, [90]);
  });

  test(
    'late request rejection cannot clear a later owner after release',
    () async {
      final gate = Completer<bool>();
      final sent = Completer<void>();
      request = () {
        sent.complete();
        return gate.future;
      };
      final old = VideoRefresh.update(24);
      await sent.future;
      await VideoRefresh.update(null);
      request = () async => true;
      await VideoRefresh.update(45);
      gate.complete(false);
      await old;
      await VideoRefresh.update(45);
      expect(calls, [120, 'release', 90]);
    },
  );

  test(
    'window stop or PiP invalidates native hint even without Dart pause',
    () async {
      var notifications = 0;
      VideoRefresh.bind(() => notifications++);
      Future<void> available(bool value) => messenger.handlePlatformMessage(
        hints.name,
        hints.codec.encodeMethodCall(MethodCall('availability', value)),
        null,
      );
      await VideoRefresh.update(24);
      await available(false);
      await VideoRefresh.update(24);
      expect(calls, [120]);
      await available(true);
      await VideoRefresh.update(24);
      expect(calls, [120, 120]);
      expect(notifications, 2);
    },
  );
}
