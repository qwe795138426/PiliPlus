import 'package:PiliPlus/plugin/pl_player/widgets/common_btn.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/portrait_player_layout.dart';
import 'package:material_ui/material_ui.dart';

/// Primary controls never wrap. Less frequent controls (and anything that
/// cannot be read at the current text scale) are offered by the More surface.
class PortraitPlayerActions extends StatelessWidget {
  const PortraitPlayerActions({
    super.key,
    required this.play,
    required this.fullscreen,
    required this.time,
    required this.captions,
    required this.speed,
    required this.openMore,
    this.inlineTimeline,
  });

  final Widget play;
  final Widget fullscreen;
  final Widget time;
  final Widget? captions;
  final Widget speed;
  final Widget? inlineTimeline;
  final void Function({required bool captions, required bool speed}) openMore;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final readableInline = MediaQuery.textScalerOf(context).scale(12) <= 16.5;
      final hasRoom = inlineTimeline == null;
      final showTime = hasRoom && width >= 220 && readableInline;
      final showCaptions = hasRoom && captions != null && width >= 276;
      final showSpeed = hasRoom && width >= 352 && readableInline;
      return SizedBox(
        height: PortraitPlayerLayout.actionExtent,
        child: Row(
          children: [
            play,
            Expanded(
              child:
                  inlineTimeline ??
                  (showTime
                      ? Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: time,
                        )
                      : const SizedBox.shrink()),
            ),
            if (showCaptions) captions!,
            if (showSpeed) speed,
            ComBtn(
              tooltip: '更多播放器操作',
              width: PortraitPlayerLayout.actionExtent,
              height: PortraitPlayerLayout.actionExtent,
              icon: const Icon(Icons.more_horiz, color: Colors.white),
              onTap: () => openMore(captions: !showCaptions, speed: !showSpeed),
            ),
            fullscreen,
          ],
        ),
      );
    },
  );
}

class PlayerMoreChoice extends StatelessWidget {
  const PlayerMoreChoice({super.key, required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          Icon(icon),
          const SizedBox(width: 16),
          Expanded(child: Text(label)),
          const Icon(Icons.chevron_right),
        ],
      ),
    ),
  );
}
