import 'package:PiliPlus/common/skeleton/video_card_h.dart';
import 'package:PiliPlus/common/sliver_single_child_delegate.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/sliver/sliver_floating_header.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_h.dart';
import 'package:PiliPlus/models/common/search/video_search_type.dart';
import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/pages/search_panel/video/controller.dart';
import 'package:PiliPlus/pages/search_panel/view.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:flutter/rendering.dart'
    show SliverGridDelegateWithFixedCrossAxisCount;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class SearchVideoPanel extends CommonSearchPanel {
  const SearchVideoPanel({
    super.key,
    required super.keyword,
    required super.tag,
    required super.searchType,
  });

  @override
  State<SearchVideoPanel> createState() => _SearchVideoPanelState();
}

class _SearchVideoPanelState
    extends
        CommonSearchPanelState<
          SearchVideoPanel,
          SearchVideoData,
          SearchVideoItemModel
        >
    with GridMixin, SearchVideoPanelMixin<SearchVideoPanel> {
  @override
  late final SearchVideoController controller;

  @override
  void initState() {
    super.initState();
    controller = Get.put(
      SearchVideoController(
        keyword: widget.keyword,
        searchType: widget.searchType,
        tag: widget.tag,
      ),
      tag: widget.searchType.name + widget.tag,
    );
  }
}

mixin SearchVideoPanelMixin<S extends SearchVideoPanel>
    on
        CommonSearchPanelState<S, SearchVideoData, SearchVideoItemModel>,
        GridMixin {
  @override
  SearchVideoController get controller;

  EdgeInsets get _inset => EdgeInsets.symmetric(
    horizontal: Style.pageInset(MediaQuery.sizeOf(context).width),
  );

  @override
  Widget buildHeader() {
    return SliverFloatingHeaderWidget(
      backgroundColor: colorScheme.surface,
      child: Material(
        color: colorScheme.surface,
        child: Padding(
          padding: _inset,
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Material(
                    type: .transparency,
                    child: Row(
                      spacing: Style.compactSpace,
                      children: [
                        for (final e in ArchiveFilterType.values)
                          Obx(
                            () => _sortButton(
                              e,
                              controller.selectedType.value == e,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox.square(
                dimension: Style.actionExtent,
                child: IconButton(
                  tooltip: '筛选',
                  onPressed: () => controller.onShowFilterDialog(context),
                  icon: const Icon(Icons.filter_list_outlined, size: 20),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sortButton(ArchiveFilterType e, bool selected) {
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        borderRadius: Style.borderRadius6,
        onTap: () => controller
          ..order = e == .totalrank ? '' : e.name
          ..selectedType.value = e
          ..onSortSearch(getBack: false),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Style.actionExtent),
          child: Center(
            child: Ink(
              decoration: BoxDecoration(
                color: selected ? colorScheme.secondaryContainer : null,
                borderRadius: Style.borderRadius6,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: Style.cardSpace,
                vertical: Style.compactSpace,
              ),
              child: Text(
                e.desc,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected
                      ? colorScheme.onSecondaryContainer
                      : colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _videoGrid(SliverChildDelegate children) {
    final preferred = gridDelegate;
    final grid = SliverGrid(gridDelegate: preferred, delegate: children);
    // Reserve cover + gap + action + a usable statistics column.
    const minWidth = 112.0 + 10 + Style.actionExtent + 64;
    return SliverPadding(
      padding: _inset,
      sliver: preferred.maxCrossAxisExtent >= 2 * minWidth
          ? grid
          : SliverLayoutBuilder(
              builder: (_, constraints) {
                final width = constraints.crossAxisExtent;
                final gap = preferred.crossAxisSpacing;
                final wanted = (width / (preferred.maxCrossAxisExtent + gap))
                    .ceil();
                final fit = ((width + gap) / (minWidth + gap)).floor();
                if (wanted <= 1 || wanted <= fit) return grid;
                return SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: fit < 1 ? 1 : fit,
                    crossAxisSpacing: gap,
                    mainAxisSpacing: preferred.mainAxisSpacing,
                    mainAxisExtent: preferred.mainAxisExtent,
                  ),
                  delegate: children,
                );
              },
            ),
    );
  }

  @override
  Widget buildList(List<SearchVideoItemModel> list) {
    return _videoGrid(
      SliverChildBuilderDelegate(
        (context, index) {
          if (index == list.length - 1) {
            controller.onLoadMore();
          }
          return VideoCardH(
            insetByList: true,
            videoItem: list[index],
            onRemove: () => controller.loadingState
              ..value.data!.removeAt(index)
              ..refresh(),
          );
        },
        childCount: list.length,
      ),
    );
  }

  @override
  Widget get buildLoading => _videoGrid(
    const SliverSingleChildDelegate(
      count: 10,
      child: VideoCardHSkeleton(flush: true),
    ),
  );
}
