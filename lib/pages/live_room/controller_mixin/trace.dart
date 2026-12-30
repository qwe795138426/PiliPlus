part of 'package:PiliPlus/pages/live_room/controller.dart';

mixin _LiveTraceMixin on GetxController, _LiveDataMixin {
  Timer? _liveTraceTimer;
  int _traceGeneration = 0;
  bool _traceEnabled = false;
  LiveTraceReq? _liveTraceReq;
  LiveTraceResp? _liveTraceResp;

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
    if (_liveTraceReq != null) {
      _traceGeneration++;
      _liveTraceTimer?.cancel();
      _liveTraceTimer = null;
      _traceRunning = false;
    }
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

  bool _traceRunning = false;
  int _traceFailures = 0;

  void _startLiveTraceTimer() {
    _traceEnabled = true;
    if (_liveTraceReq == null ||
        !_ownsPlayer ||
        !plPlayerController.wantsPlay ||
        _traceRunning) {
      return;
    }
    _traceRunning = true;
    _traceFailures = 0;
    _liveTraceReq!.seqId = 0;
    _liveTraceResp = null;
    _onLiveTrace();
  }

  void _stopLiveTraceTimer() {
    _traceEnabled = _traceRunning = false;
    _traceGeneration++;
    _liveTraceTimer?.cancel();
    _liveTraceTimer = null;
  }

  Future<void> _onLiveTrace() async {
    final generation = _traceGeneration;
    bool canSend() =>
        _ownsPlayer &&
        plPlayerController.showDanmaku &&
        plPlayerController.wantsPlay;
    if (!canSend()) {
      _stopLiveTraceTimer();
      return;
    }
    final request = _liveTraceReq!;
    LoadingState<LiveTraceResp> res;
    try {
      res = await sendTrace(request);
    } catch (error) {
      if (kDebugMode) debugPrint('Live heartbeat failed: $error');
      res = const LiveTraceTransportError(-1);
    }
    if (generation != _traceGeneration) return;
    if (res is LiveTraceTransportError) {
      if (!canSend() || ++_traceFailures > 2) {
        _stopLiveTraceTimer();
        return;
      }
      final seconds = math.max(
        _liveTraceResp?.interval ?? 0,
        LiveTraceResp.kInterval * _traceFailures,
      );
      _liveTraceTimer = Timer(Duration(seconds: seconds), _onLiveTrace);
      return;
    }
    if (!canSend() || res is! Success<LiveTraceResp>) {
      _stopLiveTraceTimer();
      return;
    }
    final response = res.response;
    // Timer treats a non-positive duration as zero.
    // Never issue a follow-up with an invalid server interval.
    if (response.interval <= 0 ||
        response.interval > const Duration(days: 1).inSeconds) {
      _stopLiveTraceTimer();
      return;
    }
    _traceFailures = 0;
    request.seqId++;
    _liveTraceResp = response;
    _liveTraceTimer = Timer(Duration(seconds: response.interval), _onLiveTrace);
  }
}
