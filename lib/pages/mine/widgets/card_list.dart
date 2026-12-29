import 'package:PiliPlus/utils/grid.dart';
import 'package:material_ui/material_ui.dart';

/// The shared horizontal shelf for favorites, history, later and subscriptions.
class MineCardList extends StatelessWidget {
  const MineCardList({
    super.key,
    required this.itemCount,
    required this.controller,
    required this.itemBuilder,
    required this.onEnd,
  });

  final int itemCount;
  final ScrollController controller;
  final IndexedWidgetBuilder itemBuilder;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      // At the default scale the shelf remains 180 high. The extra height
      // reserves two scaled title lines without changing the cover size.
      height: Grid.scaledExtent(context, base: 180, textHeight: 40),
      child: ListView.separated(
        itemCount: itemCount,
        controller: controller,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(left: 20, top: 10, right: 20),
        itemBuilder: (context, index) {
          if (index == itemCount - 1) onEnd();
          return SizedBox(width: 180, child: itemBuilder(context, index));
        },
        scrollDirection: Axis.horizontal,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
      ),
    );
  }
}
