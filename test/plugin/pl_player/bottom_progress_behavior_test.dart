import 'package:PiliPlus/plugin/pl_player/models/bottom_progress_behavior.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('OLED mode hides the idle progress bar only in fullscreen', () {
    for (final behavior in BtmProgressBehavior.values) {
      expect(
        behavior.showWithoutControls(
          fullScreen: true,
          seeking: false,
          oledFullScreen: true,
        ),
        isFalse,
        reason: behavior.name,
      );
      expect(
        behavior.showWithoutControls(
          fullScreen: false,
          seeking: false,
          oledFullScreen: true,
        ),
        behavior.showWithoutControls(
          fullScreen: false,
          seeking: false,
          oledFullScreen: false,
        ),
        reason: behavior.name,
      );
    }
  });

  test('seeking still shows progress with OLED mode enabled', () {
    expect(
      BtmProgressBehavior.alwaysHide.showWithoutControls(
        fullScreen: true,
        seeking: true,
        oledFullScreen: true,
      ),
      isTrue,
    );
  });
}
