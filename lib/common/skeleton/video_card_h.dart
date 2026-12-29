import 'package:PiliPlus/common/skeleton/skeleton.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/video_card/horizontal_layout.dart';
import 'package:material_ui/material_ui.dart';

class VideoCardHSkeleton extends StatelessWidget {
  const VideoCardHSkeleton({
    super.key,
    this.skeleton = true,
    this.flush = false,
  });
  final bool flush;
  final bool skeleton;

  @override
  Widget build(BuildContext context) {
    final color = ColorScheme.of(context).surfaceContainerHighest;
    Widget line(double width) => FractionallySizedBox(
      widthFactor: width,
      child: Container(
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: Style.borderRadius6,
        ),
      ),
    );
    final child = VideoCardHLayout(
      flush: flush,
      cover: DecoratedBox(
        decoration: BoxDecoration(color: color, borderRadius: Style.mdRadius),
      ),
      details: Column(
        crossAxisAlignment: .start,
        mainAxisAlignment: .spaceEvenly,
        children: [line(.98), line(.74), line(.42), line(.61)],
      ),
    );
    return skeleton ? Skeleton(child: child) : child;
  }
}
