import 'package:PiliPlus/pages/setting/view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/visual_host.dart';

void main() {
  registerVisualFixtures();
  for (final mode in ['light', 'dark', 'oled']) {
    testWidgets('settings: $mode keeps sections reachable at large text', (
      tester,
    ) async {
      await pumpVisual(
        tester,
        home: const SettingPage(),
        size: mode == 'light' ? const Size(390, 780) : const Size(320, 720),
        brightness: mode == 'light' ? Brightness.light : Brightness.dark,
        textScale: mode == 'light' ? 1 : 1.4,
        pureBlack: mode == 'oled',
        reducedMotion: mode == 'oled',
      );
      expect(find.text('账号与内容'), findsOneWidget);
      final titleX = tester.getTopLeft(find.text('隐私设置')).dx;
      await saveVisual(tester, 'settings-$mode');
      await tester.scrollUntilVisible(find.text('切换账号'), 240);
      await tester.pumpAndSettle();
      expect(find.text('账户操作与关于'), findsOneWidget);
      expect(tester.getTopLeft(find.text('切换账号')).dx, titleX);
      await saveVisual(tester, 'settings-bottom-$mode');
      expectVisualLayout(tester);
    });
  }
}
