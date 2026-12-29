import 'package:PiliPlus/plugin/pl_player/widgets/gesture_hud.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget frame(Widget child) => MaterialApp(
    home: Center(child: SizedBox(width: 130, child: child)),
  );

  testWidgets('shows mute and keeps boosted volume readable', (tester) async {
    await tester.pumpWidget(
      frame(GestureHud.level(brightness: false, value: 0)),
    );
    expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);
    await tester.pumpWidget(
      frame(GestureHud.level(brightness: false, value: 1.5)),
    );
    expect(find.text('150%'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      1,
    );
  });

  testWidgets('brightness level and text match', (tester) async {
    await tester.pumpWidget(
      frame(GestureHud.level(brightness: true, value: 0.42)),
    );
    expect(find.byIcon(Icons.brightness_6_rounded), findsOneWidget);
    expect(find.text('42%'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.42,
    );
  });

  testWidgets('long seek times fit a narrow player', (tester) async {
    await tester.pumpWidget(
      frame(GestureHud.seek(position: '12:34:56', duration: '123:45:56')),
    );
    expect(find.text('12:34:56'), findsOneWidget);
    expect(find.textContaining('123:45:56'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
