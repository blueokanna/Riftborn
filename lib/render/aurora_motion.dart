import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Only transitions request vsync. Resting creatures share a slower pulse.
class AuroraMotion extends ChangeNotifier {
  AuroraMotion(TickerProvider provider) {
    _ticker = provider.createTicker((_) => _frame());
  }
  late final Ticker _ticker;
  final _time = Stopwatch();
  Timer? _idle;
  bool _visible = true, _reduce = false, _living = false;
  double _deadline = 0;
  double get now => _time.elapsedMicroseconds / 1e6;
  bool get reduced => _reduce;

  void configure({
    required bool visible,
    required bool reduce,
    required bool living,
  }) {
    _visible = visible;
    _reduce = reduce;
    _living = living;
    _schedule();
  }

  void transition(double seconds) {
    _deadline = math.max(_deadline, now + seconds);
    _schedule();
  }

  void _frame() {
    notifyListeners();
    if (now >= _deadline) _schedule();
  }

  void _schedule() {
    final active = _visible && !_reduce;
    if (active) {
      _time.start();
    } else {
      _time.stop();
    }
    final fast = active && now < _deadline;
    if (fast && !_ticker.isActive) _ticker.start();
    if (!fast && _ticker.isActive) _ticker.stop();
    if (active && !fast && _living) {
      _idle ??= Timer.periodic(
        const Duration(milliseconds: 66),
        (_) => notifyListeners(),
      );
    } else {
      _idle?.cancel();
      _idle = null;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _idle?.cancel();
    _time.stop();
    super.dispose();
  }
}
