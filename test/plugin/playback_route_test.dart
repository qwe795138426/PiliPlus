import 'package:PiliPlus/common/widgets/flutter/pop_scope.dart' show popScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  tearDown(Get.reset);

  testWidgets(
    'Back consumed by an inner layer is not a confirmed player exit',
    (tester) async {
      final allowExit = ValueNotifier(false);
      final events = <bool>[];
      await tester.pumpWidget(
        GetMaterialApp(
          defaultTransition: Transition.noTransition,
          initialRoute: '/',
          getPages: [
            GetPage(name: '/', page: () => const SizedBox.shrink()),
            GetPage(
              name: '/player',
              page: () => ValueListenableBuilder(
                valueListenable: allowExit,
                builder: (_, canPop, child) => popScope(
                  canPop: canPop,
                  onPopInvokedWithResult: (didPop, _) {
                    events.add(didPop);
                    if (!didPop) allowExit.value = true;
                  },
                  child: const SizedBox.shrink(),
                ),
              ),
            ),
          ],
        ),
      );
      Get.toNamed<void>('/player');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/player');
      expect(events, [false]);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/');
      expect(events, [false, true]);
      allowExit.dispose();
    },
  );

  for (final lateMount in [false, true]) {
    testWidgets(
      'Back is delivered to the route containing the player (late mount: $lateMount)',
      (tester) async {
        final attached = ValueNotifier(!lateMount);
        final events = <bool>[];
        await tester.pumpWidget(
          GetMaterialApp(
            defaultTransition: Transition.noTransition,
            initialRoute: '/',
            getPages: [
              GetPage(name: '/', page: () => const SizedBox.shrink()),
              GetPage(
                name: '/player',
                page: () => ValueListenableBuilder(
                  valueListenable: attached,
                  builder: (_, mounted, child) => mounted
                      ? popScope(
                          onPopInvokedWithResult: (didPop, _) =>
                              events.add(didPop),
                          child: const SizedBox.shrink(),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
              GetPage(name: '/cover', page: () => const SizedBox.shrink()),
            ],
          ),
        );
        Get.toNamed<void>('/player');
        await tester.pumpAndSettle();
        Get.toNamed<void>('/cover');
        await tester.pumpAndSettle();
        expect(Get.currentRoute, '/cover');
        attached.value = true;
        await tester.pump();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(Get.currentRoute, '/player');
        expect(
          events,
          isEmpty,
          reason: 'popping the cover is not a player exit',
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(Get.currentRoute, '/');
        expect(events, [true]);
        attached.dispose();
      },
    );
  }
}
