import 'package:material_ui/material_ui.dart';

class PlayerStatusStrip extends StatelessWidget {
  const PlayerStatusStrip({super.key, required this.time, this.battery});

  final String time;
  final int? battery;

  static const _style = TextStyle(
    color: Colors.white,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  @override
  Widget build(BuildContext context) {
    final level = battery;
    if (time.isEmpty && level == null) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: const ShapeDecoration(
        color: Color(0x99000000),
        shape: StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (level != null)
              Text(
                '$level%',
                style: _style.copyWith(
                  color: level <= 20 ? const Color(0xFFFFBC93) : Colors.white,
                ),
              ),
            if (level != null && time.isNotEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 7),
                child: SizedBox(
                  width: 1,
                  height: 11,
                  child: ColoredBox(color: Colors.white38),
                ),
              ),
            if (time.isNotEmpty) Text(time, style: _style),
          ],
        ),
      ),
    );
  }
}
