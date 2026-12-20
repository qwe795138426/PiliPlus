part of 'package:PiliPlus/pages/live_room/controller.dart';

mixin _LiveSizeMixin on GetxController, _LiveDataMixin {
  StreamSubscription? _sizeSub;

  void _onSizeChanged((int, int) value) {
    final isVertical = value.$2 > value.$1;
    this.isVertical.value = isVertical;
    plPlayerController.isVertical = isVertical;
  }

  void _startSizeSub() {
    _stopSizeSub();
    if (isVertical.value) return;
    final owner = PlPlayerController.playOwner;
    final source = plPlayerController.playbackSource;
    _sizeSub = plPlayerController.videoPlayerController?.stream.size.listen(
      (value) {
        if (!isClosed &&
            PlPlayerController.playOwner == owner &&
            plPlayerController.playbackSource == source) {
          _onSizeChanged(value);
        }
      },
    );
  }

  void _stopSizeSub() {
    _sizeSub?.cancel();
    _sizeSub = null;
  }

  @override
  void onClose() {
    _stopSizeSub();
    super.onClose();
  }
}
