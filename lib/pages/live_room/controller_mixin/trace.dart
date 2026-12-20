part of 'package:PiliPlus/pages/live_room/controller.dart';

mixin _LiveTraceMixin on GetxController, _LiveDataMixin {
  Timer? _liveTraceTimer;
  int _traceGeneration = 0;
  bool _traceEnabled = false;
  int? _pendingTrace;
  LiveTraceReq? _liveTraceReq;
  LiveTraceResp? _liveTraceResp;
  int get _liveTraceInterval =>
      _liveTraceResp?.interval ?? LiveTraceResp.kInterval;

  Future<void> _initLiveTraceIfNeeded() async {
    if (isClosed || !isLoaded.value || !heartbeat.isLogin) return;
    try {
      // id
      final ruid = this.ruid!;
      final roomInfo = roomInfoH5.rawValue?.roomInfo;
      if (roomInfo == null) {
        Utils.reportError('liveTrace: null roomInfo');
        return;
      }
      final parentAreaId = roomInfo.parentAreaId!;
      final areaId = roomInfo.areaId!;

      // liveBuvid
      final cookies = await heartbeat.cookieJar.loadForRequest(
        Uri.parse(HttpString.baseUrl),
      );
      final liveBuvid = cookies
          .firstWhereOrNull((cookie) => cookie.name == 'LIVE_BUVID')
          ?.value;
      if (isClosed) return;
      if (liveBuvid == null) {
        Utils.reportError('liveTrace: null liveBuvid');
        return;
      }

      prepareTrace(
        LiveTraceReq(
          parentAreaId: parentAreaId,
          areaId: areaId,
          roomId: roomId,
          liveBuvid: liveBuvid,
          ruid: ruid,
        ),
      );
    } catch (_) {
      if (kDebugMode) rethrow;
    }
  }

  @protected
  void prepareTrace(LiveTraceReq request) {
    _liveTraceReq = request;
    if (_traceEnabled && plPlayerController.showDanmaku) _startLiveTraceTimer();
  }

  @protected
  Future<LoadingState<LiveTraceResp>> sendTrace(LiveTraceReq request) =>
      request.seqId == 0
      ? LiveHttp.liveTraceE(traceReq: request, heartbeat: heartbeat)
      : LiveHttp.liveTraceX(
          traceReq: request,
          traceResp: _liveTraceResp!,
          heartbeat: heartbeat,
        );

  void _startLiveTraceTimer() {
    _traceEnabled = true;
    if (_liveTraceReq == null ||
        !_ownsPlayer ||
        !plPlayerController.wantsPlay ||
        _liveTraceTimer != null) {
      return;
    }
    _liveTraceReq!.seqId = 0; // reset
    _liveTraceResp = null;
    _onLiveTrace();
    _liveTraceTimer = Timer.periodic(
      Duration(seconds: _liveTraceInterval),
      _onLiveTrace,
    );
  }

  void _stopLiveTraceTimer() {
    _traceEnabled = false;
    _traceGeneration++;
    _liveTraceTimer?.cancel();
    _liveTraceTimer = null;
  }

  Future<void> _onLiveTrace([_]) async {
    // A pushed route may leave the stream playing, or take over the player.
    if (!_ownsPlayer ||
        !plPlayerController.showDanmaku ||
        !plPlayerController.wantsPlay) {
      _stopLiveTraceTimer();
      return;
    }
    final generation = _traceGeneration;
    if (_pendingTrace == generation) return;
    _pendingTrace = generation;
    final request = _liveTraceReq!;
    final LoadingState<LiveTraceResp> res;
    try {
      res = await sendTrace(request);
    } finally {
      if (_pendingTrace == generation) _pendingTrace = null;
    }
    if (!_ownsPlayer ||
        generation != _traceGeneration ||
        !identical(request, _liveTraceReq)) {
      return;
    }
    if (res case Success(:final response)) {
      // A delayed response from before stop must not advance a restarted visit.
      request.seqId++;
      // update interval
      final newInterval = response.interval;
      if (_liveTraceInterval != newInterval) {
        _liveTraceTimer?.cancel();
        _liveTraceTimer = Timer.periodic(
          Duration(seconds: newInterval),
          _onLiveTrace,
        );
      }

      _liveTraceResp = response;
    } else {
      Utils.reportError('live trace error: $res');
      _stopLiveTraceTimer();
    }
  }
}
