import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Immutable rest-timer state rendered by the sticky timer bar.
final class RestTimerState {
  const RestTimerState({
    this.total = Duration.zero,
    this.remaining = Duration.zero,
    this.label,
    this.running = false,
    this.finished = false,
  });

  /// Planned rest (progress denominator). Zero = timer idle/hidden.
  final Duration total;
  final Duration remaining;

  /// Exercise the rest belongs to, e.g. "Bench Press".
  final String? label;
  final bool running;
  final bool finished;

  bool get isActive => total > Duration.zero;
  double get progress =>
      total == Duration.zero ? 0 : (remaining.inMilliseconds / total.inMilliseconds).clamp(0, 1);

  RestTimerState copyWith({
    Duration? total,
    Duration? remaining,
    String? label,
    bool? running,
    bool? finished,
    bool clearLabel = false,
  }) {
    return RestTimerState(
      total: total ?? this.total,
      remaining: remaining ?? this.remaining,
      label: clearLabel ? null : (label ?? this.label),
      running: running ?? this.running,
      finished: finished ?? this.finished,
    );
  }
}

/// Countdown controller. One periodic timer; `start` replaces any
/// running rest (checking the next set while resting restarts it).
final class RestTimerController extends Notifier<RestTimerState> {
  Timer? _ticker;

  @override
  RestTimerState build() {
    ref.onDispose(() => _ticker?.cancel());
    return const RestTimerState();
  }

  void start({required Duration duration, String? label}) {
    _ticker?.cancel();
    if (duration <= Duration.zero) {
      cancel();
      return;
    }
    state = RestTimerState(total: duration, remaining: duration, label: label, running: true);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (state.remaining <= const Duration(seconds: 1)) {
      _finish();
      return;
    }
    state = state.copyWith(
      remaining: state.remaining - const Duration(seconds: 1),
      running: true,
    );
  }

  void _finish() {
    _ticker?.cancel();
    state = state.copyWith(remaining: Duration.zero, running: false, finished: true);
    _haptic();
  }

  // Fire-and-forget haptic; platform channel may be absent in tests.
  void _haptic() {
    try {
      HapticFeedback.vibrate();
    } catch (_) {
      // Headless/test environment — ignore.
    }
  }

  void pause() {
    if (!state.running) return;
    _ticker?.cancel();
    state = state.copyWith(running: false);
  }

  void resume() {
    if (state.running || !state.isActive || state.finished) return;
    state = state.copyWith(running: true);
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void addSeconds(int seconds) {
    if (!state.isActive || state.finished) return;
    final next = state.remaining + Duration(seconds: seconds);
    state = state.copyWith(total: state.total + Duration(seconds: seconds), remaining: next);
  }

  /// Ends the rest now (user is ready for the next set).
  void skip() {
    if (!state.isActive) return;
    _ticker?.cancel();
    state = state.copyWith(remaining: Duration.zero, running: false, finished: true);
  }

  void cancel() {
    _ticker?.cancel();
    state = const RestTimerState();
  }
}

final restTimerProvider =
    NotifierProvider<RestTimerController, RestTimerState>(RestTimerController.new);
