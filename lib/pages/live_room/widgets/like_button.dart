import 'dart:async';

import 'package:PiliPlus/common/motion.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/triple_widget.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:get/get_state_manager/src/rx_flutter/rx_obx_widget.dart';
import 'package:material_ui/material_ui.dart';

const kLiveBtnSize = 44.0;
const kLiveBtnIconSize = 22.0;
const _kLikeRingStrokeWidth = 1.6;
const kLiveIconColor = Color(0xFFEEEEEE);
const _kLikeRingDuration = Duration(milliseconds: 1200);
const _kLikeReverseDuration = Duration(milliseconds: 400);
const _kMobilePressDelay = Duration(milliseconds: 200);
const _kDesktopPressDelay = Duration(milliseconds: 255);
final _pressDelay = PlatformUtils.isMobile
    ? _kMobilePressDelay
    : _kDesktopPressDelay;
const _longPressLikeCount = 30;

class LiveLikeButton extends StatefulWidget {
  const LiveLikeButton({
    super.key,
    required this.liveController,
  });

  final LiveRoomController liveController;

  @override
  State<LiveLikeButton> createState() => LiveLikeButtonState();
}

class LiveLikeButtonState extends State<LiveLikeButton>
    with SingleTickerProviderStateMixin {
  AnimationController? _animController;
  AnimationController get animController =>
      _animController ??= AnimationController(
        vsync: this,
        duration: _kLikeRingDuration,
        // A reduced-motion preference must not shorten the hold threshold.
        animationBehavior: .preserve,
        reverseDuration: _kLikeReverseDuration,
      );
  Animation<double>? _animation;
  Animation<double> get animation =>
      _animation ??= animController.drive(CurveTween(curve: Curves.easeInOut));

  late final _liveController = widget.liveController;
  bool get _isLogin => kDebugMode || _liveController.isMainLogin;

  Timer? _longPressTimer;
  int? _press;

  void _onTapDown(_) {
    final press = _press = _liveController.onLikeTapDown();
    if (press == null || _liveController.likeClickTime.value != 1) return;
    _longPressTimer = Timer(_pressDelay, () {
      HapticFeedback.lightImpact();
      animController.forward(from: 0).then((_) {
        if (!mounted || _press != press) return;
        animController.reset();
        _finish(_longPressLikeCount);
      });
    });
  }

  void _finish(int clicks) {
    _longPressTimer?.cancel();
    _longPressTimer = null;
    final press = _press;
    _press = null;
    if (press != null) _liveController.finishLikePress(press, clicks);
  }

  void _onTapEnd([TapUpDetails? details]) {
    if (animController.status == .forward) {
      animController.reverse();
      _finish(0);
    } else {
      _finish(details == null ? 0 : 1);
    }
  }

  @override
  void dispose() {
    _finish(0);
    _animController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final child = Material(
      type: .transparency,
      child: InkWell(
        customBorder: const CircleBorder(),
        overlayColor: _overlayColor(colorScheme),
        onTap: _isLogin ? null : _liveController.toastNotLogin,
        onTapDown: _isLogin ? _onTapDown : null,
        onTapUp: _isLogin ? _onTapEnd : null,
        onTapCancel: _isLogin ? _onTapEnd : null,
        child: TripleWidget(
          size: kLiveBtnSize,
          animation: animation,
          color: colorScheme.primary,
          strokeWidth: _kLikeRingStrokeWidth,
          child: const Icon(
            size: kLiveBtnIconSize,
            color: kLiveIconColor,
            Icons.thumb_up_off_alt,
          ),
        ),
      ),
    );
    if (_isLogin) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          child,
          Positioned(
            left: 30,
            top: -12,
            child: Obx(() {
              final likeClickTime = _liveController.likeClickTime.value;
              if (likeClickTime == 0) return const SizedBox.shrink();
              return AnimatedSwitcher(
                duration: AppMotion.duration(context, AppMotion.feedback),
                transitionBuilder: (child, animation) =>
                    ScaleTransition(scale: animation, child: child),
                child: Text(
                  key: ValueKey(likeClickTime),
                  'x$likeClickTime',
                  style: TextStyle(
                    fontSize: 16,
                    color: colorScheme.isDark
                        ? colorScheme.primary
                        : colorScheme.inversePrimary,
                  ),
                ),
              );
            }),
          ),
        ],
      );
    }
    return child;
  }

  static WidgetStateProperty<Color?>? _overlayColor(ColorScheme colorScheme) {
    return WidgetStateProperty.resolveWith((states) {
      final color = states.contains(WidgetState.selected)
          ? colorScheme.primary
          : colorScheme.onSurfaceVariant;
      if (states.contains(WidgetState.pressed)) {
        return color.withValues(alpha: 0.1);
      } else if (states.contains(WidgetState.hovered)) {
        return color.withValues(alpha: 0.08);
      } else if (states.contains(WidgetState.focused)) {
        return color.withValues(alpha: 0.1);
      } else {
        return Colors.transparent;
      }
    });
  }
}
