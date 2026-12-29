import 'package:material_ui/material_ui.dart'
    show
        BorderRadius,
        Radius,
        BoxConstraints,
        ButtonStyle,
        VisualDensity,
        ColorScheme,
        RoundedRectangleBorder,
        BorderSide;

abstract final class Style {
  // Content, not the physical display, owns the gutter (e.g. after a rail or
  // inside a split view). Keep media density independent of this rhythm.
  static const compactSpace = 4.0;
  static const cardSpace = 8.0;
  static const safeSpace = 12.0;
  static const pageSpace = 16.0;
  static const sectionGap = 24.0;
  static double pageInset(double availableWidth) => switch (availableWidth) {
    <= 360 => safeSpace,
    < 720 => pageSpace,
    _ => sectionGap,
  };

  static const mdRadius = BorderRadius.all(imgRadius);
  static const imgRadius = Radius.circular(12);

  // Paint on the Material itself so an opaque child cannot hide the edge.
  static RoundedRectangleBorder panelShape(
    ColorScheme colors, {
    bool selected = false,
  }) => RoundedRectangleBorder(
    borderRadius: mdRadius,
    side: BorderSide(
      color: selected
          ? colors.primary
          : colors.outlineVariant.withValues(alpha: 0.52),
      width: selected ? 1.4 : 0.8,
    ),
  );
  static const borderRadius6 = BorderRadius.all(.circular(6));
  static const dialogRadius = BorderRadius.all(.circular(20));
  static const bottomSheetRadius = BorderRadius.vertical(top: .circular(24));
  // One pill for every search entry: home bar, search page, in-list searches.
  static const searchRadius = BorderRadius.all(Radius.circular(16));
  static const searchHeight = 44.0;
  static const actionExtent = 44.0;
  static const aspectRatio = 16 / 10;
  static const aspectRatio16x9 = 16 / 9;
  static const aspectRatio3x4 = 3 / 4;
  static const imgMaxRatio = 2.6;
  static const dialogFixedConstraints = BoxConstraints.tightFor(width: 420);
  static const topBarHeight = 52.0;
  static const buttonStyle = ButtonStyle(
    visualDensity: VisualDensity(horizontal: -2, vertical: -1.25),
    tapTargetSize: .shrinkWrap,
  );
  static const placeHolder = '\uFFFC';
}
