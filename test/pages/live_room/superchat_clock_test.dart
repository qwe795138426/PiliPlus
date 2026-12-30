import 'package:PiliPlus/models_new/live/live_superchat/item.dart';
import 'package:PiliPlus/pages/live_room/superchat/countdown_clock.dart';
import 'package:PiliPlus/pages/live_room/superchat/superchat_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../visual_5681/support/visual_host.dart';

import 'sc_fixture.dart';

SuperChatItem _message(int id) => scFixture(id, face: visualImage(1));

void main() {
  registerVisualFixtures();
  testWidgets(
    'one clock stops when hidden, catches up once and releases the last subscription',
    (tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      final clock = SuperChatClock();
      var ticks = 0;
      var other = 0;
      void second() {
        other++;
      }

      void first() {
        ticks++;
        if (ticks == 2) clock.unsubscribe(second);
      }

      clock
        ..subscribe(first)
        ..subscribe(first)
        ..subscribe(second);
      await tester.pump(const Duration(seconds: 1));
      expect([ticks, other], [1, 1]);
      clock.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(clock.running, isFalse);
      await tester.pump(const Duration(minutes: 5));
      expect([ticks, other], [1, 1]);
      clock
        ..didChangeAppLifecycleState(AppLifecycleState.resumed)
        ..didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect([ticks, other], [2, 1]);
      clock.unsubscribe(first);
      expect(clock.running, isFalse);
      await tester.pump(const Duration(seconds: 4));
      expect(ticks, 2);
    },
  );

  testWidgets(
    'expired overlay never clears its replacement or calls back after disposal',
    (tester) async {
      final expired = _message(1)..endTime = 0;
      final fresh = _message(2);
      final current = ValueNotifier(expired);
      final removals = <int>[];
      await pumpVisual(
        tester,
        reducedMotion: true,
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: current,
            builder: (context, item, _) => SuperChatCard(
              item: item,
              onRemove: () => removals.add(item.id),
            ),
          ),
        ),
      );
      current.value = fresh;
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(removals, [1]);
      expect(fresh.expired, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 3));
      expect(removals, [1]);
      current.dispose();
    },
  );

  testWidgets(
    'hidden card recomputes the deadline instead of counting missed ticks',
    (tester) async {
      final item = _message(3);
      var removed = 0;
      final visible = ValueNotifier(false);
      await pumpVisual(
        tester,
        reducedMotion: true,
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: visible,
            builder: (context, enabled, child) =>
                TickerMode(enabled: enabled, child: child!),
            child: SuperChatCard(item: item, onRemove: () => removed++),
          ),
        ),
      );
      item.endTime = 0;
      await tester.pump(const Duration(minutes: 3));
      expect(removed, 0);
      visible.value = true;
      await tester.pump();
      expect(removed, 1);
      expect(item.expired, isTrue);
      await tester.pump(const Duration(seconds: 3));
      expect(removed, 1);
      visible.dispose();
    },
  );

  testWidgets(
    'switching to persistent mode cancels expiry for the same message',
    (tester) async {
      final item = _message(4);
      final persistent = ValueNotifier(false);
      await pumpVisual(
        tester,
        reducedMotion: true,
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: persistent,
            builder: (context, value, _) => SuperChatCard(
              item: item,
              persistentSC: value,
              onRemove: () => fail('persistent message removed'),
            ),
          ),
        ),
      );
      persistent.value = true;
      await tester.pump();
      item.endTime = 0;
      await tester.pump(const Duration(minutes: 1));
      expect(item.expired, isFalse);
      persistent.dispose();
    },
  );
}
