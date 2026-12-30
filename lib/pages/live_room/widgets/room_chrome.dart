import 'package:PiliPlus/common/style.dart';
import 'package:material_ui/material_ui.dart';

/// Room identity, separate from the media session and player lifecycle.
class LiveRoomIdentity extends StatelessWidget {
  const LiveRoomIdentity({
    super.key,
    required this.avatar,
    required this.name,
    required this.title,
    required this.onTap,
    required this.statistics,
  });

  final Widget avatar;
  final String name;
  final String title;
  final VoidCallback onTap;
  final List<Widget> statistics;

  static double height(BuildContext context) =>
      80 + (MediaQuery.textScalerOf(context).scale(14) - 14) * 3;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Row(
        spacing: 10,
        children: [
          avatar,
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(spacing: 10, children: statistics),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The original send, medal, like and emote callbacks are owned by the room.
/// On narrow split panes the controls flow rather than covering the prompt.
class LiveRoomComposer extends StatelessWidget {
  const LiveRoomComposer({
    super.key,
    required this.onSend,
    required this.onEmote,
    required this.danmaku,
    required this.like,
    this.medal,
  });

  final VoidCallback onSend;
  final VoidCallback onEmote;
  final Widget danmaku;
  final Widget like;
  final Widget? medal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            Material(
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: Style.mdRadius,
              child: InkWell(
                borderRadius: Style.mdRadius,
                onTap: onSend,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  child: Text(
                    '发送弹幕',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                danmaku,
                ?medal,
                like,
                IconButton(
                  tooltip: '表情',
                  onPressed: onEmote,
                  icon: const Icon(Icons.emoji_emotions_outlined, size: 22),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Shared production chat treatment. Message spans keep their recognizers,
/// emotes and badges; only the typography and contrast surface are centralized.
class LiveChatMessage extends StatelessWidget {
  const LiveChatMessage({
    super.key,
    required this.spans,
    required this.overVideo,
  });

  final List<InlineSpan> spans;
  final bool overVideo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: overVideo ? const Color(0xB3000000) : null,
          borderRadius: Style.mdRadius,
        ),
        child: Text.rich(
          TextSpan(children: spans),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: overVideo ? Colors.white : theme.colorScheme.onSurface,
            height: 1.55,
          ),
        ),
      ),
    );
  }
}
