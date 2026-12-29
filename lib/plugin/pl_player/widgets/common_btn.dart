import 'package:PiliPlus/common/style.dart';
import 'package:material_ui/material_ui.dart';

class ComBtn extends StatelessWidget {
  final Widget icon;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  final double width;
  final double height;
  final String? tooltip;

  const ComBtn({
    super.key,
    required this.icon,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.width = Style.actionExtent,
    this.height = Style.actionExtent,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final child = Semantics(
      button: true,
      child: SizedBox(
        width: width < Style.actionExtent ? Style.actionExtent : width,
        height: height < Style.actionExtent ? Style.actionExtent : height,
        // Paint feedback above the video, not on the scaffold behind it.
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: Style.mdRadius,
            enableFeedback: false,
            onTap: onTap,
            onLongPress: onLongPress,
            onSecondaryTap: onSecondaryTap,
            child: Center(child: icon),
          ),
        ),
      ),
    );
    if (tooltip != null) {
      return Tooltip(message: tooltip, child: child);
    }
    return child;
  }
}
