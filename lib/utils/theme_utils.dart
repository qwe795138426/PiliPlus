import 'dart:io' show Platform;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/font_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoThemeData;
import 'package:flutter/foundation.dart' show PlatformDispatcher;
import 'package:material_ui/material_ui.dart';

class ThemeExt extends ThemeExtension<ThemeExt> {
  final FontWeight bold;

  const ThemeExt({this.bold = .bold});

  @override
  ThemeExt copyWith({FontWeight? bold}) {
    return ThemeExt(bold: bold ?? this.bold);
  }

  @override
  ThemeExt lerp(ThemeExtension<ThemeExt>? other, double t) {
    if (other is! ThemeExt) return this;

    return ThemeExt(bold: bold);
  }
}

abstract final class ThemeUtils {
  static late ThemeData lightTheme;
  static late ThemeData darkTheme;
  static late ThemeMode themeMode;

  static ThemeData get theme {
    if (themeMode == .dark ||
        (themeMode == .system &&
            PlatformDispatcher.instance.platformBrightness == .dark)) {
      return darkTheme;
    }
    return lightTheme;
  }

  static bool get isDarkMode => theme.isDark;

  static String themeUrl(bool isDark) =>
      'native.theme=${isDark ? 2 : 1}&night=${isDark ? 1 : 0}';

  // Heights are line boxes, not widget constraints: they grow with the actual
  // text scaler. Zero tracking keeps mixed Chinese/Latin runs quiet.
  static TextTheme _readingScale(String? family, FontWeight? weight) {
    TextStyle line(
      double size,
      double leading, [
      FontWeight emphasis = .w400,
    ]) => TextStyle(
      fontFamily: family,
      fontSize: size,
      height: leading / size,
      letterSpacing: 0,
      fontWeight: weight ?? emphasis,
    );
    return TextTheme(
      displayLarge: line(52, 62, .w500),
      displayMedium: line(44, 54, .w500),
      displaySmall: line(36, 46, .w500),
      headlineLarge: line(30, 40, .w600),
      headlineMedium: line(26, 36, .w600),
      headlineSmall: line(23, 32, .w600),
      titleLarge: line(20, 26, .w600),
      titleMedium: line(16, 22, .w600),
      titleSmall: line(15, 21, .w500),
      bodyLarge: line(16, 24),
      bodyMedium: line(14, 21),
      bodySmall: line(12, 17),
      labelLarge: line(14, 20, .w500),
      labelMedium: line(12, 16, .w500),
      labelSmall: line(11, 15, .w500),
    );
  }

  static ThemeData getThemeData({
    required ColorScheme colorScheme,
    required bool isDynamic,
    bool isDark = false,
  }) {
    final weight = Pref.appFontWeight;
    final customFont = FontUtils.fontFamily;
    // TODO: remove in next flutter stable
    // https://github.com/flutter/flutter/issues/196630
    // On iOS, leaving fontFamily null resolves Material 3's 'CupertinoSystemText',
    // which CoreText does not recognize and falls back through Helvetica per CJK
    // character (~138x slower TextPainter.layout() on iOS 27.2.1, causing 80-220ms
    // flushLayout() stalls during scrolling). Defaulting to 'PingFang SC' with
    // native CJK fallbacks avoids CoreText fallback while preserving iOS typography.
    final family = customFont ?? (Platform.isIOS ? 'PingFang SC' : null);
    final fontFamilyFallback = Platform.isIOS
        ? (customFont != null
              ? const [
                  'PingFang SC',
                  'PingFang TC',
                  'PingFang HK',
                  '.AppleSystemUIFont',
                ]
              : const ['PingFang TC', 'PingFang HK', '.AppleSystemUIFont'])
        : null;
    // An explicitly chosen Regular is as much a preference as Bold or Light.
    final text = _readingScale(
      family,
      GStorage.setting.containsKey(SettingBoxKey.appFontWeightV2)
          ? weight
          : null,
    );
    final c = colorScheme;
    final selectedIcon = IconThemeData(size: 24, color: c.onPrimaryContainer);
    final otherIcon = IconThemeData(size: 24, color: c.onSurfaceVariant);
    final navIcons = WidgetStateProperty.resolveWith<IconThemeData>(
      (states) => states.contains(WidgetState.disabled)
          ? otherIcon.copyWith(color: c.onSurface.withValues(alpha: .38))
          : states.contains(WidgetState.selected)
          ? selectedIcon
          : otherIcon,
    );
    WidgetStateProperty<TextStyle> navText(TextStyle style, Color selected) =>
        WidgetStateProperty.resolveWith(
          (states) => style.copyWith(
            color: states.contains(WidgetState.disabled)
                ? c.onSurface.withValues(alpha: .38)
                : states.contains(WidgetState.selected)
                ? selected
                : c.onSurfaceVariant,
          ),
        );

    const indicatorShape = RoundedRectangleBorder(borderRadius: Style.mdRadius);
    final theme = ThemeData(
      useMaterial3: true,
      colorScheme: c,
      fontFamily: family,
      fontFamilyFallback: fontFamilyFallback,
      extensions: [
        weight == .normal ? const ThemeExt() : ThemeExt(bold: weight),
      ],
      textTheme: text,
      primaryTextTheme: text,
      appBarTheme: AppBarThemeData(
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: Style.safeSpace,
        centerTitle: false,
        foregroundColor: c.onSurface,
        titleTextStyle: text.titleLarge!.copyWith(color: c.onSurface),
      ),
      tabBarTheme: TabBarThemeData(
        labelStyle: text.titleSmall,
        labelColor: c.primary,
        unselectedLabelStyle: text.bodyMedium,
        unselectedLabelColor: c.onSurfaceVariant,
        labelPadding: const .symmetric(horizontal: Style.safeSpace),
        indicatorColor: c.primary,
        indicatorSize: .label,
        dividerColor: c.outlineVariant,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        indicatorColor: c.primaryContainer,
        indicatorShape: indicatorShape,
        labelPadding: const .only(top: Style.compactSpace),
        labelTextStyle: navText(text.labelMedium!, c.onSurface),
        iconTheme: navIcons,
      ),
      navigationRailTheme: NavigationRailThemeData(
        indicatorColor: c.primaryContainer,
        indicatorShape: indicatorShape,
        useIndicator: true,
        selectedIconTheme: selectedIcon,
        unselectedIconTheme: otherIcon,
        selectedLabelTextStyle: text.labelMedium!.copyWith(color: c.onSurface),
        unselectedLabelTextStyle: text.labelMedium!.copyWith(
          color: c.onSurfaceVariant,
        ),
      ),
      navigationDrawerTheme: NavigationDrawerThemeData(
        elevation: 0,
        indicatorColor: c.primaryContainer,
        indicatorShape: indicatorShape,
        labelTextStyle: navText(text.labelLarge!, c.onPrimaryContainer),
        iconTheme: navIcons,
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        elevation: 0,
        selectedItemColor: c.primary,
        unselectedItemColor: c.onSurfaceVariant,
        selectedLabelStyle: text.labelMedium,
        unselectedLabelStyle: text.labelMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        elevation: 0,
        actionTextColor: c.inversePrimary,
        closeIconColor: c.onInverseSurface,
        backgroundColor: c.inverseSurface,
        contentTextStyle: text.bodyMedium!.copyWith(color: c.onInverseSurface),
      ),
      popupMenuTheme: PopupMenuThemeData(
        elevation: 0,
        menuPadding: const .symmetric(vertical: Style.compactSpace),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.bodyMedium!.copyWith(
            color: states.contains(WidgetState.disabled)
                ? c.onSurface.withValues(alpha: .38)
                : c.onSurface,
          ),
        ),
      ),
      cardTheme: const CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: indicatorShape,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        // ignore: deprecated_member_use
        year2023: false,
        color: c.primary,
        refreshBackgroundColor: c.surfaceContainerHigh,
      ),
      dialogTheme: DialogThemeData(
        titleTextStyle: text.titleLarge!.copyWith(color: c.onSurface),
        contentTextStyle: text.bodyMedium!.copyWith(color: c.onSurfaceVariant),
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 420),
        insetPadding: const .symmetric(horizontal: 24, vertical: 16),
        actionsPadding: const .fromLTRB(20, 4, 20, 16),
        elevation: 0,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        elevation: 0,
        modalElevation: 0,
        dragHandleColor: c.onSurfaceVariant,
        dragHandleSize: const Size(36, 4),
      ),
      // ignore: deprecated_member_use
      sliderTheme: const SliderThemeData(year2023: false),
      tooltipTheme: TooltipThemeData(
        textStyle: text.bodySmall!.copyWith(color: c.onInverseSurface),
        decoration: BoxDecoration(
          color: c.inverseSurface,
          borderRadius: Style.borderRadius6,
        ),
      ),
      cupertinoOverrideTheme: CupertinoThemeData(
        selectionHandleColor: c.primary,
      ),
      switchTheme: const SwitchThemeData(
        padding: .zero,
        materialTapTargetSize: .shrinkWrap,
        thumbIcon: WidgetStateProperty<Icon?>.fromMap(
          <WidgetStatesConstraint, Icon?>{
            WidgetState.selected: Icon(Icons.done),
            WidgetState.any: null,
          },
        ),
      ),
      expansionTileTheme: const ExpansionTileThemeData(
        shape: Border(),
        collapsedShape: Border(),
      ),
      listTileTheme: ListTileThemeData(
        controlAffinity: .leading,
        titleTextStyle: text.titleSmall!.copyWith(color: c.onSurface),
        subtitleTextStyle: text.bodyMedium!.copyWith(color: c.onSurfaceVariant),
        horizontalTitleGap: Style.safeSpace,
        selectedColor: c.primary,
      ),
      filledButtonTheme: const FilledButtonThemeData(
        style: ButtonStyle(
          shadowColor: WidgetStatePropertyAll(Colors.transparent),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {TargetPlatform.android: ZoomPageTransitionsBuilder()},
      ),
    );
    return isDark && Pref.isPureBlackTheme
        ? darkenTheme(theme)
        : _applySurfaces(theme, c);
  }

  // A canvas, a quiet grouping surface and a clearly edged transient layer.
  // Never use a low-alpha foreground for ordinary secondary text.
  static ThemeData _applySurfaces(ThemeData theme, ColorScheme c) {
    final bar = c.surface == Colors.black ? c.surface : c.surfaceContainerLow;
    final edge = BorderSide(color: c.outlineVariant, width: 0);
    final menuShape = RoundedRectangleBorder(
      borderRadius: Style.mdRadius,
      side: edge,
    );
    return theme.copyWith(
      colorScheme: c,
      canvasColor: c.surface,
      scaffoldBackgroundColor: c.surface,
      appBarTheme: theme.appBarTheme.copyWith(backgroundColor: c.surface),
      cardTheme: theme.cardTheme.copyWith(
        color: c.surfaceContainer,
        shape: Style.panelShape(c),
      ),
      navigationBarTheme: theme.navigationBarTheme.copyWith(
        backgroundColor: bar,
      ),
      bottomNavigationBarTheme: theme.bottomNavigationBarTheme.copyWith(
        backgroundColor: bar,
      ),
      navigationRailTheme: theme.navigationRailTheme.copyWith(
        backgroundColor: bar,
      ),
      navigationDrawerTheme: theme.navigationDrawerTheme.copyWith(
        backgroundColor: bar,
      ),
      popupMenuTheme: theme.popupMenuTheme.copyWith(
        color: c.surfaceContainerHigh,
        shape: menuShape,
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          elevation: const WidgetStatePropertyAll(0),
          backgroundColor: WidgetStatePropertyAll(c.surfaceContainerHigh),
          shape: WidgetStatePropertyAll(menuShape),
        ),
      ),
      dialogTheme: theme.dialogTheme.copyWith(
        backgroundColor: c.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: Style.dialogRadius,
          side: edge,
        ),
      ),
      bottomSheetTheme: theme.bottomSheetTheme.copyWith(
        backgroundColor: c.surfaceContainer,
        modalBackgroundColor: c.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: Style.bottomSheetRadius,
          side: edge,
        ),
      ),
    );
  }

  static ThemeData darkenTheme(ThemeData theme) {
    final c = theme.colorScheme;
    // Only recast surfaces. Preserve the user's accent and M3 ink pairs.
    return _applySurfaces(
      theme,
      c.copyWith(
        surface: Colors.black,
        surfaceDim: Colors.black,
        surfaceContainerLowest: Colors.black,
        surfaceContainerLow: c.surfaceContainerLow.darken(.75),
        surfaceContainer: c.surfaceContainer.darken(.6),
        surfaceContainerHigh: c.surfaceContainerHigh.darken(.45),
        surfaceContainerHighest: c.surfaceContainerHighest.darken(.35),
      ),
    );
  }
}
