import 'dart:typed_data';

import 'package:PiliPlus/models_new/history/history.dart';
import 'package:PiliPlus/models_new/history/list.dart';
import 'package:PiliPlus/models_new/later/list.dart';
import 'package:PiliPlus/models_new/sub/sub/list.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/pages/history/widgets/item.dart';
import 'package:PiliPlus/pages/mine/widgets/card_list.dart';
import 'package:PiliPlus/pages/mine/widgets/history_item.dart';
import 'package:PiliPlus/pages/mine/widgets/later_item.dart';
import 'package:PiliPlus/pages/mine/widgets/sub_item.dart';
import 'package:PiliPlus/router/video_detail_route.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Selection implements MultiSelectBase<HistoryItemModel> {
  @override
  final enableMultiSelect = false.obs;
  @override
  int get checkedCount => 0;
  @override
  void handleSelect({bool checked = false, bool disableSelect = true}) {}
  @override
  void onRemove() {}
  @override
  void onSelect(HistoryItemModel item) {}
}

void main() {
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
  });
  tearDown(Get.reset);
  tearDownAll(Hive.close);

  for (final scale in [1.0, 1.6]) {
    for (final size in [const Size(320, 680), const Size(420, 800)]) {
      testWidgets('mine shelves use app text scale $scale at $size', (
        tester,
      ) async {
        await GStorage.setting.put(SettingBoxKey.defaultTextScale, scale);
        expect(Pref.defaultTextScale, scale);
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        const long = '这是一段很长的视频标题用于检查我的页面横向卡片的文字换行与可读性';
        final history = HistoryItemModel(
          title: '历史$long',
          history: History(oid: 42, cid: 44, business: 'archive'),
          duration: 120,
          progress: 42,
        );
        final later = LaterItemModel(
          title: '稍后$long',
          aid: 43,
          bvid: IdUtils.av2bv(43),
          cid: 45,
          duration: 120,
        );
        final sub = SubItemModel(id: 46, type: 11, title: '订阅$long');
        final controllers = List.generate(3, (_) => ScrollController());
        addTearDown(() {
          for (final controller in controllers) {
            controller.dispose();
          }
        });
        final refreshes = [0, 0, 0];
        await tester.pumpWidget(
          GetMaterialApp(
            defaultTransition: Transition.noTransition,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(Pref.defaultTextScale),
              ),
              child: child!,
            ),
            initialRoute: '/',
            getPages: [
              GetPage(
                name: '/',
                page: () => Scaffold(
                  body: StatefulBuilder(
                    builder: (context, setState) {
                      final items = [
                        MineHistoryItem(
                          item: history,
                          onPop: () => setState(() {
                            refreshes[0]++;
                            history.progress = 90;
                          }),
                        ),
                        MineLaterItem(
                          item: later,
                          onPop: () => refreshes[1]++,
                        ),
                        MineSubItem(item: sub, onPop: () => refreshes[2]++),
                      ];
                      return Column(
                        children: [
                          for (var i = 0; i < items.length; i++)
                            MineCardList(
                              controller: controllers[i],
                              itemCount: 1,
                              onEnd: () {},
                              itemBuilder: (_, _) => items[i],
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              GetPage(
                name: VideoDetailRoute.name,
                page: () => Scaffold(
                  body: Text('详情 cid ${Get.arguments['cid']}'),
                ),
              ),
              GetPage(
                name: '/favDetail',
                page: () => const Scaffold(body: Text('订阅详情')),
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();
        final shelves = find.byType(MineCardList);
        expect(shelves, findsNWidgets(3));
        final titles = [history.title!, later.title!, sub.title!];
        for (var i = 0; i < titles.length; i++) {
          final shelf = shelves.at(i);
          final title = find.text(' ${titles[i]}');
          expect(title, findsOneWidget);
          expect(tester.widget<Text>(title).maxLines, 2);
          expect(tester.getSize(title).height, greaterThan(28 * scale));
          expect(
            tester.getRect(title).bottom,
            lessThanOrEqualTo(tester.getRect(shelf).bottom),
          );
          expect(
            tester.getSize(shelf).height,
            closeTo(scale == 1 ? 180 : 204, .01),
          );
        }
        expect(tester.takeException(), isNull);
        expect(find.text('00:42/02:00'), findsOneWidget);

        await tester.tap(find.text(' ${history.title}'));
        await tester.pumpAndSettle();
        expect(find.text('详情 cid 44'), findsOneWidget);
        expect(Get.arguments['progress'], 42000);
        expect(refreshes, [0, 0, 0]);
        Get.back();
        await tester.pumpAndSettle();
        expect(refreshes, [1, 0, 0]);
        expect(find.text('01:30/02:00'), findsOneWidget);

        await tester.tap(find.text(' ${later.title}'));
        await tester.pumpAndSettle();
        expect(find.text('详情 cid 45'), findsOneWidget);
        expect(refreshes, [1, 0, 0]);
        Get.back();
        await tester.pumpAndSettle();
        expect(refreshes, [1, 1, 0]);

        await tester.tap(find.text(' ${sub.title}'));
        await tester.pumpAndSettle();
        expect(find.text('订阅详情'), findsOneWidget);
        Get.back();
        await tester.pumpAndSettle();
        expect(refreshes, [1, 1, 1]);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('history list caller can open and return from a video', (
    tester,
  ) async {
    final history = HistoryItemModel(
      title: '历史列表视频',
      history: History(oid: 42, cid: 44, business: 'archive'),
      videos: 1,
      viewAt: 1600000000,
    );
    await tester.pumpWidget(
      GetMaterialApp(
        defaultTransition: Transition.noTransition,
        initialRoute: '/',
        getPages: [
          GetPage(
            name: '/',
            page: () => Scaffold(
              body: SizedBox(
                height: 110,
                child: HistoryItem(
                  item: history,
                  ctr: _Selection(),
                  onDelete: (_, _) {},
                ),
              ),
            ),
          ),
          GetPage(
            name: VideoDetailRoute.name,
            page: () => const Scaffold(body: Text('历史详情页')),
          ),
        ],
      ),
    );
    await tester.tap(find.text('历史列表视频'));
    await tester.pumpAndSettle();
    expect(find.text('历史详情页'), findsOneWidget);
    Get.back();
    await tester.pumpAndSettle();
    expect(find.text('历史列表视频'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
