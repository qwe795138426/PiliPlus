import 'package:PiliPlus/utils/android/image_cache_policy.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cover decode limit never enlarges small images', () {
    expect(VideoCoverMode.normal.decodeSize(300, 100), 300);
    for (final mode in [VideoCoverMode.lowMemory, VideoCoverMode.powerSave]) {
      expect(mode.decodeSize(300, 100), 200);
      expect(mode.decodeSize(150, 100), 150);
      expect(mode.decodeSize(null, 100), isNull);
      expect(mode.decodeSize(300, 100.25), 201);
    }
  });

  testWidgets('native cover mode refreshes only at startup and resume', (
    tester,
  ) async {
    var mode = 1;
    var calls = 0;
    final policy = AndroidImageCachePolicy(
      ImageCache(),
      32,
      readCoverMode: () {
        calls++;
        return mode;
      },
    );
    addTearDown(policy.dispose);
    expect(AndroidImageCachePolicy.coverMode, VideoCoverMode.lowMemory);
    mode = 2;
    policy.didChangeAppLifecycleState(AppLifecycleState.inactive);
    expect(calls, 1);
    policy.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(calls, 2);
    // The broadcast stream drives this without a resume.
    AndroidImageCachePolicy.debugSetMode(2, 0);
    expect(AndroidImageCachePolicy.coverMode, VideoCoverMode.powerSave);
    expect(AndroidImageCachePolicy.power.value.thermalLabel, '正常');
    AndroidImageCachePolicy.debugSetMode(2, 3);
    expect(AndroidImageCachePolicy.coverMode, VideoCoverMode.powerSave);
    expect(AndroidImageCachePolicy.power.value.previewLimit, 1);
    expect(AndroidImageCachePolicy.power.value.hot, isTrue);
    AndroidImageCachePolicy.debugSetMode(0, 6);
    expect(AndroidImageCachePolicy.power.value.thermalLabel, '即将关机');
    expect(AndroidImageCachePolicy.power.value.previewLimit, 1);
    // Heat outranks the saved mode until the native layer reports it cleared.
    mode = 0;
    policy.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(AndroidImageCachePolicy.coverMode, VideoCoverMode.powerSave);
    AndroidImageCachePolicy.debugSetMode(0, 0);
    expect(AndroidImageCachePolicy.coverMode, VideoCoverMode.normal);
    expect(AndroidImageCachePolicy.power.value.previewLimit, 3);
    expect(calls, 3);
  });

  testWidgets('native snapshot restores heat and a newer event wins', (
    tester,
  ) async {
    const channel = MethodChannel('piliplus/power');
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'snapshot');
        return {'mode': 0, 'thermal': 4};
      });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final policy = AndroidImageCachePolicy(ImageCache(), 48);
    addTearDown(policy.dispose);
    await tester.pump();
    expect(AndroidImageCachePolicy.power.value.hot, isTrue);
    policy.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(
        const MethodCall('changed', {'mode': 2, 'thermal': 0}),
      ),
      null,
    );
    await tester.pump();
    expect(AndroidImageCachePolicy.power.value.hot, isFalse);
    expect(AndroidImageCachePolicy.power.value.previewLimit, 2);
  });

  testWidgets('deferred trim is cancelled on a quick return', (tester) async {
    final cache = ImageCache();
    final policy = AndroidImageCachePolicy(cache, 64);
    addTearDown(policy.dispose);
    policy.didChangeAppLifecycleState(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 10));
    policy.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump(const Duration(minutes: 1));
    expect(cache.maximumSizeBytes, 64 << 20);
  });

  testWidgets('trim after 30 seconds paused and restore on return', (
    tester,
  ) async {
    final cache = ImageCache();
    final policy = AndroidImageCachePolicy(cache, 64);
    addTearDown(policy.dispose);
    expect(cache.maximumSizeBytes, 64 << 20);
    policy.didChangeAppLifecycleState(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 29));
    expect(cache.maximumSizeBytes, 64 << 20);
    await tester.pump(const Duration(seconds: 1));
    expect(cache.maximumSizeBytes, 32 << 20);
    policy.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(cache.maximumSizeBytes, 64 << 20);
  });

  for (final (budget, mode, thermal) in [
    (24, 0, 0),
    (48, 0, 0),
    (80, 2, 0),
    (80, 0, 3),
  ]) {
    testWidgets(
      'restrict background cache for tier $budget mode $mode thermal $thermal',
      (tester) async {
        final cache = ImageCache();
        final policy = AndroidImageCachePolicy(cache, budget);
        addTearDown(policy.dispose);
        await tester.pump();
        AndroidImageCachePolicy.debugSetMode(mode, thermal);
        policy.didChangeAppLifecycleState(AppLifecycleState.paused);
        await tester.pump(const Duration(seconds: 30));
        expect(cache.maximumSizeBytes, (budget << 20) ~/ 4);
      },
    );
  }

  testWidgets('quick return and visible inactive windows keep their budget', (
    tester,
  ) async {
    final cache = ImageCache();
    final policy = AndroidImageCachePolicy(cache, 24);
    addTearDown(policy.dispose);
    policy.didChangeAppLifecycleState(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 5));
    policy.didChangeAppLifecycleState(AppLifecycleState.inactive);
    await tester.pump(const Duration(minutes: 1));
    expect(cache.maximumSizeBytes, 24 << 20);
  });
}
