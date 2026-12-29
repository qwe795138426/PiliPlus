// Generated only for an isolated test/visual_5681/ copy. No live services.
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:PiliPlus/common/widgets/simple_colored_box.dart';
import 'package:PiliPlus/common/widgets/sliver/sliver_pinned_header.dart';
import 'package:PiliPlus/models/common/reply/reply_sort_type.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout_builder.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout_constraints.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import 'support/visual_host.dart';

class _LocalReplies {
  final count = 9999.obs;
  final progress = 0.4.obs;
  final sortType = ReplySortType.hot.obs;
  final replyTree = Rxn<Object>();
  bool showReplyTree = false;
  bool isEnd = false;
  bool inFetchReply = false;
  Object? foldCard;
  int page = 2;
  int sorts = 0;
  int rounds = 0;
  int trees = 0;

  void queryBySort() {
    sorts++;
    sortType.value = sortType.value == ReplySortType.hot
        ? ReplySortType.time
        : ReplySortType.hot;
  }

  void nextReplyRound() => rounds++;

  void buildTree() {
    trees++;
    replyTree.value = Object();
    showReplyTree = true;
  }
}

class _Panel extends StatefulWidget {
  const _Panel(this.replies, this.scroll);
  final _LocalReplies replies;
  final ScrollController scroll;
  bool get isVideoDetail => true;

  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  _LocalReplies get controller => widget.replies;
  ThemeData get theme => Theme.of(context);
  bool get enableSlide => false;
  bool get isDialogue => false;
  Widget slideList() => throw StateError('unexpected slide route');

  @override
  Widget build(BuildContext context) => buildPage();

  Widget buildList() => CustomScrollView(
    controller: widget.scroll,
    slivers: [
      const SliverToBoxAdapter(child: SizedBox(height: 80)),
      _sortWidget(theme.colorScheme),
      const SliverToBoxAdapter(child: SizedBox(height: 1200)),
    ],
  );

// BEGIN extracted production buildPage
  Widget buildPage() {
    Widget child() => enableSlide ? slideList() : buildList();
    return SimpleColoredBox(
      color: theme.canvasColor,
      child: MiniScaffold(
        body: widget.isVideoDetail
            ? Column(
                children: [
                  Container(
                    height: 45,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          width: 1,
                          color: theme.dividerColor.withValues(alpha: 0.1),
                        ),
                      ),
                    ),
                    padding: const EdgeInsets.only(left: 12, right: 2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(isDialogue ? '对话列表' : '评论详情'),
                        IconButton(
                          tooltip: '关闭',
                          icon: const Icon(Icons.close, size: 20),
                          onPressed: Get.back,
                        ),
                      ],
                    ),
                  ),
                  Expanded(child: child()),
                ],
              )
            : child(),
      ),
    );
  }
// END extracted production buildPage
// BEGIN extracted production sort header
  Widget _sortWidget(ColorScheme colorScheme) {
    return SliverPinnedHeader(
      backgroundColor: colorScheme.surface,
      child: Padding(
        padding: const .fromLTRB(12, 2.5, 6, 2.5),
        child: _sortLayout(
          status: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .start,
            children: [
              Obx(() {
                final count = controller.count.value;
                if (count == -1) return const SizedBox.shrink();
                final total = NumUtils.numFormat(count);
                return Text(
                  '回复 $total',
                  semanticsLabel: '相关回复共$total条',
                  style: const TextStyle(fontSize: 13),
                );
              }),
              Obx(
                () {
                  final progress = controller.progress.value;
                  if (controller.replyTree.rawValue != null ||
                      progress == 0.0 ||
                      progress == 1.0) {
                    return const SizedBox.shrink();
                  }
                  return LinearProgressIndicator(
                    // ignore: deprecated_member_use
                    year2023: true,
                    borderRadius: const .all(.circular(4)),
                    value: progress,
                    stopIndicatorColor: Colors.transparent,
                  );
                },
              ),
            ],
          ),
          actions: [
            IconButton(
              style: IconButton.styleFrom(
                minimumSize: const Size.square(44),
              ),
              onPressed: () {
                if (controller.replyTree.rawValue != null) {
                  controller
                    ..showReplyTree = !controller.showReplyTree
                    ..replyTree.refresh();
                  return;
                }

                if (controller.isEnd && controller.foldCard == null) {
                  controller.buildTree();
                } else if (controller.inFetchReply) {
                  SmartDialog.showToast('正在拉取评论，请稍后');
                } else {
                  if (controller.foldCard != null) {
                    controller.nextReplyRound();
                    return;
                  }
                  final count = controller.count.rawValue;
                  if (count != -1) {
                    final total = (count / 20).ceil();
                    final remain = total - (controller.page - 1);
                    if (remain < 5) {
                      controller.nextReplyRound();
                      return;
                    }
                  }
                  showConfirmDialog(
                    context: context,
                    title: const Text('是否加载全部评论以显示线程化评论？'),
                    content: const Text('这将消耗一定流量\n且可能导致IP或账号风控'),
                    onConfirm: controller.nextReplyRound,
                  );
                }
              },
              icon: const Icon(Icons.view_comfortable_outlined, size: 22),
              color: colorScheme.outline,
              tooltip: '线程化展示',
            ),
            TextButton.icon(
              style: Style.buttonStyle,
              onPressed: controller.queryBySort,
              icon: Icon(Icons.sort, size: 16, color: colorScheme.secondary),
              label: Obx(
                () => Text(
                  controller.sortType.value.label,
                  style: TextStyle(fontSize: 13, color: colorScheme.secondary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sortLayout({
    required Widget status,
    required List<Widget> actions,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Width after the header insets: thread target, two gaps and
        // M3 sort icon, gap and maximum horizontal padding.
        const fixed = 48.0 + 2 * 6 + 16 + 8 + 28;
        final em = MediaQuery.textScalerOf(context).scale(13);
        // Keep room for the three-character sort label and at least “回复”.
        if (constraints.maxWidth >= fixed + 5 * em) {
          return Row(
            spacing: 6,
            children: [Expanded(child: status), ...actions],
          );
        }
        return Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          spacing: Style.compactSpace,
          children: [
            status,
            Wrap(
              alignment: .end,
              crossAxisAlignment: .center,
              spacing: 6,
              children: actions,
            ),
          ],
        );
      },
    );
  }
// END extracted production sort header
}

void main() {
  registerVisualFixtures();
  // Physical and logical sizes coincide only because pumpVisual sets DPR to 1.
  for (final (w, h, safe, scale, width, stacked) in [
    (600.0, 400.0, 24.0, 1.6, 156.0, true),
    (600.0, 400.0, 0.0, 1.6, 180.0, true),
    (640.0, 400.0, 0.0, 1.6, 208.0, true),
    (640.0, 400.0, 0.0, 1.0, 208.0, false),
    (640.0, 360.0, 0.0, 1.6, 251.2, false),
    (640.0, 296.0, 0.0, 1.6, 320.0, false),
    (844.0, 390.0, 24.0, 1.6, 398.0, false),
  ]) {
    testWidgets('reply header $w x $h right=$safe text=$scale', (t) async {
      final replies = _LocalReplies();
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      final shell = GlobalKey<MiniScaffoldState>();
      // testWidgets owns and disposes the semantics handle before its leak check.
      t.view
        ..viewPadding = FakeViewPadding(right: safe)
        ..padding = FakeViewPadding(right: safe);
      addTearDown(() {
        t.view
          ..resetViewPadding()
          ..resetPadding();
      });
      await pumpVisual(
        t,
        size: Size(w, h),
        textScale: scale,
        reducedMotion: true,
        home: const Scaffold(),
        getPages: [
          GetPage(
            name: '/reply-split',
            page: () => Material(
              child: Builder(
                builder: (context) {
                  final padding = MediaQuery.viewPaddingOf(context);
                  return VideoLayoutBuilder(
                    theme: Theme.of(context).hashCode,
                    padding: padding,
                    isVertical: false,
                    horizontalScreen: true,
                    builder: (context, layout) {
                      expect(layout.layoutType, VideoLayoutType.HLH);
                      expect(layout.padding.right, safe);
                      return VideoLayout(
                        layoutType: layout.layoutType,
                        padding: layout.padding,
                        isVertical: false,
                        isPortrait: false,
                        isFullScreen: false,
                        appBar: const SizedBox.shrink(),
                        player: const SizedBox.expand(),
                        intro: const SizedBox.expand(),
                        body: MiniScaffold(
                          key: shell,
                          body: const SizedBox.expand(),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      );
      Get.toNamed('/reply-split');
      await t.pumpAndSettle();
      final pane = t.getRect(find.byKey(shell));
      expect(pane.width, closeTo(width, .01));
      expect(pane.right, closeTo(w - safe, .01));
      shell.currentState!.showBottomSheet(
        (context) => _Panel(replies, scroll),
        constraints: const BoxConstraints(),
      );
      await t.pumpAndSettle();
      expectVisualLayout(t);
      final thread = find.widgetWithIcon(IconButton, Icons.view_comfortable_outlined);
      final sort = find.widgetWithIcon(TextButton, Icons.sort);
      final track = find.byType(LinearProgressIndicator);
      final header = find.byType(SliverPinnedHeader);
      Rect bounds() {
        final sliver = t.renderObject<RenderSliverPinnedHeader>(header);
        final child = sliver.child!;
        final rect = child.localToGlobal(Offset.zero) & child.size;
        expect(rect.width, closeTo(width, .01));
        expect(sliver.geometry!.maxScrollObstructionExtent, closeTo(rect.height, .01));
        expect(sliver.geometry!.scrollExtent, closeTo(rect.height, .01));
        return rect;
      }

      void visible(Rect parent, Rect child) {
        expect(child.left, greaterThanOrEqualTo(parent.left - .01));
        expect(child.right, lessThanOrEqualTo(parent.right + .01));
        expect(child.top, greaterThanOrEqualTo(parent.top - .01));
        expect(child.bottom, lessThanOrEqualTo(parent.bottom + .01));
      }

      void verifyStatus(String total) {
        expectVisualLayout(t);
        final box = bounds();
        final text = find.text('回复 $total');
        expect(t.widget<Text>(text).semanticsLabel, '相关回复共$total条');
        expect(find.bySemanticsLabel(RegExp('相关回复共$total条')), findsWidgets);
        final caption = t.getRect(text);
        final progress = t.getRect(track);
        final a = t.getRect(thread);
        final b = t.getRect(sort);
        for (final rect in [caption, progress, a, b]) {
          visible(box, rect);
          visible(pane, rect);
        }
        expect(a.width, greaterThanOrEqualTo(43.99));
        expect(a.height, greaterThanOrEqualTo(43.99));
        expect(thread.hitTestable(), findsOneWidget);
        expect(sort.hitTestable(), findsOneWidget);
        expect(a.overlaps(b), isFalse);
        expect(b.right, closeTo(box.right - 6, .01));
        expect(progress.left, closeTo(box.left + 12, .01));
        expect(progress.width, greaterThanOrEqualTo(2 * 13 * scale));
        expect(progress.height, greaterThan(0));
        expect(t.widget<LinearProgressIndicator>(track).value, .4);
        if (stacked) {
          expect(progress.width, closeTo(width - 18, .01));
          expect(progress.bottom, lessThanOrEqualTo(a.top + .01));
          expect(progress.bottom, lessThanOrEqualTo(b.top + .01));
          if (width == 156) {
            expect(a.bottom, lessThanOrEqualTo(b.top + .01));
            expect(a.right, closeTo(b.right, .01));
          } else {
            expect(a.center.dy, closeTo(b.center.dy, .01));
          }
        } else {
          expect(progress.right, closeTo(a.left - 6, .01));
          expect(a.center.dy, closeTo(b.center.dy, .01));
        }
        debugPrint('pane=$pane header=$box count=$caption progress=$progress thread=$a sort=$b');
      }

      verifyStatus('9999');
      final height = bounds().height;
      scroll.jumpTo(140);
      await t.pumpAndSettle();
      verifyStatus('9999');
      final pinnedTop = bounds().top;
      expect(pinnedTop, closeTo(pane.top + 45, .01));
      expect(bounds().height, closeTo(height, .01));
      await saveVisual(t, 'reply-narrow-${w.toInt()}-${h.toInt()}-${safe.toInt()}-${(scale * 10).round()}');
      replies.count.value = -1;
      replies.progress.value = 0;
      await t.pumpAndSettle();
      expect(find.text('回复 9999'), findsNothing);
      expect(track, findsNothing);
      expect(bounds().top, closeTo(pinnedTop, .01));
      replies.count.value = 123000;
      replies.progress.value = .4;
      await t.pumpAndSettle();
      verifyStatus('12.3万');
      expect(bounds().top, closeTo(pinnedTop, .01));
      expect(replies.rounds, 0);
      await t.tapAt(t.getRect(sort).centerRight - const Offset(5, 0));
      await t.pumpAndSettle();
      expect(replies.sorts, 1);
      expect(find.text('按时间'), findsOneWidget);
      verifyStatus('12.3万');
      await t.tapAt(t.getRect(thread).centerLeft + const Offset(5, 0));
      await t.pumpAndSettle();
      expect(find.text('是否加载全部评论以显示线程化评论？'), findsOneWidget);
      await t.tap(find.text('取消'));
      await t.pumpAndSettle();
      expect(replies.rounds, 0);
      await t.tap(thread);
      await t.pumpAndSettle();
      await t.tap(find.text('确认'));
      await t.pumpAndSettle();
      expect(replies.rounds, 1);
      replies.isEnd = true;
      replies.progress.value = 1;
      await t.pumpAndSettle();
      expect(track, findsNothing);
      await t.tap(thread);
      await t.pumpAndSettle();
      expect(replies.trees, 1);
      expect(replies.showReplyTree, isTrue);
      await t.tap(thread);
      await t.pumpAndSettle();
      expect(replies.showReplyTree, isFalse);
      expect(replies.trees, 1);
      expect(replies.rounds, 1);
      expect(replies.sorts, 1);
      expectVisualLayout(t);
      await t.tap(find.byTooltip('关闭'));
      await t.pumpAndSettle();
      expect(find.byType(_Panel, skipOffstage: false), findsNothing);
      expect(find.byKey(shell), findsOneWidget);
    });
  }
}
