// Copyright 2014 The Flutter Authors. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'package:PiliPlus/common/motion.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:material_ui/material_ui.dart';

export 'package:material_ui/material_ui.dart' show NavigationIndicator;

/// The floating preference changes the bounds of the navigation surface, not
/// how destinations behave. Use the same keyboard, semantics, ink and badge
/// layout as the edge-to-edge Material bar.
class FloatingNavigationBar extends StatelessWidget {
  const FloatingNavigationBar({
    super.key,
    this.animationDuration = AppMotion.feedback,
    this.selectedIndex = 0,
    required this.destinations,
    this.onDestinationSelected,
    this.backgroundColor,
    this.elevation,
    this.shadowColor,
    this.surfaceTintColor,
    this.indicatorColor,
    this.indicatorShape,
    this.labelBehavior,
    this.overlayColor,
    this.labelTextStyle,
    this.labelPadding,
    this.bottomPadding = 8.0,
  });

  final Duration animationDuration;
  final int selectedIndex;
  final List<Widget> destinations;
  final ValueChanged<int>? onDestinationSelected;
  final Color? backgroundColor;
  final double? elevation;
  final Color? shadowColor;
  final Color? surfaceTintColor;
  final Color? indicatorColor;
  final ShapeBorder? indicatorShape;
  final NavigationDestinationLabelBehavior? labelBehavior;
  final WidgetStateProperty<Color?>? overlayColor;
  final WidgetStateProperty<TextStyle?>? labelTextStyle;
  final EdgeInsetsGeometry? labelPadding;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    return ViewSafeArea.horizontal(
      bottom: true,
      minBottom: bottomPadding,
      minLeft: Style.safeSpace,
      minRight: Style.safeSpace,
      child: SizedBox(
        width: destinations.length * 88.0,
        child: Material(
          color: backgroundColor ?? colors.surfaceContainerHigh,
          elevation: elevation ?? 0,
          shadowColor: shadowColor,
          surfaceTintColor: surfaceTintColor,
          shape: StadiumBorder(
            side: BorderSide(color: colors.outlineVariant, width: 0),
          ),
          clipBehavior: .antiAlias,
          child: MediaQuery.removePadding(
            context: context,
            removeLeft: true,
            removeTop: true,
            removeRight: true,
            removeBottom: true,
            child: NavigationBar(
              height: 64,
              elevation: 0,
              backgroundColor: Colors.transparent,
              animationDuration: AppMotion.duration(context, animationDuration),
              selectedIndex: selectedIndex,
              destinations: destinations,
              onDestinationSelected: onDestinationSelected,
              indicatorColor: indicatorColor,
              indicatorShape: indicatorShape,
              labelBehavior: labelBehavior,
              overlayColor: overlayColor,
              labelTextStyle: labelTextStyle,
              labelPadding: labelPadding,
            ),
          ),
        ),
      ),
    );
  }
}

class FloatingNavigationDestination extends NavigationDestination {
  const FloatingNavigationDestination({
    super.key,
    required super.icon,
    super.selectedIcon,
    required super.label,
    super.tooltip,
    super.enabled,
  });
}
