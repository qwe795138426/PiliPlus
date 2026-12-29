import 'dart:math' as math;

import 'package:PiliPlus/common/motion.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/appbar/appbar.dart';
import 'package:PiliPlus/common/widgets/custom_toast.dart' as feedback;
import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/floating_navigation_bar.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/loading_widget/m3e_loading_indicator.dart';
import 'package:PiliPlus/common/widgets/main_layout.dart';
import 'package:PiliPlus/common/widgets/main_navigation.dart';
import 'package:PiliPlus/common/widgets/modal_bottom_sheet_layout.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/pages/setting/pages/play_speed_set.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'support/visual_host.dart';

final _destinations = [
  for (final type in NavigationBarType.values)
    (label: type.label, icon: type.icon, selectedIcon: type.selectIcon),
];

// A harness for the actual shell & status components. Only the chosen page
// slot and callbacks are fixtures; no duplicate implementation of AppBar,
// navigation, retry, overlays, or production settings lives here.
class _Shell extends StatefulWidget {
  const _Shell({
    this.side = false,
    this.drawer = false,
    this.hideLabels = false,
    this.floating = false,
    this.material3 = true,
    this.onRetry,
    this.onSelect,
  });
  final bool side, drawer, hideLabels, floating, material3;
  final VoidCallback? onRetry;
  final ValueChanged<int>? onSelect;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int index = 0;
  void select(int value) {
    setState(() => index = value);
    widget.onSelect?.call(value);
  }

  @override
  Widget build(BuildContext context) => Material(
    child: MainLayout(
      sideBar: widget.side
          ? MainSideNavigation(
              items: _destinations,
              index: index,
              onSelect: select,
              leading: Column(
                mainAxisSize: .min,
                children: [
                  NetworkImgLayer(
                    src: visualImage(1),
                    type: .avatar,
                    width: 36,
                    height: 36,
                  ),
                  IconButton(
                    tooltip: '搜索',
                    onPressed: () {},
                    icon: const Icon(Icons.search_rounded),
                  ),
                ],
              ),
              drawer: widget.drawer,
              hideLabels: widget.hideLabels,
            )
          : null,
      bottomNav: widget.side
          ? null
          : MainBottomNavigation(
              items: _destinations,
              index: index,
              onSelect: select,
              floating: widget.floating,
              material3: widget.material3,
            ),
      body: DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: Text(_destinations[index].label),
            actions: [
              PopupMenuButton<int>(
                tooltip: '更多',
                onSelected: select,
                itemBuilder: (_) => [
                  for (var i = 0; i < 3; i++)
                    CheckedPopupMenuItem(
                      value: i,
                      checked: i == index,
                      child: Text(_destinations[i].label),
                    ),
                ],
              ),
            ],
            bottom: index == 2
                ? null
                : TabBar(
                    isScrollable: true,
                    tabAlignment: .start,
                    tabs: index == 0
                        ? const [
                            Tab(text: '推荐'),
                            Tab(text: '热门'),
                            Tab(text: '直播'),
                          ]
                        : const [
                            Tab(text: '全部'),
                            Tab(text: '投稿'),
                            Tab(text: '专栏'),
                          ],
                  ),
          ),
          body: CustomScrollView(
            slivers: [
              HttpError(
                errMsg: widget.onRetry == null ? null : '暂时无法加载内容，请稍后再试',
                onReload: widget.onRetry,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Selection extends Fake implements MultiSelectBase {
  final count = 1.obs;
  int removes = 0;

  @override
  int get checkedCount => count.value;
  @override
  void handleSelect({bool checked = false, bool disableSelect = true}) =>
      count.value = checked ? 12 : 0;
  @override
  void onRemove() => removes++;
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

void main() {
  registerVisualFixtures();

  test('theme preserves a supplied scheme, ink contrast and the explicit font weight', () async {
    await GStorage.setting.put(
      SettingBoxKey.appFontWeightV2,
      3,
    ); // explicit Regular
    for (final brightness in Brightness.values) {
      for (final oled in [false, true]) {
        await GStorage.setting.put(SettingBoxKey.isPureBlackTheme, oled);
        final supplied = ColorScheme.fromSeed(
          seedColor: Colors.indigo,
          brightness: brightness,
        );
        final theme = ThemeUtils.getThemeData(
          colorScheme: supplied,
          isDynamic: true,
          isDark: brightness == .dark,
        );
        final c = theme.colorScheme;
        expect(c.primary, supplied.primary);
        expect(theme.tabBarTheme.indicatorSize, TabBarIndicatorSize.label);
        expect(theme.tabBarTheme.indicatorColor, c.primary);
        expect(theme.tabBarTheme.unselectedLabelColor, c.onSurfaceVariant);
        final panel = theme.cardTheme.shape! as RoundedRectangleBorder;
        expect(theme.cardTheme.elevation, 0);
        expect(theme.cardTheme.color, c.surfaceContainer);
        expect(theme.cardTheme.color, isNot(theme.scaffoldBackgroundColor));
        expect(panel.borderRadius, BorderRadius.circular(12));
        if (brightness == .dark && oled) {
          expect(panel.side.width, 0.8);
          expect(panel.side.color.a, greaterThan(0));
          expect(panel.side.color.a, lessThan(0.6));
        } else {
          expect(panel.side, BorderSide.none);
        }
        final selected = Style.panelShape(c, selected: true);
        expect(selected.side.width, greaterThan(panel.side.width));
        expect(selected.side.color, c.primary);
        expect(theme.textTheme.titleLarge?.fontFamily, visualFont);
        expect(theme.textTheme.titleLarge?.fontWeight, FontWeight.w400);
        expect(theme.textTheme.bodyMedium?.height, 1.5);
        var minimum = double.infinity;
        for (final (ink, surface) in [
          (c.onSurface, c.surface),
          (c.onSurfaceVariant, c.surface),
          (c.onSurface, c.surfaceContainer),
          (c.onSurfaceVariant, c.surfaceContainer),
          (
            theme.navigationBarTheme.labelTextStyle!.resolve({
              .selected,
            })!.color!,
            theme.navigationBarTheme.backgroundColor!,
          ),
          (c.onPrimaryContainer, c.primaryContainer),
          (c.onSecondaryContainer, c.secondaryContainer),
          (c.onSurfaceVariant, theme.dialogTheme.backgroundColor!),
          (theme.listTileTheme.titleTextStyle!.color!, c.surface),
          (theme.listTileTheme.subtitleTextStyle!.color!, c.surface),
          (
            theme.popupMenuTheme.labelTextStyle!.resolve({})!.color!,
            theme.popupMenuTheme.color!,
          ),
          (c.onInverseSurface, c.inverseSurface),
        ]) {
          final ratio = _contrast(ink, surface);
          minimum = math.min(minimum, ratio);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason: '$brightness OLED=$oled: $ink / $surface',
          );
        }
        debugPrint(
          'Foundation ink pairs: ${brightness.name}, OLED=$oled, minimum ${minimum.toStringAsFixed(2)}:1',
        );
        if (brightness == .dark && oled) {
          expect(c.surface, Colors.black);
          expect(theme.scaffoldBackgroundColor, Colors.black);
          expect(theme.navigationRailTheme.backgroundColor, Colors.black);
          expect(c.surfaceContainerHigh.computeLuminance(), greaterThan(0));
        }
      }
    }
    await GStorage.setting.put(
      SettingBoxKey.appFontWeightV2,
      6,
    ); // explicitly Bold
    final bold = ThemeUtils.getThemeData(
      colorScheme: const ColorScheme.light(),
      isDynamic: false,
    );
    expect(bold.textTheme.bodySmall?.fontWeight, FontWeight.w700);
  });

  testWidgets('light: retry, tab selection and Material destination reselect', (
    tester,
  ) async {
    final selected = <int>[];
    var retries = 0;
    await pumpVisual(
      tester,
      home: _Shell(onSelect: selected.add, onRetry: () => retries++),
    );
    await tester.tap(find.text('点击重试'));
    expect(retries, 1);
    await tester.tap(find.text('热门'));
    await tester.pumpAndSettle();
    expect(
      DefaultTabController.of(tester.element(find.byType(TabBar))).index,
      1,
    );
    await tester.tap(find.text('动态'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(MainBottomNavigation),
        matching: find.text('动态'),
      ),
    );
    await tester.pumpAndSettle();
    expect(selected, [1, 1]);
    await saveVisual(tester, 'foundation-light');
  });

  testWidgets(
    'dark: compact bottom bar, menu selection and barrier dismissal',
    (tester) async {
      final selected = <int>[];
      await pumpVisual(
        tester,
        brightness: .dark,
        home: _Shell(material3: false, onSelect: selected.add),
      );
      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<BottomNavigationBar>(find.byType(BottomNavigationBar))
            .currentIndex,
        2,
      );
      await tester.tap(find.byTooltip('更多'));
      await tester.pumpAndSettle();
      await saveVisual(tester, 'foundation-dark-menu');
      await tester.tap(
        find.byWidgetPredicate(
          (widget) => widget is CheckedPopupMenuItem<int> && widget.value == 1,
        ),
      );
      await tester.pumpAndSettle();
      expect(selected, [2, 1]);
      await tester.tap(find.byTooltip('更多'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(36, 540));
      await tester.pumpAndSettle();
      expect(selected, [2, 1]);
    },
  );

  testWidgets(
    'OLED: floating shell and readable wrapped retry at 320 dp / 180%',
    (tester) async {
      var selected = 0;
      await pumpVisual(
        tester,
        size: const Size(320, 680),
        textScale: 1.8,
        brightness: .dark,
        pureBlack: true,
        reducedMotion: true,
        home: _Shell(
          floating: true,
          onRetry: () {},
          onSelect: (i) => selected = i,
        ),
      );
      await tester.tap(find.text('动态'));
      await tester.pumpAndSettle();
      expect(selected, 1);
      final context = tester.element(find.byType(HttpError));
      expect(MediaQuery.textScalerOf(context).scale(14), closeTo(25.2, .001));
      expect(
        Grid.scaledExtent(context, base: 110, textHeight: 72),
        closeTo(167.6, .001),
      );
      expect(Style.pageInset(320), 12);
      expect(
        tester
            .widget<NavigationBar>(
              find.descendant(
                of: find.byType(FloatingNavigationBar),
                matching: find.byType(NavigationBar),
              ),
            )
            .animationDuration,
        Duration.zero,
      );
      await saveVisual(tester, 'foundation-oled-large');
    },
  );

  testWidgets(
    'large confirmation can cancel, pop or confirm without firing twice',
    (tester) async {
      var count = 0;
      await pumpVisual(
        tester,
        size: const Size(320, 580),
        textScale: 1.7,
        reducedMotion: true,
        brightness: .dark,
        pureBlack: true,
        home: const _Shell(),
      );
      final context = tester.element(find.byType(HttpError));
      Future<bool> open() => showConfirmDialog(
        context: context,
        title: const Text('移除已选内容？'),
        content: const Text('本次选择只会影响已选中的条目。'),
        onConfirm: () => count++,
      );
      final cancelled = open();
      await tester.pumpAndSettle();
      await saveVisual(tester, 'foundation-dialog-large');
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(await cancelled, isFalse);
      final back = open();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(await back, isFalse);
      expect(count, 0);
      final confirmed = open();
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      expect(await confirmed, isTrue);
      expect(count, 1);
    },
  );

  for (final drawer in [false, true]) {
    testWidgets(
      'side navigation selects and preserves local image (drawer=$drawer)',
      (tester) async {
        var selected = 0;
        await pumpVisual(
          tester,
          size: drawer ? const Size(960, 640) : const Size(680, 320),
          textScale: drawer ? 1.6 : 1.2,
          home: _Shell(
            side: true,
            drawer: drawer,
            hideLabels: !drawer,
            onSelect: (i) => selected = i,
          ),
        );
        final button = find.byIcon(Icons.person_outline);
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(selected, 2);
        await settleVisualImages(tester);
        final raws = find.descendant(
          of: find.byType(NetworkImgLayer),
          matching: find.byType(RawImage),
        );
        expect(
          tester.widgetList<RawImage>(raws).any((e) => e.image != null),
          isTrue,
        );
        if (drawer) await saveVisual(tester, 'foundation-tablet-drawer');
        expectVisualLayout(tester);
      },
    );
  }

  testWidgets(
    'real speed sheet: bounded tablet width, drag to dismiss, choose entry',
    (tester) async {
      await pumpVisual(
        tester,
        size: const Size(960, 600),
        brightness: .dark,
        home: const PlaySpeedPage(),
      );
      Future<void> open() async {
        await tester.tap(find.widgetWithText(FilledButton, '1.5'));
        await tester.pumpAndSettle();
      }

      await open();
      final row = find.text('设置为默认倍速');
      expect(row, findsOneWidget);
      expect(
        tester.getSize(find.byType(ModalBottomSheetLayout)).width,
        lessThanOrEqualTo(640),
      );
      await saveVisual(tester, 'foundation-tablet-sheet');
      await tester.fling(row, const Offset(0, 240), 1100);
      await tester.pumpAndSettle();
      expect(row, findsNothing);
      await open();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(Pref.playSpeedDefault, 1.5);
    },
  );

  testWidgets(
    'compact contextual toolbar retains count, all commands and cancel',
    (tester) async {
      final controller = _Selection();
      var moves = 0;
      await pumpVisual(
        tester,
        size: const Size(320, 640),
        textScale: 1.8,
        home: Scaffold(
          appBar: MultiSelectAppBarWidget(
            visible: true,
            ctr: controller,
            actions: [
              TextButton(onPressed: () {}, child: const Text('复制')),
              TextButton(onPressed: () => moves++, child: const Text('移动')),
            ],
            child: AppBar(title: const Text('管理')),
          ),
        ),
      );
      await tester.tap(find.byTooltip('全选'));
      await tester.pumpAndSettle();
      expect(controller.checkedCount, 12);
      expect(find.text('12'), findsOneWidget);
      await tester.ensureVisible(find.text('移动'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('移动'));
      expect(moves, 1);
      await tester.tap(find.byTooltip('移除'));
      expect(controller.removes, 1);
      await tester.tap(find.byTooltip('取消'));
      await tester.pumpAndSettle();
      expect(controller.checkedCount, 0);
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.delete_outline_rounded),
            )
            .onPressed,
        isNull,
      );
      expectVisualLayout(tester);
    },
  );

  testWidgets(
    'toast and transient loading feedback wrap; reduced progress never spins',
    (tester) async {
      await pumpVisual(
        tester,
        size: const Size(320, 640),
        textScale: 1.8,
        pureBlack: true,
        brightness: .dark,
        reducedMotion: true,
        home: const Scaffold(body: _FeedbackStates()),
      );
      expect(find.byIcon(Icons.hourglass_empty_rounded), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(tester.getSize(find.text('当前条目已保存到稍后再看')).height, greaterThan(35));
      expectVisualLayout(tester);
    },
  );

  testWidgets(
    'selected follow status is marked, never re-applied; reducing motion stops loading',
    (tester) async {
      await pumpVisual(
        tester,
        reducedMotion: true,
        home: const Scaffold(body: m3eLoading),
      );
      final context = tester.element(find.byType(M3ELoadingIndicator));
      expect(find.byIcon(Icons.hourglass_empty_rounded), findsOneWidget);
      expect(find.byType(LoadingIndicator), findsNothing);
      expect(AppMotion.sheet(context), AnimationStyle.noAnimation);
      expect(AppMotion.dialog(context), AnimationStyle.noAnimation);
      int? selected;
      showPgcFollowDialog(
        context: context,
        type: '追番',
        followStatus: 2,
        onUpdateStatus: (value) => selected = value,
      );
      await tester.pumpAndSettle();
      final active = tester.widget<ListTile>(
        find.widgetWithText(ListTile, '标记为在看'),
      );
      expect(active.selected, isTrue);
      expect(active.onTap, isNull);
      await tester.tap(find.text('标记为想看'));
      await tester.pumpAndSettle();
      expect(selected, 1);
      expectVisualLayout(tester);
    },
  );
}

class _FeedbackStates extends StatelessWidget {
  const _FeedbackStates();

  @override
  Widget build(BuildContext context) => const CustomScrollView(
    slivers: [
      linearLoading,
      SliverToBoxAdapter(child: feedback.LoadingWidget('正在读取列表')),
      SliverToBoxAdapter(child: feedback.CustomToast('当前条目已保存到稍后再看')),
    ],
  );
}
