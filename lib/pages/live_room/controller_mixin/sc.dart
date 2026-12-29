part of 'package:PiliPlus/pages/live_room/controller.dart';

mixin _LiveSCMixin on GetxController, _LiveDataMixin {
  late final fsSC = Rxn<SuperChatItem>();
  late final enableFSSC = Pref.enableFullScreenSC;
  late final fsSCScale = Pref.fullScreenSCScale;
  late final fsSCOpacity = Pref.fullScreenSCOpacity;

  final superChatType = Pref.superChatType;
  late final showSuperChat = superChatType != SuperChatType.disable;
  late final RxList<SuperChatItem> superChatMsg = <SuperChatItem>[].obs;

  late final RxInt pageIndex = 0.obs;
  PageController? pageController;

  @override
  void onInit() {
    if (showSuperChat) pageController = PageController();
    super.onInit();
  }

  Future<void> getSuperChatMsg(bool Function() current) async {
    final res = await LiveHttp.superChatMsg(roomId);
    if (!current()) return;
    if (res.dataOrNull?.list case final list? when list.isNotEmpty) {
      final ids = superChatMsg.map((item) => item.id).toSet();
      superChatMsg.addAll(list.where((item) => ids.add(item.id)));
      _refreshSCExpiry();
    }
  }

  Timer? _expiryTimer;
  bool _expiryActive = false;

  void _setSCActive(bool active) {
    if (_expiryActive == active || superChatType != SuperChatType.valid) return;
    _expiryActive = active;
    _refreshSCExpiry();
  }

  void removeExpiredSC(SuperChatItem item) {
    // When playback is paused the room timer is stopped, but the panel may
    // still be on screen. Only a card from this list may remove itself.
    if (!_expiryActive &&
        !isClosed &&
        superChatType == SuperChatType.valid &&
        item.expired) {
      superChatMsg.remove(item);
    }
  }

  void addSuperChat(SuperChatItem item) {
    if (isClosed ||
        !showSuperChat ||
        superChatMsg.any((entry) => entry.id == item.id)) {
      return;
    }
    superChatMsg.insert(0, item);
    _refreshSCExpiry();
  }

  // Keep the count correct even for unmounted list items. The hidden tab needs
  // no per-second tick: wake only at the earliest expiration, not once per card.
  void _refreshSCExpiry() {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    if (!_expiryActive || isClosed || superChatMsg.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    bool expired(SuperChatItem item) =>
        item.expired || item.endTime * 1000 <= now;
    if (superChatMsg.any(expired)) superChatMsg.removeWhere(expired);
    if (superChatMsg.isEmpty) return;
    final next = superChatMsg.map((item) => item.endTime).reduce(math.min);
    _expiryTimer = Timer(
      Duration(milliseconds: next * 1000 - now),
      _refreshSCExpiry,
    );
  }

  @override
  void onClose() {
    _setSCActive(false);
    pageController?.dispose();
    pageController = null;
    if (showSuperChat) {
      superChatMsg.clear();
      if (enableFSSC) fsSC.value = null;
    }
    super.onClose();
  }
}
