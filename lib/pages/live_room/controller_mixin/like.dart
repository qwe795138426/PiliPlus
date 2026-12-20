part of 'package:PiliPlus/pages/live_room/controller.dart';

mixin _LiveLikeMixin on GetxController, _LiveDataMixin {
  final _likes = LiveLikeBatch();
  RxInt get likeClickTime => _likes.count;

  void onLikeTapDown(_) {
    if (_ownsPlayer && plPlayerController.visible) _likes.down(roomId);
  }

  void onLikeTapUp([_]) {
    _likes.up(_sendLikes);
  }

  Future<void> _sendLikes(int room, int clicks, bool Function() current) async {
    bool valid() =>
        _ownsPlayer &&
        current() &&
        room == roomId &&
        plPlayerController.visible;
    if (!isMainLogin || !valid()) return;
    final res = await LiveHttp.liveLikeReport(
      clickTime: clicks,
      roomId: room,
      uid: mid,
      anchorId: roomInfoH5.value?.roomInfo?.uid,
    );
    if (!valid()) return;
    if (res.isSuccess) {
      SmartDialog.showToast('点赞成功');
    } else {
      res.toast();
    }
  }
}
