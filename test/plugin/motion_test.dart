import 'package:PiliPlus/common/motion.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/app_bar_ani.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('card releases on scroll and preserves tap and long press', (
    tester,
  ) async {
    var taps = 0;
    var holds = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: ListView(
            children: [
              CardInkWell(
                onTap: () => taps++,
                onLongPress: () => holds++,
                child: const SizedBox(height: 160),
              ),
              const SizedBox(height: 900),
            ],
          ),
        ),
      ),
    );
    final card = find.byType(CardInkWell);
    double scale() => tester
        .widget<AnimatedScale>(
          find.descendant(of: card, matching: find.byType(AnimatedScale)),
        )
        .scale;
    await tester.tap(card);
    await tester.pumpAndSettle();
    await tester.longPress(card);
    await tester.pumpAndSettle();
    final drag = await tester.startGesture(tester.getCenter(card));
    await tester.pump(const Duration(milliseconds: 180));
    expect(scale(), lessThan(1));
    await drag.moveBy(const Offset(0, -45));
    await drag.up();
    await tester.pumpAndSettle();
    expect(scale(), 1);
    expect(taps, 1);
    expect(holds, 1);
  });

  testWidgets('reduced motion leaves pressed cards still and sheets instant', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Material(
            child: CardInkWell(onTap: () {}, child: const SizedBox.expand()),
          ),
        ),
      ),
    );
    final card = find.byType(CardInkWell);
    final gesture = await tester.startGesture(tester.getCenter(card));
    await tester.pump(const Duration(milliseconds: 180));
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    expect(AppMotion.sheet(tester.element(card)), AnimationStyle.noAnimation);
    await gesture.up();
    await tester.pumpAndSettle();
  });
  Widget count(String value, {bool reduced = false}) => MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: MotionCount(value, style: const TextStyle(fontSize: 14)),
    ),
  );

  testWidgets('rapid feedback settles on the latest count', (tester) async {
    await tester.pumpWidget(count('9'));
    await tester.pumpWidget(count('10'));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('9'), findsOneWidget);
    await tester.pumpWidget(count('11'));
    expect(find.text('9'), findsNothing);
    expect(find.text('11'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('9'), findsNothing);
    expect(find.text('10'), findsNothing);
    expect(find.text('11'), findsOneWidget);
  });

  testWidgets('reduced motion skips the count and layout transitions', (
    tester,
  ) async {
    await tester.pumpWidget(count('9', reduced: true));
    await tester.pumpWidget(count('10', reduced: true));
    expect(find.text('9'), findsNothing);
    expect(find.byType(AnimatedSwitcher), findsNothing);
    final context = tester.element(find.byType(MotionCount));
    expect(AppMotion.duration(context, AppMotion.reveal), Duration.zero);
  });

  testWidgets('hidden and exiting controls pass taps through', (tester) async {
    final controller = AnimationController(
      vsync: tester,
      duration: AppMotion.feedback,
    );
    addTearDown(controller.dispose);
    var taps = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
            ),
            AppBarAni(
              toolbarAnimCtr: controller,
              isTop: true,
              isFullScreen: false,
              removeSafeArea: true,
              child: const AbsorbPointer(child: SizedBox.expand()),
            ),
          ],
        ),
      ),
    );
    const center = Offset(400, 300);
    await tester.tapAt(center);
    expect(taps, 1);
    controller.forward();
    await tester.pumpAndSettle();
    await tester.tapAt(center);
    expect(taps, 1);
    controller.reverse();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tapAt(center);
    expect(taps, 2);
    await tester.pumpAndSettle();
  });
}
