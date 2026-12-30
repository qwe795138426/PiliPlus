import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// One observer for the lifetime of the Android app.
class AndroidImageCachePolicy with WidgetsBindingObserver {
  AndroidImageCachePolicy(this._cache, int budgetMiB, {this.readCoverMode})
    : _foregroundBytes = budgetMiB << 20 {
    _channel.setMethodCallHandler(_handlePowerEvent);
    _refreshCoverMode();
    final binding = WidgetsBinding.instance..addObserver(this);
    _cache.maximumSizeBytes = _foregroundBytes;
    if (binding.lifecycleState == AppLifecycleState.paused) {
      didChangeAppLifecycleState(AppLifecycleState.paused);
    }
  }

  final int Function()? readCoverMode;
  static const _channel = MethodChannel('piliplus/power');
  static final power = ValueNotifier(const PowerStatus());
  static final _cover = ValueNotifier(VideoCoverMode.normal);
  static ValueListenable<VideoCoverMode> get coverChanges => _cover;
  static VideoCoverMode get coverMode => _cover.value;

  int _revision = 0;

  Future<void> _handlePowerEvent(MethodCall call) async {
    if (call.method == 'changed') _applySnapshot(call.arguments);
  }

  void _applySnapshot(Object? data) {
    if (data case {'mode': final int raw, 'thermal': final int? thermal}) {
      _revision++;
      _setMode(raw, thermal);
    }
  }

  void _refreshCoverMode() {
    _setMode(readCoverMode?.call(), power.value.thermal);
    unawaited(_readSnapshot(++_revision));
  }

  Future<void> _readSnapshot(int revision) async {
    try {
      final data = await _channel.invokeMethod<Object>('snapshot');
      if (revision == _revision) _applySnapshot(data);
    } on MissingPluginException {
      // The activity can still be starting. Its onStart also pushes a snapshot.
    } on PlatformException {
      // Keep the synchronous cover policy if the system service is unavailable.
    }
  }

  @visibleForTesting
  static void debugSetMode(int raw, int? thermal) => _setMode(raw, thermal);

  static void _setMode(int? raw, int? thermal) {
    final mode = switch (raw) {
      1 => VideoCoverMode.lowMemory,
      2 => VideoCoverMode.powerSave,
      _ => VideoCoverMode.normal,
    };
    final previous = power.value;
    if (!previous.available ||
        previous.mode != mode ||
        previous.thermal != thermal) {
      power.value = PowerStatus(mode: mode, thermal: thermal, available: true);
      // Do not rebuild all visible thumbnails on minor thermal changes.
      _cover.value = power.value.effectiveMode;
    }
  }

  final ImageCache _cache;
  final int _foregroundBytes;
  Timer? _trim;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      // Avoid decoding again after a short app switch. Inactive includes PiP.
      _trim ??= Timer(const Duration(seconds: 30), () {
        _trim = null;
        // Keep more decoded covers on large devices, not under power/heat pressure.
        final generous =
            _foregroundBytes >= (64 << 20) &&
            coverMode == VideoCoverMode.normal;
        _cache.maximumSizeBytes = _foregroundBytes ~/ (generous ? 2 : 4);
      });
    } else if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive) {
      if (state == AppLifecycleState.resumed) _refreshCoverMode();
      _trim?.cancel();
      _trim = null;
      _cache.maximumSizeBytes = _foregroundBytes;
    }
  }

  void dispose() {
    _revision++;
    _trim?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _channel.setMethodCallHandler(null);
    power.value = const PowerStatus();
    _cover.value = VideoCoverMode.normal;
  }
}

class PowerStatus {
  const PowerStatus({
    this.mode = VideoCoverMode.normal,
    this.thermal,
    this.available = false,
  });

  final bool available;
  String get saverLabel => !available
      ? '不可用'
      : mode == VideoCoverMode.powerSave
      ? '已开启'
      : '未开启';

  final VideoCoverMode mode;
  final int? thermal;

  // Android THERMAL_STATUS_SEVERE or above.
  bool get hot => switch (thermal) {
    3 || 4 || 5 || 6 => true,
    _ => false,
  };
  String get policyLabel => hot
      ? '高温保护'
      : switch (mode) {
          VideoCoverMode.powerSave => '省电',
          VideoCoverMode.lowMemory => '低内存',
          VideoCoverMode.normal => '标准',
        };
  VideoCoverMode get effectiveMode => hot ? VideoCoverMode.powerSave : mode;
  int get previewLimit => hot
      ? 1
      : mode == VideoCoverMode.normal
      ? 3
      : 2;
  String get thermalLabel => switch (thermal) {
    0 => '正常',
    1 => '轻微',
    2 => '中等',
    3 => '严重',
    4 => '临界',
    5 => '紧急',
    6 => '即将关机',
    _ => '不支持或不可用',
  };
}

enum VideoCoverMode {
  normal,
  lowMemory,
  powerSave;

  int? decodeSize(int? pixels, double logicalSize) {
    if (this == normal || pixels == null || logicalSize <= 0) return pixels;
    final limit = (logicalSize * 2).ceil();
    return pixels > limit ? limit : pixels;
  }
}
