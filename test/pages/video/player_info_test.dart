import 'package:PiliPlus/pages/video/widgets/player_info.dart';
import 'package:PiliPlus/utils/android/image_cache_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

PlayerInfo info({
  int decoderDrops = 0,
  int outputDrops = 0,
  String hwdec = 'mediacodec',
}) => PlayerInfo(
  diagnostics: PlayerDiagnostics(
    hwdec: hwdec,
    vo: 'gpu',
    decoderDrops: decoderDrops,
    outputDrops: outputDrops,
  ),
  resolution: '1920x1080',
  advanced: const [('分辨率', '1920x1080'), ('播放速度', '1.0')],
);

Future<void> open(WidgetTester tester, PlayerInfo data) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('zh'), Locale('en')],
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showPlayerInfoDialog(context, info: data),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => AndroidImageCachePolicy.debugSetMode(0, 0));

  test('missing counters do not report zero or software decoding', () {
    final missing = PlayerDiagnostics.read((_) => '');
    expect(missing.decodeLabel, '解码未知');
    expect(missing.dropLabel, '—');
    expect(missing.frameRate, '—');
    final partial = PlayerDiagnostics.read(
      (key) => switch (key) {
        'container-fps' => '23.976',
        'frame-drop-count' => '7',
        _ => '',
      },
    );
    expect(partial.frameRate, '23.98 fps');
    expect(partial.dropLabel, '≥7');
  });

  testWidgets('hardware decode and clean output look healthy', (tester) async {
    await open(tester, info());
    expect(find.textContaining('硬件解码'), findsOneWidget);
    expect(find.textContaining('mediacodec'), findsOneWidget);
    expect(find.textContaining('丢帧'), findsOneWidget);
    expect(find.textContaining('丢帧 0'), findsOneWidget);
    expect(find.text('技术参数'), findsOneWidget);
  });

  testWidgets('dropped frames and software decode are flagged', (tester) async {
    await open(tester, info(hwdec: 'no', decoderDrops: 3, outputDrops: 4));
    expect(find.textContaining('软件解码'), findsOneWidget);
    expect(find.textContaining('软件解码 no'), findsOneWidget);
    expect(find.textContaining('丢帧 7'), findsOneWidget);
  });

  testWidgets('power saver and thermal states are visible', (tester) async {
    AndroidImageCachePolicy.debugSetMode(2, 5);
    await open(tester, info());
    expect(find.text('已开启'), findsOneWidget);
    expect(find.text('紧急'), findsOneWidget);
    expect(find.textContaining('Hz'), findsOneWidget);
    expect(find.text('高温保护 · 预览 1 张'), findsOneWidget);
    AndroidImageCachePolicy.debugSetMode(2, 0);
    await tester.pump();
    expect(find.text('省电 · 预览 2 张'), findsOneWidget);
  });

  testWidgets('unsupported thermal reporting is not shown as normal', (
    tester,
  ) async {
    AndroidImageCachePolicy.debugSetMode(0, null);
    await open(tester, info());
    expect(find.text('未开启'), findsOneWidget);
    expect(find.text('不支持或不可用'), findsOneWidget);
    expect(find.text('正常'), findsNothing);
  });

  testWidgets('technical parameters expand on demand', (tester) async {
    await open(tester, info());
    expect(find.text('播放速度'), findsNothing);
    await tester.tap(find.text('技术参数'));
    await tester.pumpAndSettle();
    expect(find.text('播放速度'), findsOneWidget);
    expect(find.text('1.0'), findsOneWidget);
  });
}
