import 'package:material_ui/material_ui.dart';

abstract final class AppMotion {
  static const feedback = Duration(milliseconds: 150);
  static const exit = Duration(milliseconds: 120);
  static const reveal = Duration(milliseconds: 220);
  static const settle = Curves.easeOutCubic;

  static AnimationStyle sheet(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(duration: reveal, reverseDuration: feedback);

  static AnimationStyle dialog(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(duration: feedback, reverseDuration: exit);

  static Duration duration(BuildContext context, Duration normal) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : normal;
}

// Only reveal a live loading -> content transition, never a restored list or
// newly recycled item. Keep the same sliver subtree throughout the animation.
class SliverLoadReveal extends StatefulWidget {
  const SliverLoadReveal({
    super.key,
    required this.loading,
    required this.sliver,
  });

  final bool loading;
  final Widget sliver;

  @override
  State<SliverLoadReveal> createState() => _SliverLoadRevealState();
}

class _SliverLoadRevealState extends State<SliverLoadReveal>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: AppMotion.feedback,
    value: 1,
  );
  late final _opacity = _controller.drive(
    Tween(begin: .72, end: 1.0).chain(CurveTween(curve: AppMotion.settle)),
  );

  @override
  void didUpdateWidget(SliverLoadReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.loading == oldWidget.loading) return;
    if (widget.loading || MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (ModalRoute.of(context)?.animation?.status != .reverse) {
      _controller.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _controller.value = 1;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SliverFadeTransition(opacity: _opacity, sliver: widget.sliver);
}

class CardInkWell extends StatefulWidget {
  const CardInkWell({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.borderRadius,
  });

  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  final BorderRadius? borderRadius;

  @override
  State<CardInkWell> createState() => _CardInkWellState();
}

class _CardInkWellState extends State<CardInkWell> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedScale(
      scale: _pressed && !reduced ? .985 : 1,
      duration: reduced
          ? Duration.zero
          : _pressed
          ? const Duration(milliseconds: 85)
          : AppMotion.feedback,
      curve: AppMotion.settle,
      child: InkWell(
        borderRadius: widget.borderRadius,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onSecondaryTap: widget.onSecondaryTap,
        onHighlightChanged: (value) {
          if (mounted && value != _pressed) setState(() => _pressed = value);
        },
        child: widget.child,
      ),
    );
  }
}

class MotionCount extends StatelessWidget {
  const MotionCount(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  static Widget _transition(Widget child, Animation<double> animation) =>
      FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: animation.drive(
            Tween(begin: const Offset(0, .18), end: Offset.zero),
          ),
          child: child,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final label = Text(text, key: ValueKey(text), style: style);
    if (MediaQuery.disableAnimationsOf(context)) return label;
    return AnimatedSwitcher(
      duration: AppMotion.feedback,
      reverseDuration: AppMotion.exit,
      switchInCurve: AppMotion.settle,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.center,
        children: [
          if (previous.isNotEmpty) ExcludeSemantics(child: previous.last),
          ?current,
        ],
      ),
      transitionBuilder: _transition,
      child: label,
    );
  }
}
