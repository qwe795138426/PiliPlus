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
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class RcmdPage extends StatefulWidget {
  const RcmdPage({super.key, this.navigationToken});

  final Object? Function()? navigationToken;

  static SliverGridDelegateWithExtentAndRatio grid(
    BuildContext context,
  ) => SliverGridDelegateWithExtentAndRatio(
    mainAxisSpacing: Style.cardSpace,
    // Keep the user's existing column breakpoints and two-line title width.
    crossAxisSpacing: 6,
    maxCrossAxisExtent: Pref.recommendCardWidth,
    childAspectRatio: Style.aspectRatio,
    // The cover keeps its preferred ratio; this reserve belongs to the title,
    // stats and owner rows and grows only when the user enlarges text.
    mainAxisExtent: Grid.scaledExtent(context, base: 96, textHeight: 80),
  );

  @override
  State<RcmdPage> createState() => _RcmdPageState();
}

class _RcmdPageState extends State<RcmdPage>
    with AutomaticKeepAliveClientMixin {
  final controller = Get.put(RcmdController());

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colorScheme = ColorScheme.of(context);
    final dark = colorScheme.brightness == Brightness.dark;
    final child = CardTheme(
      data: CardTheme.of(context).copyWith(
        color: dark
            ? colorScheme.surfaceContainer
            : colorScheme.surfaceContainerLowest,
        shape: const RoundedRectangleBorder(borderRadius: Style.mdRadius),
      ),
      child: ColoredBox(
        color: dark
            ? colorScheme.surface
            : Color.alphaBlend(
                colorScheme.onSurface.withValues(alpha: 0.045),
                colorScheme.surface,
              ),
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
      RcmdPage.grid(context);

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
                sliver: SliverGrid.builder(
                  gridDelegate: gridDelegate,
                  addAutomaticKeepAlives: false,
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
    delegate: const SliverSingleChildDelegate(
      count: 10,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: VideoCardVSkeleton(
          contentPadding: EdgeInsets.fromLTRB(6, 8, 6, 4),
        ),
      ),
    ),
  );
}
