import 'package:material_ui/material_ui.dart';

/// Keeps every configured control at its readable size. Unlike scaling the
/// whole toolbar, wrapping also preserves touch and secondary-click targets.
class PlayerControlBar extends StatelessWidget {
  const PlayerControlBar({
    super.key,
    required this.children,
    this.compact = false,
  });

  final List<Widget> children;
  final bool compact;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Wrap(
      alignment: compact
          ? WrapAlignment.spaceEvenly
          : WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: compact ? 0 : 2,
      runSpacing: compact ? 0 : 2,
      children: [
        for (final child in children)
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: child,
          ),
      ],
    ),
  );
}

/// Two-line time readout shared by the production player and visual fixtures.
/// Layout and semantics follow the current text scaler, including changes while
/// the player remains mounted. No decoding or playback state lives here.
class PlayerTime extends StatelessWidget {
  const PlayerTime({
    super.key,
    required this.position,
    required this.duration,
    this.compact = false,
    this.limitLines = false,
  });

  final bool compact;
  final String position;
  final String duration;
  final bool limitLines;

  Widget _text(String value, TextStyle style) => Text(
    value,
    style: style,
    maxLines: limitLines ? 1 : null,
    overflow: limitLines ? TextOverflow.ellipsis : null,
  );

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'position:$position\nduration:$duration',
    excludeSemantics: true,
    child: Padding(
      padding: compact
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _text(position, _style.copyWith(fontWeight: FontWeight.w600)),
          _text(duration, _style.copyWith(color: Colors.white70)),
        ],
      ),
    ),
  );

  static const _style = TextStyle(
    color: Colors.white,
    fontSize: 12,
    height: 1.35,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}
