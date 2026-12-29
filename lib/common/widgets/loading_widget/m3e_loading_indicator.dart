import 'package:material_ui/material_ui.dart';

class M3ELoadingIndicator extends StatelessWidget {
  const M3ELoadingIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    final color = ColorScheme.of(context).primary;
    return Semantics(
      label: '正在加载',
      child: SizedBox.square(
        dimension: 48,
        child: MediaQuery.disableAnimationsOf(context)
            ? Icon(Icons.hourglass_empty_rounded, color: color, size: 28)
            : LoadingIndicator(polygons: _indeterminatePolygons, color: color),
      ),
    );
  }
}

final List<RoundedPolygon> _indeterminatePolygons =
    List<RoundedPolygon>.unmodifiable(<RoundedPolygon>[
      MaterialShapes.cookie9Sided,
      MaterialShapes.pentagon,
      MaterialShapes.pill,
      MaterialShapes.sunny,
      MaterialShapes.cookie4Sided,
      MaterialShapes.oval,
      MaterialShapes.softBurst,
    ]);
