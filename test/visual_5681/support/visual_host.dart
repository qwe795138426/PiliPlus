import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:PiliPlus/models/common/theme/theme_color_type.dart';
import 'package:PiliPlus/models/user/info.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/font_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

const _fixtureDir = 'test/visual_5681/fixtures';
const visualFont = 'PiliVisualSC';
const _captureKey = ValueKey('visual-5681-capture');
const visualTimestamp = 1589284800; // 2020-05-12 12:00 UTC; no relative dates.
final visualDate = DateTime.fromMillisecondsSinceEpoch(
  visualTimestamp * 1000,
  isUtc: true,
);

String visualImage(int index) =>
    'https://fixture.invalid/cover-${index % 4}.png';

// Keep NetworkImgLayer, provider sizing/decoding and the real placeholder/fade
// pipeline. Only the cache's file acquisition is replaced. Unknown URLs fail
// the test rather than leaking a request or silently capturing a placeholder.
class _LocalImages extends Fake implements BaseCacheManager {
  final unexpected = <String>{};

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) async* {
    final uri = Uri.parse(url);
    final match = RegExp(r'^/(cover-[0-3]\.png)(?:@[^/]*)?$')
        .firstMatch(uri.path);
    if (uri.host != 'fixture.invalid' || match == null) {
      unexpected.add(url);
      throw StateError('Missing local image fixture: $url');
    }
    yield FileInfo(
      File('$_fixtureDir/${match[1]}'),
      FileSource.Cache,
      visualDate,
      url,
    );
  }
}

final _images = _LocalImages();

/// Call once in each visual test file. No path-provider, real Hive paths,
/// account activity, system clipboard or device font lookup.
void registerVisualFixtures() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.regAdapter();
    final bytes = Uint8List(0);
    GStorage.setting = await Hive.openBox('setting', bytes: bytes);
    GStorage.video = await Hive.openBox('video', bytes: bytes);
    GStorage.historyWord = await Hive.openBox('historyWord', bytes: bytes);
    GStorage.localCache = await Hive.openBox('localCache', bytes: bytes);
    GStorage.userInfo = await Hive.openBox<UserInfoData>(
      'userInfo',
      bytes: bytes,
    );
    GStorage.watchProgress = await Hive.openBox<int>(
      'watchProgress',
      bytes: bytes,
    );
    GStorage.reply = await Hive.openBox<Uint8List>('reply', bytes: bytes);
    Accounts.account = await Hive.openBox<LoginAccount>(
      'account',
      bytes: bytes,
    );
    CachedNetworkImageProvider.defaultCacheManager = _images;

    final loader = FontLoader(visualFont);
    for (final weight in ['Regular', 'Bold']) {
      loader.addFont(
        File('$_fixtureDir/SC-Fixture-$weight.otf')
            .readAsBytes()
            .then(ByteData.sublistView),
      );
    }
    await loader.load();
    // Tests normally get Ahem, including missing icons. Load the app's own
    // manifest rather than guessing package icon-font names or local SDK paths.
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final family in manifest) {
      final icons = FontLoader(family['family']);
      for (final entry in family['fonts']) {
        icons.addFont(rootBundle.load(entry['asset']));
      }
      await icons.load();
    }
  });
  setUp(() async {
    await Future.wait([
      GStorage.setting.clear(),
      GStorage.video.clear(),
      GStorage.historyWord.clear(),
      GStorage.localCache.clear(),
      GStorage.userInfo.clear(),
      GStorage.watchProgress.clear(),
      GStorage.reply!.clear(),
      Accounts.account.clear(),
    ]);
    await GStorage.setting.put(SettingBoxKey.appFont, visualFont);
    FontUtils.appFont = const (fontFamily: visualFont, isCustom: false);
    _images.unexpected.clear();
    String? clipboard;
    mockVisualChannel(SystemChannels.platform, (call) async {
      switch (call.method) {
        case 'Clipboard.setData':
          clipboard = call.arguments['text'];
        case 'Clipboard.getData':
          return clipboard == null ? null : {'text': clipboard};
        case 'Clipboard.hasStrings':
          return {'value': clipboard?.isNotEmpty == true};
      }
      return null; // platform UI/haptic requests have no side effects here.
    });
  });
  tearDown(() {
    Get.reset();
    expect(_images.unexpected, isEmpty);
  });
  tearDownAll(Hive.close);
}

void mockVisualChannel(
  MethodChannel channel,
  Future<Object?> Function(MethodCall) handler,
) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        ..setMockMethodCallHandler(channel, handler);
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
}

/// Real Chinese-localized GetMaterialApp, production theme and OS accessibility
/// signal. Pass production widgets as [home]; register only local fixture routes.
Future<void> pumpVisual(
  WidgetTester tester, {
  required Widget home,
  Size size = const Size(390, 780),
  Brightness brightness = Brightness.light,
  bool pureBlack = false,
  double textScale = 1,
  bool reducedMotion = false,
  Color? seed,
  bool isDynamic = false,
  List<GetPage>? getPages,
  List<NavigatorObserver> observers = const [],
  TransitionBuilder? builder,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  tester.platformDispatcher
    ..platformBrightnessTestValue = brightness
    ..accessibilityFeaturesTestValue = FakeAccessibilityFeatures(
      disableAnimations: reducedMotion,
    );
  addTearDown(() {
    tester.view
      ..resetPhysicalSize()
      ..resetDevicePixelRatio();
    tester.platformDispatcher
      ..clearPlatformBrightnessTestValue()
      ..clearAccessibilityFeaturesTestValue();
  });
  await GStorage.setting.put(SettingBoxKey.isPureBlackTheme, pureBlack);
  final color = seed ?? colorThemeTypes.first.color;
  ThemeData make(Brightness brightness) => ThemeUtils.getThemeData(
    colorScheme: color.asColorSchemeSeed(.material, brightness),
    isDark: brightness == .dark,
    isDynamic: isDynamic,
  );
  ThemeUtils.lightTheme = make(.light);
  ThemeUtils.darkTheme = make(.dark);
  ThemeUtils.themeMode = brightness == .dark ? .dark : .light;
  await tester.pumpWidget(
    RepaintBoundary(
      key: _captureKey,
      child: GetMaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeUtils.lightTheme,
        darkTheme: ThemeUtils.darkTheme,
        themeMode: ThemeUtils.themeMode,
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        navigatorObservers: observers,
        home: home,
        getPages: getPages,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: builder == null
              ? child!
              : Builder(builder: (context) => builder(context, child)),
        ),
      ),
    ),
  );
  await tester.pump();
  expectVisualLayout(tester);
}

/// RenderFlex overflows and other framework exceptions use the ordinary test
/// binding's error collector. Do not replace FlutterError.onError or filter it.
void expectVisualLayout(WidgetTester tester) {
  expect(
    tester.takeException(),
    isNull,
    reason: 'Layout or framework error in visual fixture',
  );
  expect(_images.unexpected, isEmpty);
}

/// Wait for pending native image decodes, without waiting for perpetual
/// progress/video tickers. Do not change the test clock while awaiting I/O.
Future<void> settleVisualImages(WidgetTester tester) async {
  for (var i = 0; i < 200 && imageCache.pendingImageCount != 0; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  expect(
    imageCache.pendingImageCount,
    0,
    reason: 'An image did not finish decoding',
  );
}

/// Export precisely the application viewport (including routes/overlays), at
/// 1 device pixel per logical pixel. PNG files never enter the asset manifest.
Future<void> saveVisual(WidgetTester tester, String name) async {
  if (!RegExp(r'^[a-z0-9][a-z0-9_-]*$').hasMatch(name)) {
    throw ArgumentError.value(name);
  }
  await settleVisualImages(tester);
  await tester.pump(const Duration(milliseconds: 250));
  expectVisualLayout(tester);
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_captureKey),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      final file = File('tmp/visual-5681/$name.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  });
  expectVisualLayout(tester);
}
