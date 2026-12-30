import 'package:PiliPlus/common/style.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

class ComBtn extends StatelessWidget {
  final Widget icon;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  // Omit when secondary click is just an alias for long press.
  final String? secondaryActionLabel;
  final double width;
  final double height;
  final String? tooltip;

  const ComBtn({
    super.key,
    required this.icon,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.secondaryActionLabel,
    this.width = Style.actionExtent,
    this.height = Style.actionExtent,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    // The video controls sit on a dark scrim even in the light app theme.
    final colors = ColorScheme.of(context);
    final ink = colors.brightness == Brightness.light
        ? colors.inversePrimary
        : colors.primary;
    final child = Semantics(
      container: true,
      label: tooltip,
      button: true,
      enabled: onTap != null || onLongPress != null || onSecondaryTap != null,
      customSemanticsActions:
          secondaryActionLabel != null && onSecondaryTap != null
          ? {
              CustomSemanticsAction(label: secondaryActionLabel!):
                  onSecondaryTap!,
            }
          : null,
      child: SizedBox(
        width: width < Style.actionExtent ? Style.actionExtent : width,
        height: height < Style.actionExtent ? Style.actionExtent : height,
        // Paint feedback above the video, not on the scaffold behind it.
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: Style.mdRadius,
            highlightColor: ink.withValues(alpha: .16),
            splashColor: ink.withValues(alpha: .12),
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
      return Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        triggerMode: onLongPress == null ? null : TooltipTriggerMode.manual,
        child: child,
      );
    }
    return child;
  }
}
