import 'dart:async';

import 'package:PiliPlus/common/motion.dart';
import 'package:PiliPlus/common/skeleton/video_card_v.dart';
import 'package:PiliPlus/common/sliver_single_child_delegate.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/rendering.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class RcmdPage extends StatefulWidget {
  const RcmdPage({super.key, this.navigationToken});

  final Object? Function()? navigationToken;

  static SliverGridDelegateWithExtentAndRatio grid(
    BuildContext context, {
    double? cardWidth,
  }) => SliverGridDelegateWithExtentAndRatio(
    mainAxisSpacing: Style.cardSpace,
    // Keep the user's existing column breakpoints and two-line title width.
    crossAxisSpacing: 6,
    maxCrossAxisExtent: cardWidth ?? Pref.recommendCardWidth,
    childAspectRatio: Style.aspectRatio,
    // The cover keeps its preferred ratio; this reserve belongs to the title,
    // stats and owner rows and grows only when the user enlarges text.
    mainAxisExtent: VideoCardV.contentExtent(context),
  );

  @override
  State<RcmdPage> createState() => _RcmdPageState();
}

class _RcmdPageState extends State<RcmdPage>
    with AutomaticKeepAliveClientMixin {
  final controller = Get.put(RcmdController());
  final _cardWidth = Pref.recommendCardWidth.obs;
  late final StreamSubscription<BoxEvent> _cardWidthChanges;

  @override
  void initState() {
    super.initState();
    _cardWidthChanges = GStorage.setting
        .watch(key: SettingBoxKey.recommendCardWidth)
        .listen((_) => _cardWidth.value = Pref.recommendCardWidth);
  }

  @override
  void dispose() {
    unawaited(_cardWidthChanges.cancel());
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colorScheme = ColorScheme.of(context);
    final child = ColoredBox(
      color: colorScheme.surface,
      child: refreshIndicator(
        key: controller.refreshKey,
        onRefresh: controller.onRefresh,
        child: CustomScrollView(
          controller: controller.scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const .fromLTRB(
                Style.cardSpace,
                Style.cardSpace,
                Style.cardSpace,
                100,
              ),
              sliver: Obx(
                () => _buildBody(colorScheme, controller.loadingState.value),
              ),
            ),
          ],
        ),
      ),
    );
    if (PlatformUtils.isDesktop && Pref.showRefreshFAB) {
      return ScaffoldLayout(
        body: child,
        fab: Padding(
          padding: const .only(
            right: kFloatingActionButtonMargin,
            bottom: 80 + kFloatingActionButtonMargin,
          ),
          child: FloatingActionButton(
            tooltip: '刷新',
            onPressed: controller.toTopAndRefresh,
            backgroundColor: colorScheme.secondaryContainer,
            foregroundColor: colorScheme.onSecondaryContainer,
            child: const Icon(Icons.refresh),
          ),
        ),
      );
    }
    return child;
  }

  SliverGridDelegateWithExtentAndRatio get gridDelegate =>
      RcmdPage.grid(context, cardWidth: _cardWidth.value);

  Widget _buildBody(
    ColorScheme colorScheme,
    LoadingState<List<dynamic>?> loadingState,
  ) {
    return switch (loadingState) {
      Loading() => SliverLoadReveal(loading: true, sliver: _buildSkeleton),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverLoadReveal(
                loading: false,
                sliver: _RecommendationGrid(
                  gridDelegate: gridDelegate,
                  itemBuilder: (context, index) {
                    if (controller.lastRefreshAt != null) {
                      if (controller.lastRefreshAt == index) {
                        return Card(
                          child: InkWell(
                            borderRadius: Style.mdRadius,
                            onTap: () => controller
                              ..animateToTop()
                              ..showRefresh(),
                            child: Container(
                              alignment: Alignment.center,
                              padding: const .symmetric(horizontal: 10),
                              child: Text(
                                '上次看到这里\n点击刷新',
                                textAlign: .center,
                                style: TextStyle(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        );
                      }
                    }
                    final marker = controller.lastRefreshAt;
                    final actualIndex = marker != null && index > marker
                        ? index - 1
                        : index;
                    if (actualIndex == response.length - 1) {
                      controller.onLoadMore();
                    }
                    final item = response[actualIndex];
                    return VideoCardV(
                      videoItem: item,
                      navigationToken: widget.navigationToken,
                      onRemove: () => controller.removeRecommendation(item),
                    );
                  },
                  itemCount: controller.lastRefreshAt != null
                      ? response.length + 1
                      : response.length,
                ),
              )
            : HttpError(onReload: controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }

  Widget get _buildSkeleton => SliverGrid(
    gridDelegate: gridDelegate,
    delegate: SliverSingleChildDelegate(
      count: 10,
      child: Card(
        color: ColorScheme.of(context).surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        child: const VideoCardVSkeleton(
          contentPadding: VideoCardV.contentPadding,
        ),
      ),
    ),
  );
}

class _RecommendationGrid extends SliverGrid {
  _RecommendationGrid({
    required super.gridDelegate,
    required super.itemBuilder,
    required super.itemCount,
  }) : super.builder(addAutomaticKeepAlives: false);

  @override
  RenderSliverGrid createRenderObject(BuildContext context) =>
      _RenderRecommendationGrid(
        childManager: context as SliverMultiBoxAdaptorElement,
        gridDelegate: gridDelegate,
      );
}

class _RenderRecommendationGrid extends RenderSliverGrid {
  _RenderRecommendationGrid({
    required super.childManager,
    required super.gridDelegate,
  });

  SliverGridRegularTileLayout? _previousLayout;
  double? _previousCardWidth;

  @override
  void performLayout() {
    final delegate = gridDelegate as SliverGridDelegateWithExtentAndRatio;
    final layout =
        delegate.getLayout(constraints) as SliverGridRegularTileLayout;
    final previous = _previousLayout;
    final widthChanged = _previousCardWidth != delegate.maxCrossAxisExtent;
    _previousLayout = layout;
    _previousCardWidth = delegate.maxCrossAxisExtent;

    // Keep the leading item in view when the setting changes the row it is in.
    // Correct during layout, before painting, without replacing the scroll position.
    final offset = constraints.scrollOffset;
    if (widthChanged &&
        previous != null &&
        previous.crossAxisCount != layout.crossAxisCount &&
        offset > 0) {
      final item = previous.getMinChildIndexForScrollOffset(offset);
      final oldRow = previous.getGeometryForChildIndex(item).scrollOffset;
      final newRow = layout.getGeometryForChildIndex(item).scrollOffset;
      final rowProgress = (offset - oldRow) / previous.mainAxisStride;
      final correction = newRow + rowProgress * layout.mainAxisStride - offset;
      if (correction.abs() > precisionErrorTolerance) {
        geometry = SliverGeometry(scrollOffsetCorrection: correction);
        return;
      }
    }
    super.performLayout();
  }
}
