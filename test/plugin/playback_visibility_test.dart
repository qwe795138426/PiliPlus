import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/plugin/pl_player/utils/playback_visibility.dart';
import 'package:PiliPlus/utils/android/video_refresh.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('background video track', () {
    late BackgroundVideoTrack gate;
    late Map<String, String> tracks;
    late List<String> writes;
    late bool eligible;
    const wait = Duration(seconds: 2);
    setUp(() {
      gate = BackgroundVideoTrack();
      tracks = {'vid': '3', 'aid': '1'};
      writes = [];
      eligible = true;
    });
    void sync({bool visible = false, bool playing = true, bool audio = false}) {
      gate.sync(
        visible: visible,
        audioOnly: audio,
        playing: playing,
        eligible: () => eligible,
        read: (key) => tracks[key] ?? '',
        select: (id) {
          writes.add(id);
          tracks['vid'] = id;
        },
      );
    }

    testWidgets('restore the same track even after a background pause', (
      tester,
    ) async {
      sync();
      await tester.pump(wait);
      expect(writes, ['no']);
      sync(playing: false);
      sync(visible: true, playing: false);
      sync(visible: true);
      expect(writes, ['no', '3']);
    });
    testWidgets('brief switches and delayed PiP do not disable video', (
      tester,
    ) async {
      sync();
      await tester.pump(const Duration(seconds: 1));
      sync(visible: true);
      await tester.pump(wait);
      sync();
      eligible = false;
      await tester.pump(wait);
      expect(writes, isEmpty);
    });
    testWidgets(
      'no audio, manual listening and paused playback stay untouched',
      (tester) async {
        sync(playing: false);
        await tester.pump(wait);
        sync(audio: true);
        await tester.pump(wait);
        tracks['aid'] = 'no';
        sync();
        await tester.pump(wait);
        expect(writes, isEmpty);
      },
    );
    testWidgets('source replacement cancels pending and active overrides', (
      tester,
    ) async {
      sync();
      gate.reset();
      await tester.pump(wait);
      expect(writes, isEmpty);
      sync();
      await tester.pump(wait);
      gate.reset();
      sync(visible: true);
      expect(writes, ['no']);
    });
  });
  test('network listening requires a separate audio URL', () {
    for (final url in [null, '', 'audio']) {
      final source = NetworkSource(videoSource: 'video', audioSource: url);
      expect(source.hasSeparateAudio, url == 'audio');
    }
  });
  test('offline listening requires a recorded DASH audio file', () {
    FileSource source(bool mp4, bool audio, {bool audioOnly = false}) =>
        FileSource.fromEntry(
          BiliDownloadEntryInfo(
            isCompleted: true,
            totalBytes: 4,
            downloadedBytes: 4,
            title: 'test',
            cover: '',
            preferedVideoQuality: 80,
            guessedTotalBytes: 4,
            totalTimeMilli: 1000,
            danmakuCount: 0,
            avid: 1,
            bvid: '',
            typeTag: '80',
            mediaType: mp4 ? 1 : 2,
            hasDashAudio: audio,
            audioOnly: audioOnly,
          )..entryDirPath = 'offline',
        );
    expect(source(true, true).hasSeparateAudio, isFalse);
    expect(source(false, false).hasSeparateAudio, isFalse);
    final dash = source(false, true);
    expect(dash.hasSeparateAudio, isTrue);
    final audio = source(false, true, audioOnly: true);
    expect(audio.audioSource, isNull);
    expect(audio.videoSource, dash.videoSource);
  });
  test('only visible video keeps the screen awake', () {
    expect(keepScreenAwake(visible: true, audioOnly: false), isTrue);
    expect(keepScreenAwake(visible: false, audioOnly: false), isFalse);
    expect(keepScreenAwake(visible: true, audioOnly: true), isFalse);
  });
  test('PiP may show danmaku but audio-only and hidden overlays stay idle', () {
    bool draw({bool pip = false, bool audio = false, double opacity = 1}) =>
        renderDanmaku(
          enabled: true,
          visible: false,
          pip: pip,
          audioOnly: audio,
          opacity: opacity,
        );
    expect(draw(), isFalse);
    expect(draw(pip: true), isTrue);
    expect(draw(pip: true, audio: true), isFalse);
    expect(draw(pip: true, opacity: 0), isFalse);
  });
  DisplayMode mode(int rate, {int w = 1080}) => DisplayMode(
    id: rate,
    width: w,
    height: 2400,
    refreshRate: rate.toDouble(),
  );
  test(
    'video cadence stays on the same resolution and avoids needless switches',
    () {
      final modes = [mode(60), mode(120), mode(48, w: 720), mode(96)];
      expect(matchRefreshRate(23.976, mode(60), modes), 96);
      expect(matchRefreshRate(25, mode(60), modes), isNull);
      expect(matchRefreshRate(30, mode(60), modes), isNull);
      expect(matchRefreshRate(24, mode(120), modes), isNull);
      expect(matchRefreshRate(double.nan, mode(60), modes), isNull);
      expect(matchRefreshRate(24, mode(120), modes, requested: 120), 120);
      expect(matchRefreshRate(48, mode(120), modes, requested: 120), 96);
      expect(matchRefreshRate(25, mode(120), modes, requested: 120), isNull);
      expect(matchRefreshRate(24, mode(0), modes), isNull);
    },
  );
}
