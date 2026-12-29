import 'dart:ui' show SemanticsAction;

import 'package:PiliPlus/pages/video/introduction/ugc/widgets/action_item.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/triple_mixin.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class _Triple extends GetxController
    with GetSingleTickerProviderStateMixin, TripleMixin {
  int likes = 0;
  int triples = 0;

  @override
  bool get isLogin => true;
  @override
  int get copyright => 1;
  @override
  void onPayCoin(int coin, bool coinWithLike) {}
  @override
  void actionLikeVideo() => likes++;
  @override
  void actionTriple() => triples++;
}

void main() {
  tearDown(Get.reset);

  for (final expand in [true, false]) {
    testWidgets('like semantics, keyboard, tap and hold (expand=$expand)', (
      tester,
    ) async {
      final triple = Get.put(_Triple());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ActionItem(
                    icon: const Icon(Icons.thumb_up),
                    semanticsLabel: '点赞',
                    expand: expand,
                    onStartTriple: triple.onStartTriple,
                    onCancelTriple: triple.onCancelTriple,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      final semantics = tester.ensureSemantics();
      final button = find.byType(ActionItem);
      final node = tester.getSemantics(find.bySemanticsLabel(RegExp('点赞')));
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      node.owner!.performAction(
        node.id,
        SemanticsAction.tap,
      );
      await tester.pump();
      expect(triple.likes, 1);
      semantics.dispose();
      expect(triple.triples, 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(triple.likes, 2);
      expect(triple.triples, 0);

      await tester.tap(button);
      await tester.pump();
      expect(triple.likes, 3);
      expect(triple.triples, 0);

      final cancelled = await tester.startGesture(tester.getCenter(button));
      await tester.pump(const Duration(milliseconds: 80));
      await cancelled.moveBy(const Offset(400, 0));
      await cancelled.up();
      await tester.pump();
      expect(triple.likes, 3);
      expect(triple.triples, 0);

      final hold = await tester.startGesture(tester.getCenter(button));
      await tester.pump(const Duration(milliseconds: 110));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1201));
      await tester.pump();
      expect(triple.triples, 1);
      await hold.up();
      await tester.pump();
      expect(triple.likes, 3);
      expect(triple.triples, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
