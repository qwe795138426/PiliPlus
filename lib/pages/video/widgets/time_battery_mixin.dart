/*
 * This file is part of PiliPlus
 *
 * PiliPlus is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * PiliPlus is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with PiliPlus.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'dart:async' show Timer, StreamSubscription;

import 'package:PiliPlus/common/widgets/marquee.dart' show ContextSingleTicker;
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/player_status_strip.dart';
import 'package:PiliPlus/services/logger.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get_rx/src/rx_types/rx_types.dart';
import 'package:get/get_state_manager/src/rx_flutter/rx_obx_widget.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

mixin ToolbarAnimMixin<T extends StatefulWidget> on TimeBatteryMixin<T> {
  AnimationController get toolbarAnimCtr;
  StreamSubscription? _controlsListener;

  void _onControlChanged(bool val) {
    final visible = val && !plPlayerController.controlsLock.rawValue;

    if (visible) _getBatteryLevelIfNeeded();
    _provider
      ?..startIfNeeded()
      ..muted = !visible;

    if (visible) {
      _startClockTimer();
      toolbarAnimCtr.forward();
    } else {
      _stopClockTimer();
      toolbarAnimCtr.reverse();
    }
  }

  @override
  void initState() {
    super.initState();
    _controlsListener = plPlayerController.showControls.listen(
      _onControlChanged,
    );
  }

  @override
  void dispose() {
    _controlsListener?.cancel();
    _controlsListener = null;
    super.dispose();
  }
}

mixin TimeBatteryMixin<T extends StatefulWidget> on State<T> {
  PlPlayerController get plPlayerController;
  ContextSingleTicker? _provider;
  ContextSingleTicker get effectiveProvider =>
      _provider ??= ContextSingleTicker(
        context,
        autoStart: () =>
            plPlayerController.showControls.rawValue &&
            !plPlayerController.controlsLock.rawValue,
      );

  bool get isPortrait;
  bool get isFullScreen;
  bool get horizontalScreen;

  Timer? _clockTimer;
  late final _now = RxString('');
  static final _format = DateFormat('HH:mm');

  @override
  void dispose() {
    _stopClockTimer();
    _provider?.cancel();
    _provider = null;
    super.dispose();
  }

  void _getTime() {
    if (!mounted) {
      _stopClockTimer();
      return;
    }
    _now.value = _format.format(DateTime.now());
  }

  void _startClockTimer() {
    if (!_showCurrTime) return;
    if (_clockTimer != null) return;
    _getTime();
    if (kDebugMode) logger.i('_startClockTimer');
    final now = DateTime.now();
    _clockTimer = Timer(
      Duration(milliseconds: 60000 - now.second * 1000 - now.millisecond),
      () {
        _clockTimer = null;
        if (mounted) _startClockTimer();
      },
    );
  }

  void _stopClockTimer() {
    if (_clockTimer != null) {
      if (kDebugMode) logger.i('_stopClockTimer');
      _clockTimer!.cancel();
      _clockTimer = null;
    }
  }

  bool _showCurrTime = false;
  void showCurrTimeIfNeeded(bool isFullScreen) {
    _showCurrTime = !isPortrait && (isFullScreen || !horizontalScreen);
    if (!_showCurrTime) _stopClockTimer();
  }

  late final _battery = Battery();
  late final _batteryLevel = RxnInt();
  late final _showBatteryLevel = Pref.showBatteryLevel;
  void _getBatteryLevelIfNeeded() {
    if (!_showCurrTime || !_showBatteryLevel) return;
    EasyThrottle.throttle(
      'getBatteryLevel$hashCode',
      const Duration(seconds: 30),
      _getBatteryLevel,
    );
  }

  Future<void> _getBatteryLevel() async {
    try {
      _batteryLevel.value = await _battery.batteryLevel;
    } catch (_) {}
  }

  Iterable<Widget> get timeBatteryWidgets sync* {
    if (_showCurrTime) {
      yield Obx(
        () => PlayerStatusStrip(
          time: _now.value,
          battery: _showBatteryLevel ? _batteryLevel.value : null,
        ),
      );
    }
  }
}
