import 'package:PiliPlus/plugin/pl_player/widgets/player_status_strip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget frame(String time, [int? battery]) => MaterialApp(
    home: Center(
      child: PlayerStatusStrip(time: time, battery: battery),
    ),
  );

  testWidgets('no background before data arrives, then clock alone', (
    tester,
  ) async {
    await tester.pumpWidget(frame(''));
    expect(
      find.descendant(
        of: find.byType(PlayerStatusStrip),
        matching: find.byType(DecoratedBox),
      ),
      findsNothing,
    );
    await tester.pumpWidget(frame('12:30'));
    expect(find.text('12:30'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
  });

  testWidgets('low battery highlight ends above twenty percent', (
    tester,
  ) async {
    await tester.pumpWidget(frame('12:30', 20));
    expect(
      tester.widget<Text>(find.text('20%')).style!.color,
      isNot(Colors.white),
    );
    await tester.pumpWidget(frame('12:31', 21));
    expect(tester.widget<Text>(find.text('21%')).style!.color, Colors.white);
    expect(find.text('12:31'), findsOneWidget);
  });
}
