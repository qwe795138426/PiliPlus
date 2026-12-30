import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:material_ui/material_ui.dart';

enum LiveGrid {
  feed(86, 56),
  withAuthor(74, 56),
  titleOnly(54, 40);

  const LiveGrid(this.height, this.textHeight);
  final double height;
  final double textHeight;

  SliverGridDelegateWithExtentAndRatio delegate(BuildContext context) =>
      SliverGridDelegateWithExtentAndRatio(
        mainAxisSpacing: Style.cardSpace,
        crossAxisSpacing: Style.cardSpace,
        maxCrossAxisExtent: Grid.smallCardWidth,
        childAspectRatio: Style.aspectRatio,
        mainAxisExtent: Grid.scaledExtent(
          context,
          base: height,
          textHeight: textHeight,
        ),
      );
}

/// Keep the audience visible even when the category or host name is long.
class LiveCoverInfo extends StatelessWidget {
  const LiveCoverInfo({super.key, this.label, this.audience});
  final String? label;
  final String? audience;

  @override
  Widget build(BuildContext context) {
    if ((label ?? '').isEmpty && (audience ?? '').isEmpty) {
      return const SizedBox.shrink();
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 12, 7, 6),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black54, Colors.black87],
          stops: [0, 0.48, 1],
        ),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontSize: 11, height: 1.2, color: Colors.white),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          spacing: 5,
          children: [
            Expanded(child: Text(label ?? '')),
            if (audience != null && audience!.isNotEmpty)
              Flexible(
                child: FittedBox(fit: BoxFit.scaleDown, child: Text(audience!)),
              ),
          ],
        ),
      ),
    );
  }
}
