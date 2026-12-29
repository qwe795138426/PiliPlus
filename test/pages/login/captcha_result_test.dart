import 'package:PiliPlus/pages/login/geetest/captcha_result.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Probe extends StatefulWidget {
  const _Probe();
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> with CaptchaResult {
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

void main() {
  for (final remove in [false, true]) {
    testWidgets('captcha only completes its own route (removed: $remove)', (
      t,
    ) async {
      final key = GlobalKey<NavigatorState>();
      await t.pumpWidget(
        MaterialApp(navigatorKey: key, home: const SizedBox.shrink()),
      );
      final nav = key.currentState!;
      final dialog = DialogRoute<Map<String, dynamic>>(
        context: nav.context,
        builder: (_) => const _Probe(),
      );
      Map<String, dynamic>? result;
      nav.push(dialog).then((value) => result = value);
      await t.pumpAndSettle();
      final probe = t.state<_ProbeState>(find.byType(_Probe));
      final cover = MaterialPageRoute<void>(
        builder: (_) => const SizedBox.shrink(),
      );
      nav.push(cover);
      await t.pumpAndSettle();
      probe
        ..finishCaptcha({'proof': 1})
        ..finishCaptcha(null);
      await t.pump();
      expect(cover.isCurrent, isTrue);
      expect(result, isNull);
      if (remove) {
        nav.removeRoute(dialog);
        await t.pumpAndSettle();
        probe.finishCaptcha({'proof': 2});
      }
      nav.pop();
      await t.pumpAndSettle();
      expect(result, remove ? null : {'proof': 1});
      expect(nav.canPop(), isFalse);
    });
  }
}
