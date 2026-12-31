import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// A portrait VOD uses one action row. On a shallow player (including a
/// collapsed video header), the timeline joins that row instead of stacking.
class PortraitPlayerLayout {
  const PortraitPlayerLayout({required this.inlineSeek});

  static PortraitPlayerLayout? forViewport({
    required bool portrait,
    required bool expanded,
    required double height,
  }) => portrait && !expanded
      // Leave roughly a header plus two caption lines above the stacked rail.
      ? PortraitPlayerLayout(inlineSeek: height < 192)
      : null;

  static const double actionExtent = 48;
  static const double seekExtent = 40;
  static const double captionGap = 4;

  final bool inlineSeek;
  double get height => actionExtent + (inlineSeek ? 0 : seekExtent);

  // The idle progress layer sits at the viewport bottom. Its decorations
  // occupy at most 32 dp (chart + chapters), or 20 dp with only chapters.
  double captionClearance({
    required bool controlsVisible,
    required bool idleSeekVisible,
    required bool chaptersVisible,
    required bool chartVisible,
  }) {
    if (controlsVisible) return height + captionGap;
    if (!idleSeekVisible) return 0;
    return (chartVisible ? 32.0 : (chaptersVisible ? 20.0 : 5.0)) + captionGap;
  }
}

/// Keeps subtitles outside the painted control rail. The reserved space is a
/// minimum, not an addition to the user's margin. Drags still report the
/// position in viewport coordinates; transient chrome never writes settings.
class PlayerSubtitleViewport extends StatelessWidget {
  const PlayerSubtitleViewport({
    super.key,
    required this.clearance,
    required this.padding,
    required this.onUpdatePadding,
    required this.builder,
  });

  final double clearance;
  final EdgeInsets padding;
  final ValueChanged<EdgeInsets> onUpdatePadding;
  final Widget Function(EdgeInsets, ValueChanged<EdgeInsets>) builder;

  @override
  Widget build(BuildContext context) {
    final local = padding.copyWith(
      bottom: math.max(0.0, padding.bottom - clearance),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: clearance),
      child: builder(local, (value) {
        if (value == local) return;
        onUpdatePadding(value.copyWith(bottom: value.bottom + clearance));
      }),
    );
  }
}
