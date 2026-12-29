import 'package:flutter/widgets.dart';

/// A result belongs to the original dialog, never the route covering it.
mixin CaptchaResult<T extends StatefulWidget> on State<T> {
  ModalRoute<dynamic>? _dialog;
  Map<String, dynamic>? _result;
  bool _pending = false;
  bool _finished = false;

  bool get captchaFinished => _finished;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    _dialog ??= route;
    if (_pending && route == _dialog && route?.isCurrent == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _deliver());
    }
  }

  void finishCaptcha(Map<String, dynamic>? result) {
    if (!mounted || _finished) return;
    _finished = true;
    _pending = true;
    _result = result;
    _deliver();
  }

  void _deliver() {
    final dialog = _dialog;
    if (!mounted ||
        !_pending ||
        dialog == null ||
        !dialog.isCurrent ||
        ModalRoute.of(context) != dialog) {
      return;
    }
    _pending = false;
    final result = _result;
    _result = null;
    dialog.navigator!.pop(result);
  }

  @override
  void dispose() {
    _finished = true;
    _pending = false;
    _result = null;
    _dialog = null;
    super.dispose();
  }
}
