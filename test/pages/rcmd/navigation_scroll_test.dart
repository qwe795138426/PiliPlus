import 'dart:async';
import 'dart:typed_data';

import 'package:PiliPlus/common/motion.dart';
import 'package:PiliPlus/common/skeleton/skeleton.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/pages/rcmd/view.dart';
import 'package:PiliPlus/router/video_detail_route.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Feed extends RcmdController {
  final first = Completer<LoadingState>();

  @override
  Future<LoadingState> customGetData() => first.future;

  void complete() {
    first.complete(
      Success(
        List.generate(
          240,
          (index) => RcmdVideoItemModel.fromJson({
            'id': index + 1,
            'cid': index + 101,
            'goto': 'av',
            'title': 'fixture $index',
            'duration': 60,
            'pubdate': 1600000000,
            'owner': {'mid': 42, 'name': 'author'},
            'stat': {'view': index * 10, 'danmaku': index},
          }),
        ),
      ),
    );
  }
}

Future<_Feed> _home(
  WidgetTester tester, {
  Transition transition = Transition.native,
  bool reduced = false,
  bool loading = false,
  Widget Function()? detail,
}) async {
  await tester.binding.setSurfaceSize(const Size(420, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final feed = _Feed();
  Get.put<RcmdController>(feed);
  await tester.pumpWidget(
    GetMaterialApp(
      defaultTransition: transition,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child!,
      ),
      initialRoute: '/',
      getPages: [
        GetPage(
          name: '/',
          page: () => const Scaffold(body: RcmdPage()),
        ),
        GetPage(
          name: VideoDetailRoute.name,
          page:
              detail ??
              () => Scaffold(
                body: Text('cid ${Get.arguments['cid']}'),
              ),
        ),
      ],
    ),
  );
  if (!loading) {
    feed.complete();
    await tester.pumpAndSettle();
  }
  return feed;
}

double _opacity(WidgetTester tester) => tester
    .widget<SliverFadeTransition>(
      find.descendant(
        of: find.byType(SliverLoadReveal),
        matching: find.byType(SliverFadeTransition),
      ),
    )
    .opacity
    .value;

void main() {
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  tearDown(Get.reset);

  testWidgets('real card honors slide and quick back keeps the feed offset', (
    tester,
  ) async {
    final feed = await _home(tester, transition: .rightToLeft);
    feed.scrollController.jumpTo(600);
    await tester.pump();
    final card = find.byType(VideoCardV).hitTestable().first;
    final cid = tester.widget<VideoCardV>(card).videoItem.cid;
    await tester.tap(card);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 55));
    final route = Get.routing.route! as VideoDetailRoute;
    expect(route.transitionDuration, AppMotion.reveal);
    expect(route.reverseTransitionDuration, AppMotion.feedback);
    expect(
      tester.getTopLeft(find.text('cid $cid')).dx,
      inExclusiveRange(0, 420),
    );
    Get.back();
    await tester.pump();
    await tester.pump(AppMotion.feedback);
    await tester.pumpAndSettle();
    expect(find.text('cid $cid'), findsNothing);
    expect(Get.currentRoute, '/');
    expect(feed.scrollController.offset, 600);
    expect(_opacity(tester), 1);
    expect(Get.defaultTransition, Transition.rightToLeft);
  });

  testWidgets('late detail data cannot restart a reveal during pop', (
    tester,
  ) async {
    final loading = ValueNotifier(true);
    addTearDown(loading.dispose);
    await _home(
      tester,
      detail: () => Scaffold(
        body: ValueListenableBuilder(
          valueListenable: loading,
          builder: (_, value, _) => CustomScrollView(
            slivers: [
              SliverLoadReveal(
                loading: value,
                sliver: SliverToBoxAdapter(
                  child: Text(value ? 'loading' : 'ready'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('fixture 0'));
    await tester.pumpAndSettle();
    expect(find.text('loading'), findsOneWidget);
    Get.back();
    loading.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('ready'), findsOneWidget);
    final detail = find.ancestor(
      of: find.text('ready'),
      matching: find.byType(SliverFadeTransition),
    );
    expect(tester.widget<SliverFadeTransition>(detail).opacity.value, 1);
    await tester.pumpAndSettle();
    expect(Get.currentRoute, '/');
  });

  for (final reduced in [false, true]) {
    testWidgets('instant navigation and replacement (reduced=$reduced)', (
      tester,
    ) async {
      final selected = reduced ? Transition.fadeIn : Transition.noTransition;
      await _home(tester, transition: selected, reduced: reduced);
      await tester.tap(find.text('fixture 0'));
      await tester.pump();
      final route = Get.routing.route! as VideoDetailRoute;
      expect(route.transitionDuration, Duration.zero);
      expect(route.reverseTransitionDuration, Duration.zero);
      expect(route.animation!.isCompleted, isTrue);
      expect(find.text('cid 101'), findsOneWidget);
      PageUtils.toVideoPage(aid: 1, cid: 202, off: true);
      await tester.pumpAndSettle();
      expect(find.text('cid 202'), findsOneWidget);
      Get.back();
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/');
      expect(Get.defaultTransition, selected);
    });
  }

  testWidgets('reduced motion stops shimmer and skips loading fade', (
    tester,
  ) async {
    final feed = await _home(tester, reduced: true, loading: true);
    expect(find.byType(Skeleton), findsWidgets);
    expect(find.byType(ShaderMask), findsNothing);
    await tester.pumpAndSettle();
    feed.complete();
    await tester.pump();
    await tester.pump();
    expect(find.byType(VideoCardV), findsWidgets);
    expect(_opacity(tester), 1);
  });

  testWidgets('fixed scroll: 240 cards, one reveal, bounded live children', (
    tester,
  ) async {
    final feed = await _home(tester, loading: true);
    expect(find.byType(ShaderMask), findsWidgets);
    feed.complete();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(_opacity(tester), inExclusiveRange(.72, 1));
    await tester.pumpAndSettle();
    final first = tester.element(find.text('fixture 0'));
    var peak = 0;
    for (final step in [
      for (var i = 1; i <= 48; i++) i,
      for (var i = 47; i >= 0; i--) i,
    ]) {
      feed.scrollController.jumpTo(step * 360.0);
      await tester.pump(const Duration(milliseconds: 16));
      final count = find
          .byType(VideoCardV, skipOffstage: false)
          .evaluate()
          .length;
      if (count > peak) peak = count;
      expect(count, inInclusiveRange(1, 20));
      expect(_opacity(tester), 1);
      if (step == 48) {
        expect(first.mounted, isFalse);
        feed.loadingState.refresh();
        await tester.pump();
        expect(_opacity(tester), 1);
      }
    }
    await tester.pumpAndSettle();
    expect(find.text('fixture 0'), findsOneWidget);
    expect(feed.scrollController.offset, 0);
    for (final cover in tester.widgetList<NetworkImgLayer>(
      find.byType(NetworkImgLayer),
    )) {
      expect(cover.fadeInDuration, Duration.zero);
      expect(cover.fadeOutDuration, Duration.zero);
    }
    debugPrint('Fixed scroll: 96 steps, peak $peak mounted cards');
  });
}
