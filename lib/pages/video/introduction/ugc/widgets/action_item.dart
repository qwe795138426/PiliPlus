import 'package:PiliPlus/common/motion.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/triple_widget.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

class ActionItem extends StatefulWidget {
  const ActionItem({
    super.key,
    required this.icon,
    this.selectIcon,
    this.onTap,
    this.onLongPress,
    this.text,
    this.selectStatus = false,
    this.semanticsLabel,
    this.expand = true,
    this.animation,
    this.onStartTriple,
    this.onCancelTriple,
  }) : assert(!selectStatus || selectIcon != null),
       _isThumbsUp = onStartTriple != null;

  final Icon icon;
  final Icon? selectIcon;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? text;
  final bool selectStatus;
  final String? semanticsLabel;
  final bool expand;
  final Animation<double>? animation;
  final VoidCallback? onStartTriple;
  final void Function([bool])? onCancelTriple;
  final bool _isThumbsUp;

  @override
  State<ActionItem> createState() => _ActionItemState();
}

class _ActionItemState extends State<ActionItem> {
  // InkWell invokes onTapUp immediately before onTap for a pointer tap. The
  // latter is also invoked by semantic and keyboard activation without an up.
  bool _pointerTap = false;

  @override
  Widget build(BuildContext context) {
    final ActionItem(
      :icon,
      :selectIcon,
      :onTap,
      :onLongPress,
      :selectStatus,
      :semanticsLabel,
      :expand,
      :animation,
      :onStartTriple,
      :onCancelTriple,
      :_isThumbsUp,
    ) = widget;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    late final primary = !expand && colorScheme.isLight
        ? colorScheme.inversePrimary
        : colorScheme.primary;
    Widget child = Icon(
      selectStatus ? selectIcon!.icon! : icon.icon,
      size: 18,
      color: selectStatus
          ? primary
          : icon.color ?? colorScheme.onSurfaceVariant,
      semanticLabel: semanticsLabel,
    );

    if (animation != null) {
      child = TripleWidget(
        size: 28,
        color: primary,
        strokeWidth: 1.6,
        animation: animation,
        child: child,
      );
    } else {
      child = SizedBox.square(dimension: 28, child: child);
    }

    child = Material(
      type: .transparency,
      child: InkWell(
        borderRadius: const .all(.circular(12)),
        onTap: _isThumbsUp
            ? () {
                if (_pointerTap) {
                  _pointerTap = false;
                } else {
                  onStartTriple!();
                  onCancelTriple!(true);
                }
              }
            : onTap,
        onLongPress: _isThumbsUp ? null : onLongPress,
        onSecondaryTap: PlatformUtils.isMobile || _isThumbsUp
            ? null
            : onLongPress,
        onTapDown: _isThumbsUp ? (_) => onStartTriple!() : null,
        onTapUp: _isThumbsUp
            ? (_) {
                _pointerTap = true;
                onCancelTriple!(true);
              }
            : null,
        onTapCancel: _isThumbsUp
            ? () {
                _pointerTap = false;
                onCancelTriple!();
              }
            : null,
        child: expand
            ? ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: child),
                      SizedBox(
                        height: MediaQuery.textScalerOf(context).scale(17),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: _buildText(theme),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : child,
      ),
    );
    return expand ? Expanded(child: child) : child;
  }

  Widget _buildText(ThemeData theme) {
    final ActionItem(:selectStatus, :text) = widget;
    final style = TextStyle(
      color: selectStatus
          ? theme.colorScheme.primary
          : theme.colorScheme.onSurfaceVariant,
      fontSize: theme.textTheme.labelMedium!.fontSize,
    );
    return text == null
        ? Text('-', style: style)
        : MotionCount(text, style: style);
  }
}
