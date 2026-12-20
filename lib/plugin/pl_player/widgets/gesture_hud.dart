import 'package:material_ui/material_ui.dart';

class GestureHud extends StatelessWidget {
  const GestureHud._(this.content);

  final Widget content;

  static const _style = TextStyle(
    color: Colors.white,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  factory GestureHud.level({required bool brightness, required double value}) {
    final percent = '${(value * 100).round()}%';
    final icon = brightness
        ? Icons.brightness_6_rounded
        : value <= 0
        ? Icons.volume_off_rounded
        : value < 0.5
        ? Icons.volume_down_rounded
        : Icons.volume_up_rounded;
    return GestureHud._(
      Semantics(
        label: brightness ? '亮度' : '音量',
        value: percent,
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19, color: Colors.white),
            const SizedBox(width: 9),
            SizedBox(
              width: 80,
              child: LinearProgressIndicator(
                value: value.clamp(0.0, 1.0),
                minHeight: 4,
                color: Colors.white,
                backgroundColor: Colors.white30,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            SizedBox(
              width: 48,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(percent, style: _style),
              ),
            ),
          ],
        ),
      ),
    );
  }

  factory GestureHud.seek({
    required String position,
    required String duration,
  }) => GestureHud._(
    Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(position, style: _style.copyWith(fontSize: 16)),
        const SizedBox(width: 7),
        Text(
          '/  $duration',
          style: _style.copyWith(
            color: Colors.white70,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: DecoratedBox(
      decoration: const ShapeDecoration(
        color: Color(0xC2000000),
        shape: StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: content,
      ),
    ),
  );
}
