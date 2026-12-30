import 'dart:math' as math;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MultiSelectAppBarWidget extends StatelessWidget
    implements PreferredSizeWidget {
  final MultiSelectBase ctr;
  final bool? visible;
  final AppBar child;
  final List<Widget>? actions;

  const MultiSelectAppBarWidget({
    super.key,
    required this.ctr,
    this.visible,
    this.actions,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (!(visible ?? ctr.enableMultiSelect.value)) return child;
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, box) {
        final compact =
            box.maxWidth <
            260 +
                (actions?.length ?? 0) * 48 +
                6 * MediaQuery.textScalerOf(context).scale(14);
        return AppBar(
          bottom: child.bottom,
          backgroundColor: c.surfaceContainerHigh,
          titleSpacing: Style.compactSpace,
          leading: IconButton(
            tooltip: '取消',
            onPressed: ctr.handleSelect,
            icon: const Icon(Icons.close_rounded),
          ),
          title: Obx(
            () {
              final count = ctr.checkedCount;
              return Text(
                compact && actions?.isNotEmpty == true ? '$count' : '已选 $count',
                semanticsLabel: '已选 $count 项',
                maxLines: 1,
                overflow: .ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: c.onSurface,
                ),
              );
            },
          ),
          actions: [
            if (compact)
              IconButton(
                tooltip: '全选',
                onPressed: () => ctr.handleSelect(checked: true),
                icon: const Icon(Icons.select_all_rounded),
              )
            else
              TextButton(
                onPressed: () => ctr.handleSelect(checked: true),
                child: const Text('全选'),
              ),
            if (compact && actions?.isNotEmpty == true)
              // Extra commands belong to the page (copy/move/update). Keep
              // their actual buttons and callbacks, without squeezing out the
              // count or either end action in a narrow, zoomed pane.
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: math.max(0, box.maxWidth - 214),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(mainAxisSize: .min, children: actions!),
                ),
              )
            else
              ...?actions,
            Obx(() {
              final enabled = ctr.checkedCount > 0;
              if (compact) {
                return IconButton(
                  tooltip: '移除',
                  color: c.error,
                  onPressed: enabled ? ctr.onRemove : null,
                  icon: const Icon(Icons.delete_outline_rounded),
                );
              }
              return TextButton(
                style: TextButton.styleFrom(foregroundColor: c.error),
                onPressed: enabled ? ctr.onRemove : null,
                child: const Text('移除'),
              );
            }),
            const SizedBox(width: Style.cardSpace),
          ],
        );
      },
    );
  }

  @override
  Size get preferredSize => child.preferredSize;
}
