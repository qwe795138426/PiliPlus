// In each disposable project, place this alongside discovery_test.dart.
import 'dart:async';

import 'package:PiliPlus/common/skeleton/video_card_v.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/common/widgets/video_popup_menu.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/pages/rcmd/view.dart';
import 'package:PiliPlus/router/video_detail_route.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'support/visual_host.dart';

class _Feed extends RcmdController {
  final load = Completer<LoadingState>();
  int requests = 0;
  @override
  Future<LoadingState> customGetData() {
    requests++;
    return load.future;
  }

  void send() => load.complete(
    Success(
      List.generate(
        60,
        (i) => RcmdVideoItemModel.fromJson({
          'id': 42 + i,
          'bvid': IdUtils.av2bv(42 + i),
          'cid': 101 + i,
          'goto': 'av',
          'pic': visualImage(i),
          'title': i == 1
              ? '水岸日常'
              : i.isEven
              ? '沿着城市的水岸，发现日常里的另一种风景'
              : '把一段普通的路，走成值得收藏的城市观察记录 $i',
          'duration': i == 3 ? 36655 : 488 + i * 31,
          'pubdate': visualTimestamp,
          'owner': {'mid': 42 + i, 'name': i.isEven ? '水岸观察室' : '沿途记录'},
          'stat': {'view': 125600 + i * 800, 'danmaku': 862 + i * 12},
          'is_followed': i == 1 ? 1 : 0,
          'rcmd_reason': i == 0 ? {'content': '编辑精选'} : null,
        }),
      ),
    ),
  );
}

void main() {
  registerVisualFixtures();
  for (final (w, k, mode, oled, cardWidth) in [
    (360.0, 1.0, Brightness.light, false, 240.0),
    (320.0, 1.6, Brightness.dark, false, 240.0),
    (390.0, 1.3, Brightness.dark, true, 240.0),
    (333.0, 1.0, Brightness.light, false, 150.0),
    (740.0, 1.0, Brightness.dark, false, 240.0),
    (412.0, 2.0, Brightness.light, false, 240.0),
    (1024.0, 1.0, Brightness.light, false, 240.0),
  ]) {
    testWidgets('recommendation surface and detail return $w', (t) async {
      await GStorage.setting.put(SettingBoxKey.recommendCardWidth, cardWidth);
      final feed = _Feed();
      Get.put<RcmdController>(feed);
      await pumpVisual(
        t,
        home: const Scaffold(body: RcmdPage()),
        size: Size(w, w == 740 ? 360 : 820),
        seed: w == 740 || w == 412 ? const Color(0xff00897b) : null,
        isDynamic: w == 740 || w == 412,
        brightness: mode,
        pureBlack: oled,
        textScale: k,
        reducedMotion: true,
        getPages: [
          GetPage(
            name: VideoDetailRoute.name,
            page: () => Scaffold(body: Text('detail ${Get.arguments['cid']}')),
          ),
        ],
      );
      final sk = t.getRect(find.byType(VideoCardVSkeleton).first);
      await saveVisual(t, 'recommend-loading-${w.toInt()}');
      feed.send();
      await t.pump(Duration.zero);
      await t.pump(const Duration(milliseconds: 300));
      await saveVisual(t, 'recommend-loaded-${w.toInt()}');
      final card = find.byType(VideoCardV).first;
      final cover = t.getRect(
        find.descendant(of: card, matching: find.byType(NetworkImgLayer)).first,
      );
      final menu = t.getRect(
        find.descendant(of: card, matching: find.byType(VideoPopupMenu)),
      );
      final title = t.getRect(
        find.descendant(of: card, matching: find.textContaining('沿着城市')),
      );
      final box = t.getRect(card);
      final theme = CardTheme.of(t.element(card));
      final colors = ColorScheme.of(t.element(card));
      final surface = t.widget<Card>(
        find.descendant(of: card, matching: find.byType(Card)),
      );
      expect(surface.color, colors.surfaceContainerLow);
      expect(surface.color, isNot(colors.surface));
      expect(theme.elevation, 0);
      final shape = theme.shape! as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.circular(12));
      if (oled) {
        expect(colors.surface, Colors.black);
        expect(shape.side.width, 0.8);
        expect(shape.side.color.a, inExclusiveRange(0, 0.6));
      } else {
        expect(shape.side, BorderSide.none);
      }
      debugPrint('skeleton=$sk card=$box cover=$cover title=$title menu=$menu');
      expect(box, sk);
      expect(cover.topLeft, box.topLeft);
      expect(cover.width, closeTo(box.width, .01));
      expect(cover.width / cover.height, closeTo(1.6, .01));
      expect(menu.size, const Size.square(44));
      expect(title.left, closeTo(box.left + 6, .01));
      expect(title.bottom, lessThanOrEqualTo(menu.top + .01));
      final short = t.getRect(find.text('水岸日常'));
      final owner = t.getRect(find.text('水岸观察室').first);
      final nextOwner = t.getRect(find.text('沿途记录').first);
      expect(title.height, closeTo(2 * short.height, .01));
      expect(short.center.dy, closeTo(title.center.dy, .01));
      expect(nextOwner.top, closeTo(owner.top, .01));
      expect(owner.top, greaterThanOrEqualTo(title.bottom - .01));
      expect(owner.right, lessThanOrEqualTo(menu.left + .01));
      expect(
        t.widget<Text>(find.text('水岸观察室').first).semanticsLabel,
        'UP：水岸观察室',
      );
      if (k == 1) {
        expect(box.bottom - cover.bottom, closeTo(86, .01));
        expect(nextOwner.top - short.bottom, lessThanOrEqualTo(12));
      }
      expect(find.text('已关注'), findsOneWidget);
      expect(find.text('编辑精选'), findsOneWidget);
      expect(find.text('08:08'), findsOneWidget);
      expect(find.text('水岸观察室'), findsWidgets);
      expect(feed.requests, 1);
      expectVisualLayout(t);
      await t.tapAt(cover.center);
      await t.pumpAndSettle();
      expect(find.text('detail 101'), findsOneWidget);
      Get.back();
      await t.pumpAndSettle();
      expect(find.text('detail 101', skipOffstage: false), findsNothing);
      expect(card.hitTestable(), findsOneWidget);
      expect(feed.scrollController.offset, 0);
      expect(feed.requests, 1);
      await t.tapAt(menu.topLeft + const Offset(6, 6));
      await t.pumpAndSettle();
      expect(find.text(IdUtils.av2bv(42)), findsOneWidget);
      expect(find.text('detail 101'), findsNothing);
      Get.back();
      await t.pumpAndSettle();
      expect(find.text(IdUtils.av2bv(42), skipOffstage: false), findsNothing);
      expect(card.hitTestable(), findsOneWidget);
      expect(feed.requests, 1);
      expectVisualLayout(t);
    });
  }
}
