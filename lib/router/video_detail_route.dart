import 'package:PiliPlus/common/motion.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

// Keep GetX's transition builder, route observers and controller ownership.
// This fork of GetPage has no per-page duration option.
class VideoDetailRoute extends GetPageRoute<void> {
  VideoDetailRoute._(GetPage page, Object arguments)
    : super(
        settings: RouteSettings(name: name, arguments: arguments),
        page: page.page,
        parameter: page.parameters,
        binding: page.binding,
        bindings: page.bindings,
        middlewares: page.middlewares,
      );

  static const name = '/videoV';

  static Future<void>? open(Object arguments, {required bool replace}) {
    final navigator = Get.key.currentState;
    if (navigator == null) return null;
    final match = Get.routeTree.matchRoute(name);
    Get.parameters = match.parameters;
    final route = VideoDetailRoute._(match.route!, arguments);
    return replace ? navigator.pushReplacement(route) : navigator.push(route);
  }

  bool get _instant =>
      Get.defaultTransition == Transition.noTransition ||
      navigator?.context
              .getInheritedWidgetOfExactType<MediaQuery>()
              ?.data
              .disableAnimations ==
          true;

  @override
  Duration get transitionDuration =>
      _instant ? Duration.zero : AppMotion.reveal;

  @override
  Duration get reverseTransitionDuration =>
      _instant ? Duration.zero : AppMotion.feedback;
}
