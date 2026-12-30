import 'dart:math' as math;

import 'package:PiliPlus/common/motion.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/floating_navigation_bar.dart';
import 'package:material_ui/material_ui.dart';

typedef MainDestination = ({String label, Widget icon, Widget selectedIcon});

class MainBottomNavigation extends StatelessWidget {
  const MainBottomNavigation({
    super.key,
    required this.items,
    required this.index,
    required this.onSelect,
    required this.floating,
    required this.material3,
  });

  final List<MainDestination> items;
  final int index;
  final ValueChanged<int> onSelect;
  final bool floating;
  final bool material3;

  @override
  Widget build(BuildContext context) {
    if (floating || material3) {
      final destinations = [
        for (final item in items)
          NavigationDestination(
            label: item.label,
            icon: item.icon,
            selectedIcon: item.selectedIcon,
          ),
      ];
      if (floating) {
        return FloatingNavigationBar(
          selectedIndex: index,
          onDestinationSelected: onSelect,
          destinations: destinations,
        );
      }
      return _edge(
        context,
        NavigationBar(
          maintainBottomViewPadding: true,
          selectedIndex: index,
          onDestinationSelected: onSelect,
          animationDuration: AppMotion.duration(context, AppMotion.feedback),
          destinations: destinations,
        ),
      );
    }
    return _edge(
      context,
      BottomNavigationBar(
        currentIndex: index,
        onTap: onSelect,
        iconSize: 22,
        selectedFontSize: 12,
        unselectedFontSize: 12,
        type: .fixed,
        items: [
          for (final item in items)
            BottomNavigationBarItem(
              label: item.label,
              icon: item.icon,
              activeIcon: item.selectedIcon,
            ),
        ],
      ),
    );
  }

  Widget _edge(BuildContext context, Widget bar) => DecoratedBox(
    position: .foreground,
    decoration: BoxDecoration(
      border: Border(
        top: BorderSide(
          color: ColorScheme.of(context).outlineVariant,
          width: 0,
        ),
      ),
    ),
    child: bar,
  );
}

class MainSideNavigation extends StatelessWidget {
  const MainSideNavigation({
    super.key,
    required this.items,
    required this.leading,
    required this.index,
    required this.onSelect,
    required this.drawer,
    required this.hideLabels,
  });

  final List<MainDestination> items;
  final Widget leading;
  final int index;
  final ValueChanged<int> onSelect;
  final bool drawer;
  final bool hideLabels;

  @override
  Widget build(BuildContext context) {
    final c = ColorScheme.of(context);
    final left = MediaQuery.viewPaddingOf(context).left;
    Widget child;
    double width = 80;
    if (items.length <= 1) {
      child = SafeArea(
        right: false,
        child: Align(
          alignment: .topCenter,
          child: SingleChildScrollView(child: leading),
        ),
      );
    } else if (drawer) {
      // The drawer row includes two icon gutters. Make room for two scaled
      // Chinese characters, rather than hiding labels at accessibility sizes.
      if (!hideLabels) {
        width = math.max(
          136,
          88 + 2 * MediaQuery.textScalerOf(context).scale(14),
        );
      }
      child = MediaQuery.removePadding(
        context: context,
        removeRight: true,
        child: NavigationDrawer(
          backgroundColor: Colors.transparent,
          onDestinationSelected: onSelect,
          selectedIndex: index,
          tilePadding: const .symmetric(
            vertical: Style.compactSpace,
            horizontal: Style.safeSpace,
          ),
          header: Padding(
            padding: const .symmetric(vertical: Style.pageSpace),
            child: leading,
          ),
          children: [
            for (final item in items)
              NavigationDrawerDestination(
                label: hideLabels
                    ? Semantics(
                        label: item.label,
                        child: const SizedBox.shrink(),
                      )
                    : Text(item.label),
                icon: item.icon,
                selectedIcon: item.selectedIcon,
              ),
          ],
        ),
      );
    } else {
      child = NavigationRail(
        backgroundColor: Colors.transparent,
        groupAlignment: -1,
        scrollable: true,
        leadingAtTop: MediaQuery.sizeOf(context).height >= 480,
        leading: Padding(
          padding: const .symmetric(vertical: Style.safeSpace),
          child: leading,
        ),
        labelType: hideLabels ? .none : .selected,
        onDestinationSelected: onSelect,
        selectedIndex: index,
        destinations: [
          for (final item in items)
            NavigationRailDestination(
              label: Text(item.label),
              icon: item.icon,
              selectedIcon: item.selectedIcon,
            ),
        ],
      );
    }
    return Container(
      width: width + left,
      decoration: BoxDecoration(
        color:
            NavigationRailTheme.of(context).backgroundColor ??
            c.surfaceContainerLow,
        border: Border(right: BorderSide(color: c.outlineVariant, width: 0)),
      ),
      child: child,
    );
  }
}
